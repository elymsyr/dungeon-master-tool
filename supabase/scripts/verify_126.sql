-- 126_github_email_match doğrulaması: GitHub'a bağlı olmayan hesap onaylı e-postasıyla rozet alır;
-- onaysız e-posta almaz; identity e-postadan önce gelir; yıldız geri alınınca silinir; profil sonradan
-- oluşunca uygulanır; bağ kaldırılınca e-posta eşleşmesiyle geri gelir. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
  ('00000000-0000-0000-0000-0000000126a1','Fan@X.com',now()),   -- e-postayla eşleşir
  ('00000000-0000-0000-0000-0000000126b2','nope@x.com',NULL),   -- onaysız
  ('00000000-0000-0000-0000-0000000126c3','gh@x.com',now()),    -- GitHub'a bağlı
  ('00000000-0000-0000-0000-0000000126d4','late@x.com',now());  -- profili sonra oluşur
INSERT INTO public.profiles(user_id,username) VALUES
  ('00000000-0000-0000-0000-0000000126a1','u126a'),
  ('00000000-0000-0000-0000-0000000126b2','u126b'),
  ('00000000-0000-0000-0000-0000000126c3','u126c');
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('9003','00000000-0000-0000-0000-0000000126c3','github');

SELECT public.github_set_email('9001',' fan@x.com ');
SELECT public.github_sync_star('9001','fan',true);
SELECT public.github_set_email('9002','nope@x.com');
SELECT public.github_sync_star('9002','nope',true);
-- 9003 hem bağlı hem e-postası başka hesabınki: identity kazanır
SELECT public.github_set_email('9003','fan@x.com');
SELECT public.github_sync_fork('9003','gh');
SELECT public.github_set_email('9004','late@x.com');
SELECT public.github_sync_star('9004','late',true);

DO $$ BEGIN
  ASSERT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126a1' AND tier='stargazer' AND source='github'), 'e-posta eşleşmesi';
  ASSERT NOT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126b2'), 'onaysız e-posta';
  ASSERT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126c3' AND tier='pathfinder'), 'identity';
  ASSERT NOT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126a1' AND tier='pathfinder'), 'identity önce gelir';
  ASSERT NOT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126d4'), 'profil yok';
END $$;

INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000126d4','u126d');
SELECT public.github_sync_star('9001','fan',false);
-- bağ kaldırılınca e-postası eşleşen hesap yoksa rozet gider; 9003'ün e-postası a1'e eşleşir → a1'e geçer
DELETE FROM auth.identities WHERE provider_id='9003';

DO $$ BEGIN
  ASSERT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126d4' AND tier='stargazer'), 'profil sonradan';
  ASSERT NOT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126a1' AND tier='stargazer'), 'yıldız geri alındı';
  ASSERT NOT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126c3' AND source='github'), 'bağ kaldırıldı';
  ASSERT EXISTS (SELECT 1 FROM supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000126a1' AND tier='pathfinder'), 'bağ kalkınca e-posta';
  ASSERT (SELECT email FROM github_emails WHERE github_user_id='9001') = 'fan@x.com', 'küçük harf + trim';
  ASSERT NOT has_table_privilege('authenticated','public.github_emails','SELECT');
  ASSERT NOT has_function_privilege('authenticated','public.github_set_email(text,text)','EXECUTE');
END $$;
SELECT public.github_set_email('9001',NULL);
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM github_emails WHERE github_user_id='9001'); END $$;
\echo 126 OK
ROLLBACK;
