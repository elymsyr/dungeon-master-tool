-- ============================================================================
-- 122_multi_badges_github.sql
--   • Kullanıcı başına birden çok rozet: supporter_badges PK (user_id, tier).
--     source her satırda ayrı: 'manual' | 'patreon' | 'github'. Otomasyon
--     yalnız kendi source'undaki satırlara dokunur; elle verilen ezilmez.
--   • admin_set_supporter_badge(target, tier, grant): rozeti tek tek verir /
--     alır. Elle verilen ya da otomatikten elle'ye çevrilen satır 'manual'.
--   • GitHub rozetleri (worker /github/webhook + backfill):
--       stargazer   — repoyu yıldızlamış; yıldız geri alınınca silinir.
--       contributor — açtığı en az 2 issue repo sahibi tarafından "completed"
--                     olarak kapatılmış; issue sonradan açılsa da kalır.
--     Eşleşme auth.identities (provider 'github', provider_id = GitHub
--     numeric id) ile; e-posta eşlemesi yok (GitHub e-postası çoğu zaman gizli).
-- ============================================================================

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_pkey;
ALTER TABLE public.supporter_badges ADD CONSTRAINT supporter_badges_pkey PRIMARY KEY (user_id, tier);

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_tier_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_tier_check
  CHECK (tier IN ('member', 'mystery', 'ultra', 'stargazer', 'contributor'));

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_source_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_source_check CHECK (source IN ('manual', 'patreon', 'github'));

-- ── Patreon: tek Patreon tier'ı tutulur, artık diğer rozetlerle yan yana ──
CREATE OR REPLACE FUNCTION public.patreon_apply(p_patreon_user_id TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user  UUID;
  v_tier  TEXT;
  v_email TEXT;
BEGIN
  SELECT tier, email INTO v_tier, v_email FROM patreon_memberships WHERE patreon_user_id = p_patreon_user_id;

  SELECT i.user_id INTO v_user
    FROM auth.identities i
   WHERE i.provider = 'custom:patreon' AND i.provider_id = p_patreon_user_id
   LIMIT 1;
  IF v_user IS NULL AND v_email IS NOT NULL THEN
    SELECT u.id INTO v_user
      FROM auth.users u
     WHERE lower(u.email) = v_email AND u.email_confirmed_at IS NOT NULL AND u.deleted_at IS NULL
     LIMIT 1;
  END IF;
  -- shortcut: profili olmayan hesap (onboarding bitmemiş) atlanır; profil oluşunca
  -- trg_patreon_profile_created uygular.
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = v_user) THEN
    RETURN;
  END IF;

  DELETE FROM supporter_badges
   WHERE user_id = v_user AND source = 'patreon' AND tier IS DISTINCT FROM v_tier;
  IF v_tier IS NOT NULL THEN
    INSERT INTO supporter_badges (user_id, tier, source)
    VALUES (v_user, v_tier, 'patreon')
    ON CONFLICT (user_id, tier) DO NOTHING;
  END IF;
END $$;

-- ── Admin: tek rozet ver / al ──
DROP FUNCTION IF EXISTS public.admin_set_supporter_badge(UUID, TEXT);
CREATE OR REPLACE FUNCTION public.admin_set_supporter_badge(
  p_target UUID,
  p_tier   TEXT,
  p_grant  BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  IF p_grant THEN
    INSERT INTO public.supporter_badges (user_id, tier, granted_by, source)
    VALUES (p_target, p_tier, auth.uid(), 'manual')
    ON CONFLICT (user_id, tier) DO UPDATE
      SET granted_at = now(),
          granted_by = EXCLUDED.granted_by,
          source = 'manual';
  ELSE
    DELETE FROM public.supporter_badges WHERE user_id = p_target AND tier = p_tier;
  END IF;

  INSERT INTO public.admin_audit_log (admin_id, action, target_user_id, meta)
  VALUES (
    auth.uid(),
    CASE WHEN p_grant THEN 'badge_grant' ELSE 'badge_revoke' END,
    p_target,
    jsonb_build_object('tier', p_tier)
  );
END $$;

REVOKE ALL ON FUNCTION public.admin_set_supporter_badge(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_supporter_badge(UUID, TEXT, BOOLEAN) TO authenticated;

-- ── GitHub ──
-- Client erişimi yok (RLS açık, policy yok); yalnız aşağıdaki fonksiyonlar yazar.
CREATE TABLE IF NOT EXISTS public.github_stargazers (
  github_user_id TEXT PRIMARY KEY,
  login          TEXT,
  starred_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.github_stargazers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.github_stargazers FROM anon, authenticated;

CREATE TABLE IF NOT EXISTS public.github_completed_issues (
  issue_number INT PRIMARY KEY,
  author_id    TEXT NOT NULL,
  author_login TEXT,
  closed_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS github_completed_issues_author_idx ON public.github_completed_issues (author_id);
ALTER TABLE public.github_completed_issues ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.github_completed_issues FROM anon, authenticated;

-- GitHub kullanıcısının bilinen durumunu bağlı DMT hesabının rozetlerine yansıtır.
CREATE OR REPLACE FUNCTION public.github_apply(p_github_user_id TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user UUID;
  v_tier TEXT;
  v_want BOOLEAN;
BEGIN
  SELECT i.user_id INTO v_user
    FROM auth.identities i
   WHERE i.provider = 'github' AND i.provider_id = p_github_user_id
   LIMIT 1;
  -- shortcut: profili olmayan hesap atlanır; profil oluşunca trg_github_profile_created uygular.
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = v_user) THEN
    RETURN;
  END IF;

  FOR v_tier, v_want IN
    SELECT 'stargazer', EXISTS (SELECT 1 FROM github_stargazers WHERE github_user_id = p_github_user_id)
    UNION ALL
    SELECT 'contributor', (SELECT count(*) FROM github_completed_issues WHERE author_id = p_github_user_id) >= 2
  LOOP
    IF v_want THEN
      INSERT INTO supporter_badges (user_id, tier, source)
      VALUES (v_user, v_tier, 'github')
      ON CONFLICT (user_id, tier) DO NOTHING;
    ELSE
      DELETE FROM supporter_badges WHERE user_id = v_user AND tier = v_tier AND source = 'github';
    END IF;
  END LOOP;
END $$;

-- Worker girişleri (service_role).
CREATE OR REPLACE FUNCTION public.github_sync_star(p_github_user_id TEXT, p_login TEXT, p_starred BOOLEAN)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF p_starred THEN
    INSERT INTO github_stargazers (github_user_id, login)
    VALUES (p_github_user_id, p_login)
    ON CONFLICT (github_user_id) DO UPDATE SET login = EXCLUDED.login;
  ELSE
    DELETE FROM github_stargazers WHERE github_user_id = p_github_user_id;
  END IF;
  PERFORM github_apply(p_github_user_id);
END $$;

CREATE OR REPLACE FUNCTION public.github_issue_completed(p_issue_number INT, p_author_id TEXT, p_author_login TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  INSERT INTO github_completed_issues (issue_number, author_id, author_login)
  VALUES (p_issue_number, p_author_id, p_author_login)
  ON CONFLICT (issue_number) DO NOTHING;
  PERFORM github_apply(p_author_id);
END $$;

CREATE OR REPLACE FUNCTION public.github_identity_changed()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM github_apply(NEW.provider_id);
  ELSE
    DELETE FROM supporter_badges WHERE user_id = OLD.user_id AND source = 'github';
  END IF;
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_github_identity_linked ON auth.identities;
CREATE TRIGGER trg_github_identity_linked
  AFTER INSERT ON auth.identities
  FOR EACH ROW WHEN (NEW.provider = 'github')
  EXECUTE FUNCTION public.github_identity_changed();

DROP TRIGGER IF EXISTS trg_github_identity_unlinked ON auth.identities;
CREATE TRIGGER trg_github_identity_unlinked
  AFTER DELETE ON auth.identities
  FOR EACH ROW WHEN (OLD.provider = 'github')
  EXECUTE FUNCTION public.github_identity_changed();

-- GitHub ile kaydolan kullanıcının identity'si profilden önce oluşur.
CREATE OR REPLACE FUNCTION public.github_profile_created()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM github_apply(i.provider_id)
     FROM auth.identities i
    WHERE i.user_id = NEW.user_id AND i.provider = 'github';
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_github_profile_created ON public.profiles;
CREATE TRIGGER trg_github_profile_created
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.github_profile_created();

REVOKE ALL ON FUNCTION public.patreon_apply(TEXT)                          FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_apply(TEXT)                           FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_identity_changed()                    FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_profile_created()                     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_sync_star(TEXT, TEXT, BOOLEAN)        FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_issue_completed(INT, TEXT, TEXT)      FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.github_sync_star(TEXT, TEXT, BOOLEAN)     TO service_role;
GRANT EXECUTE ON FUNCTION public.github_issue_completed(INT, TEXT, TEXT)   TO service_role;

NOTIFY pgrst, 'reload schema';
