-- 123_github_fork_badge doğrulaması: fork → pathfinder (tekrar teslim zararsız); diğer GitHub rozetleriyle yan yana;
-- unlink siler, yeniden bağlayınca geri gelir; client çağıramaz. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000123a1','f@x');
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000123a1','usr123') ON CONFLICT DO NOTHING;
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('g-f','00000000-0000-0000-0000-0000000123a1','github');

SET LOCAL ROLE service_role;
SELECT public.github_sync_fork('g-f','eff');
SELECT public.github_sync_fork('g-f','eff');
SELECT public.github_sync_star('g-f','eff',true);
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier||'/'||source, ',' ORDER BY tier) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000123a1')='pathfinder/github,stargazer/github'; END $$;

-- yıldız geri alınınca fork rozeti kalır
SET LOCAL ROLE service_role;
SELECT public.github_sync_star('g-f','eff',false);
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier, ',') FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000123a1')='pathfinder'; END $$;

-- unlink siler, yeniden bağlayınca geri gelir
DELETE FROM auth.identities WHERE provider_id='g-f';
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000123a1'); END $$;
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('g-f','00000000-0000-0000-0000-0000000123a1','github');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000123a1')='pathfinder'; END $$;

SET LOCAL ROLE authenticated;
DO $$ BEGIN BEGIN PERFORM public.github_sync_fork('g-x','x'); RAISE EXCEPTION 'client fork allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
DO $$ BEGIN BEGIN PERFORM 1 FROM public.github_forks; RAISE EXCEPTION 'client read allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
SET LOCAL ROLE anon;
DO $$ BEGIN BEGIN PERFORM public.github_sync_fork('g-x','x'); RAISE EXCEPTION 'anon fork allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
RESET ROLE;
SELECT '123 OK';
ROLLBACK;
