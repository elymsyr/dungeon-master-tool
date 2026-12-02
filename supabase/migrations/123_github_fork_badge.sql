-- ============================================================================
-- 123_github_fork_badge.sql
--   Yeni GitHub rozeti 'pathfinder': repoyu fork'lamış. GitHub fork silinince
--   ana repoya olay göndermez, bu yüzden rozet kalıcıdır.
--   github_apply 122'deki gibi, üçüncü rozetle.
-- ============================================================================

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_tier_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_tier_check
  CHECK (tier IN ('member', 'mystery', 'ultra', 'stargazer', 'contributor', 'pathfinder'));

-- Client erişimi yok (RLS açık, policy yok).
CREATE TABLE IF NOT EXISTS public.github_forks (
  github_user_id TEXT PRIMARY KEY,
  login          TEXT,
  forked_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.github_forks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.github_forks FROM anon, authenticated;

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

-- Worker girişi (service_role).
CREATE OR REPLACE FUNCTION public.github_sync_fork(p_github_user_id TEXT, p_login TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  INSERT INTO github_forks (github_user_id, login)
  VALUES (p_github_user_id, p_login)
  ON CONFLICT (github_user_id) DO UPDATE SET login = EXCLUDED.login;
  PERFORM github_apply(p_github_user_id);
END $$;

REVOKE ALL ON FUNCTION public.github_apply(TEXT)              FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.github_sync_fork(TEXT, TEXT)    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.github_sync_fork(TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
