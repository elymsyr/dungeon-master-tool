-- 121_patreon_email_match doğrulaması: bağlamamış üye onaylı email'le eşleşir; onaysız eşleşmez;
-- sonradan kaydolan profil oluşunca alır; NULL email eskisini korur; unlink sonrası email eşleşmesi rozeti tutar;
-- eski 2 argümanlı çağrı çalışır. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
  ('00000000-0000-0000-0000-0000000121a1','Ann@X.io',now()),
  ('00000000-0000-0000-0000-0000000121b2','bob@x.io',NULL);
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000121a1','pat121a'),('00000000-0000-0000-0000-0000000121b2','pat121b') ON CONFLICT DO NOTHING;

SET LOCAL ROLE service_role;
-- onaylı email (büyük/küçük harf farkı önemsiz) → rozet
SELECT public.patreon_sync_member('e-a','member',' ann@x.IO ');
-- onaysız email → rozet yok
SELECT public.patreon_sync_member('e-b','ultra','bob@x.io');
-- henüz DMT hesabı yok
SELECT public.patreon_sync_member('e-c','mystery','cem@x.io');
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT tier||'/'||source FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121a1')='member/patreon'; END $$;
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121b2'); END $$;

-- sonradan kaydolan: profil oluşunca rozet
INSERT INTO auth.users(id,email,email_confirmed_at) VALUES ('00000000-0000-0000-0000-0000000121c3','cem@x.io',now());
DELETE FROM public.profiles WHERE user_id='00000000-0000-0000-0000-0000000121c3';
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000121c3','pat121c');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121c3')='mystery'; END $$;

-- webhook email'siz gelir: eski email korunur, tier değişir; eski 2 argümanlı çağrı
SET LOCAL ROLE service_role;
SELECT public.patreon_sync_member('e-a','ultra');
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT email FROM public.patreon_memberships WHERE patreon_user_id='e-a')='ann@x.io'; END $$;
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121a1')='ultra'; END $$;

-- bağla + kaldır: email hâlâ eşleştiği için rozet kalır
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('e-a','00000000-0000-0000-0000-0000000121a1','custom:patreon');
DELETE FROM auth.identities WHERE provider_id='e-a';
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121a1')='ultra'; END $$;

-- üyelik biter → email eşleşmesiyle de silinir
SELECT public.patreon_sync_member('e-a',NULL,NULL);
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121a1'); END $$;

-- bağlı identity email'den önce gelir: başka email'li Patreon hesabı bağlanırsa onun tier'ı uygulanır
SELECT public.patreon_sync_member('e-d','mystery','baska@x.io');
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('e-d','00000000-0000-0000-0000-0000000121a1','custom:patreon');
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000121a1')='mystery'; END $$;

-- client çağıramaz
SET LOCAL ROLE authenticated;
DO $$ BEGIN BEGIN PERFORM public.patreon_sync_member('e-a','ultra','ann@x.io'); RAISE EXCEPTION 'client sync allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
RESET ROLE;
SELECT '121 OK';
ROLLBACK;
