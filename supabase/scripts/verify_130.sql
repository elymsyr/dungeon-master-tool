-- 130+131 doğrulaması: uygulamadan abonelik → herald; web aboneliği onaylı e-postayla eşleşince verir; çıkış siler, elle verilen kalır; client çağıramaz. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email,email_confirmed_at) VALUES ('00000000-0000-0000-0000-0000000130a1','n@x.io',now());
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000130a1','usr130') ON CONFLICT DO NOTHING;

-- web formu: aynı e-posta, user_id yok (130'da rozet yoktu; 131'den beri onaylı e-posta eşleşir)
SELECT public.subscribe_newsletter('n@x.io');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a1')='herald'; END $$;

-- uygulamadan abone olunca satır hesaba bağlanır → herald
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims = '{"sub":"00000000-0000-0000-0000-0000000130a1","role":"authenticated"}';
SELECT public.newsletter_subscribe_self();
SELECT public.newsletter_subscribe_self();
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT string_agg(tier||'/'||source, ',') FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a1')='herald/newsletter'; END $$;

-- çıkış siler
SET LOCAL ROLE authenticated;
SELECT public.newsletter_unsubscribe_self();
RESET ROLE;
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a1'); END $$;

-- elle verilen herald çıkışta kalır
INSERT INTO public.supporter_badges(user_id,tier,source) VALUES ('00000000-0000-0000-0000-0000000130a1','herald','manual');
SET LOCAL ROLE authenticated;
SELECT public.newsletter_subscribe_self();
SELECT public.newsletter_unsubscribe_self();
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT source FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a1')='manual'; END $$;
DELETE FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a1';

-- profil sonradan oluşursa: abonelik profilden önce
INSERT INTO auth.users(id,email,email_confirmed_at) VALUES ('00000000-0000-0000-0000-0000000130a2','m@x.io',now());
INSERT INTO public.newsletter_subscribers(email,user_id,source) VALUES ('m@x.io','00000000-0000-0000-0000-0000000130a2','app');
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a2'); END $$;
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000130a2','usr130b');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a2')='herald'; END $$;

-- onaysız hesap e-postayla eşleşmez
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000130a3','u@x.io');
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000130a3','usr130c');
SELECT public.subscribe_newsletter('u@x.io');
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a3'); END $$;

-- admin silmesi de siler
DELETE FROM public.newsletter_subscribers WHERE email='m@x.io';
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000130a2'); END $$;

SET LOCAL ROLE authenticated;
DO $$ BEGIN BEGIN PERFORM public.newsletter_badge_apply('00000000-0000-0000-0000-0000000130a1'); RAISE EXCEPTION 'client apply allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
SET LOCAL ROLE anon;
DO $$ BEGIN BEGIN PERFORM public.newsletter_badge_apply('00000000-0000-0000-0000-0000000130a1'); RAISE EXCEPTION 'anon apply allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
RESET ROLE;
SELECT '130 OK';
ROLLBACK;
