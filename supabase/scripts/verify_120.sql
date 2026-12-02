-- 120_patreon_badges doğrulaması: webhook durumu bağlamadan önce gelir → bağlayınca uygulanır; tier değişir;
-- üyelik biter → silinir; manuel rozet ezilmez; unlink → patreon rozeti silinir; client patreon_sync_member'ı çağıramaz. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000120a1','a@x'),('00000000-0000-0000-0000-0000000120b2','b@x');
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000120a1','pat120a'),('00000000-0000-0000-0000-0000000120b2','pat120b') ON CONFLICT DO NOTHING;

-- webhook, kullanıcı bağlamadan önce gelir: rozet yok, durum saklanır
SET LOCAL ROLE service_role;
SELECT public.patreon_sync_member('p-a','mystery');
RESET ROLE;
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1'); END $$;

-- bağlayınca trigger uygular
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('p-a','00000000-0000-0000-0000-0000000120a1','custom:patreon');
DO $$ BEGIN ASSERT (SELECT tier||'/'||source FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1')='mystery/patreon'; END $$;

-- tier değişir, sonra üyelik biter
SELECT public.patreon_sync_member('p-a','ultra');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1')='ultra'; END $$;
SELECT public.patreon_sync_member('p-a',NULL);
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1'); END $$;
SELECT public.patreon_sync_member('p-a','member');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1')='member'; END $$;

-- unlink → patreon rozeti gider
DELETE FROM auth.identities WHERE provider_id='p-a';
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1'); END $$;

-- manuel rozet: ne sync ne unlink dokunur
INSERT INTO public.supporter_badges(user_id,tier) VALUES ('00000000-0000-0000-0000-0000000120b2','ultra');
DO $$ BEGIN ASSERT (SELECT source FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120b2')='manual'; END $$;
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('p-b','00000000-0000-0000-0000-0000000120b2','custom:patreon');
SELECT public.patreon_sync_member('p-b','member');
SELECT public.patreon_sync_member('p-b',NULL);
DELETE FROM auth.identities WHERE provider_id='p-b';
DO $$ BEGIN ASSERT (SELECT tier||'/'||source FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120b2')='ultra/manual'; END $$;

-- başka sağlayıcı trigger'ı tetiklemez
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('p-a','00000000-0000-0000-0000-0000000120a1','github');
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000120a1'); END $$;

-- client çağıramaz, tabloyu okuyamaz
SET LOCAL ROLE authenticated;
DO $$ BEGIN BEGIN PERFORM public.patreon_sync_member('p-a','ultra'); RAISE EXCEPTION 'client sync allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
DO $$ BEGIN BEGIN PERFORM 1 FROM public.patreon_memberships; RAISE EXCEPTION 'client read allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
SET LOCAL ROLE anon;
DO $$ BEGIN BEGIN PERFORM public.patreon_sync_member('p-a','ultra'); RAISE EXCEPTION 'anon sync allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
RESET ROLE;
SELECT '120 OK';
ROLLBACK;
