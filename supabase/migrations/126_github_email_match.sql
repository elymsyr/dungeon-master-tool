-- ============================================================================
-- 126_github_email_match.sql
--   GitHub rozetleri e-postayla da eşleşir (Patreon'daki gibi): hesap GitHub'a
--   bağlı değilse, GitHub profilindeki herkese açık e-posta DMT'deki onaylı
--   e-postayla aynıysa rozet o hesaba gider. Önce identity, sonra e-posta.
--   GitHub herkese açık e-posta olarak yalnız doğrulanmış adresi seçtirir.
--   Worker herkese açık e-postayı /user/{id}'den çekip github_set_email'e yazar.
-- ============================================================================

-- Client erişimi yok (RLS açık, policy yok).
CREATE TABLE IF NOT EXISTS public.github_emails (
  github_user_id TEXT PRIMARY KEY,
  email          TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS github_emails_email_idx ON public.github_emails (email);
ALTER TABLE public.github_emails ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.github_emails FROM anon, authenticated;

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
  IF v_user IS NULL THEN
    -- shortcut: e-posta sonradan değişirse eski eşleşmenin rozeti kalır; bir sonraki olayda düzelmez.
    SELECT u.id INTO v_user
      FROM github_emails e
      JOIN auth.users u ON lower(u.email) = e.email
     WHERE e.github_user_id = p_github_user_id
       AND u.email_confirmed_at IS NOT NULL AND u.deleted_at IS NULL
     LIMIT 1;
  END IF;
  -- shortcut: profili olmayan hesap atlanır; profil oluşunca trg_github_profile_created uygular.
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = v_user) THEN
    RETURN;
  END IF;

  FOR v_tier, v_want IN
    SELECT 'stargazer', EXISTS (SELECT 1 FROM github_stargazers WHERE github_user_id = p_github_user_id)
    UNION ALL
    SELECT 'pathfinder', EXISTS (SELECT 1 FROM github_forks WHERE github_user_id = p_github_user_id)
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

-- Worker girişi (service_role). Yalnız saklar; rozeti ardından gelen olay RPC'si uygular.
CREATE OR REPLACE FUNCTION public.github_set_email(p_github_user_id TEXT, p_email TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF nullif(trim(p_email), '') IS NULL THEN
    DELETE FROM github_emails WHERE github_user_id = p_github_user_id;
  ELSE
    INSERT INTO github_emails (github_user_id, email)
    VALUES (p_github_user_id, lower(trim(p_email)))
    ON CONFLICT (github_user_id) DO UPDATE SET email = EXCLUDED.email;
  END IF;
END $$;

-- Bağ kaldırılınca rozetler silinir, e-posta eşleşiyorsa yeniden verilir.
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
    PERFORM github_apply(OLD.provider_id);
  END IF;
  RETURN NULL;
END $$;

-- Profil oluşunca: bağlı GitHub kimliği ve e-postası eşleşen GitHub kullanıcıları.
CREATE OR REPLACE FUNCTION public.github_profile_created()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM github_apply(i.provider_id)
     FROM auth.identities i
    WHERE i.user_id = NEW.user_id AND i.provider = 'github';
  PERFORM github_apply(e.github_user_id)
     FROM github_emails e
     JOIN auth.users u ON lower(u.email) = e.email
    WHERE u.id = NEW.user_id AND u.email_confirmed_at IS NOT NULL;
  RETURN NULL;
END $$;

REVOKE ALL ON FUNCTION public.github_apply(TEXT)                 FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_identity_changed()          FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_profile_created()           FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_set_email(TEXT, TEXT)       FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.github_set_email(TEXT, TEXT)    TO service_role;

NOTIFY pgrst, 'reload schema';
