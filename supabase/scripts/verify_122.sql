-- 122_multi_badges_github doğrulaması: bir kullanıcıda birden çok rozet; admin tek tek verir/alır;
-- Patreon tier değişimi yalnız kendi satırını değiştirir; GitHub yıldız (geri alınınca gider), 2 issue → contributor;
-- profil sonradan oluşunca uygulanır; unlink github rozetlerini siler, elle verileni bırakır; client çağıramaz. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email) VALUES
  ('00000000-0000-0000-0000-0000000122a1','adm@x'),
  ('00000000-0000-0000-0000-0000000122b2','b@x'),
  ('00000000-0000-0000-0000-0000000122c3','c@x');
INSERT INTO public.profiles(user_id,username) VALUES
  ('00000000-0000-0000-0000-0000000122a1','adm122'),
  ('00000000-0000-0000-0000-0000000122b2','usr122b') ON CONFLICT DO NOTHING;
DELETE FROM public.profiles WHERE user_id='00000000-0000-0000-0000-0000000122c3';
INSERT INTO public.app_admins(user_id) VALUES ('00000000-0000-0000-0000-0000000122a1');

-- GitHub: b2 bağlı; yıldız → stargazer
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('g-b','00000000-0000-0000-0000-0000000122b2','github');
SET LOCAL ROLE service_role;
SELECT public.github_sync_star('g-b','bee',true);
SELECT public.github_sync_star('g-b','bee',true); -- tekrar teslim
-- 1 issue yetmez, aynı issue iki kez sayılmaz
SELECT public.github_issue_completed(10,'g-b','bee');
SELECT public.github_issue_completed(10,'g-b','bee');
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier||'/'||source, ',' ORDER BY tier) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2')='stargazer/github'; END $$;
SET LOCAL ROLE service_role;
SELECT public.github_issue_completed(11,'g-b','bee');
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier, ',' ORDER BY tier) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2')='contributor,stargazer'; END $$;

-- Patreon yanına eklenir; tier değişince yalnız patreon satırı değişir
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('p-b','00000000-0000-0000-0000-0000000122b2','custom:patreon');
SELECT public.patreon_sync_member('p-b','member');
SELECT public.patreon_sync_member('p-b','ultra');
DO $$ BEGIN ASSERT (SELECT string_agg(tier, ',' ORDER BY tier) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2')='contributor,stargazer,ultra'; END $$;

-- Yıldız geri alınır → stargazer gider, contributor kalır
SET LOCAL ROLE service_role;
SELECT public.github_sync_star('g-b','bee',false);
RESET ROLE;
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2' AND tier='stargazer'); END $$;

-- Admin: elle stargazer verir, github contributor'ı elle'ye çevirir
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000122a1","role":"authenticated"}',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000122b2','stargazer',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000122b2','contributor',true);
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier||'/'||source, ',' ORDER BY tier) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2')='contributor/manual,stargazer/manual,ultra/patreon'; END $$;

-- GitHub unlink: elle verilenler kalır
DELETE FROM auth.identities WHERE provider_id='g-b';
DO $$ BEGIN ASSERT (SELECT count(*) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2')=3; END $$;

-- Admin tek rozeti alır
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000122a1","role":"authenticated"}',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000122b2','ultra',false);
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier, ',' ORDER BY tier) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122b2')='contributor,stargazer'; END $$;

-- GitHub ile kaydolan: identity profilden önce, durum önceden biliniyor → profil oluşunca alır
SET LOCAL ROLE service_role;
SELECT public.github_sync_star('g-c','cee',true);
RESET ROLE;
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('g-c','00000000-0000-0000-0000-0000000122c3','github');
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122c3'); END $$;
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000122c3','usr122c');
DO $$ BEGIN ASSERT (SELECT tier||'/'||source FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000122c3')='stargazer/github'; END $$;

-- client çağıramaz, tabloları okuyamaz
SET LOCAL ROLE authenticated;
DO $$ BEGIN BEGIN PERFORM public.github_sync_star('g-x','x',true); RAISE EXCEPTION 'client star allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
DO $$ BEGIN BEGIN PERFORM public.github_issue_completed(99,'g-x','x'); RAISE EXCEPTION 'client issue allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
DO $$ BEGIN BEGIN PERFORM 1 FROM public.github_stargazers; RAISE EXCEPTION 'client read allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
SET LOCAL ROLE anon;
DO $$ BEGIN BEGIN PERFORM public.github_sync_star('g-x','x',true); RAISE EXCEPTION 'anon star allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
RESET ROLE;
SELECT '122 OK';
ROLLBACK;
