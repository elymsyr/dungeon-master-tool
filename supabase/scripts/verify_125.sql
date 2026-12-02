-- 125_hide_admin_identity_and_badges doğrulaması: granted_by / admin_id kolonları yok; admin rozet ve
-- bildirim RPC'leri kolonsuz çalışır; gizli rozet anon'a ve başka kullanıcıya görünmez, sahibine ve
-- admin'e görünür; ölü fonksiyon yok. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
DO $$ BEGIN
  ASSERT NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public'
    AND ((table_name='supporter_badges' AND column_name='granted_by') OR (table_name='notifications' AND column_name='admin_id')));
  ASSERT to_regprocedure('public.increment_shared_item_downloads(uuid)') IS NULL;
END $$;

INSERT INTO auth.users(id,email) VALUES
  ('00000000-0000-0000-0000-0000000125a1','adm@x'),
  ('00000000-0000-0000-0000-0000000125b2','b@x'),
  ('00000000-0000-0000-0000-0000000125c3','c@x');
INSERT INTO public.profiles(user_id,username) VALUES
  ('00000000-0000-0000-0000-0000000125a1','adm125'),
  ('00000000-0000-0000-0000-0000000125b2','usr125b'),
  ('00000000-0000-0000-0000-0000000125c3','usr125c') ON CONFLICT DO NOTHING;
INSERT INTO public.app_admins(user_id) VALUES ('00000000-0000-0000-0000-0000000125a1');

-- admin: rozet ver (iki kez, ON CONFLICT yolu) + bildirim oluştur
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000125a1","role":"authenticated"}',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000125b2','ultra',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000125b2','ultra',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000125b2','stargazer',true);
SELECT public.admin_create_notification('t125','[]'::jsonb);
RESET ROLE;

-- b2 bir rozetini gizler
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000125b2","role":"authenticated"}',true);
SELECT public.set_my_badge_shown('ultra', false);
DO $$ BEGIN ASSERT (SELECT count(*) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000125b2')=2, 'owner sees hidden'; END $$;
RESET ROLE;

-- başka kullanıcı yalnız görünürü görür
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000125c3","role":"authenticated"}',true);
DO $$ BEGIN ASSERT (SELECT string_agg(tier, ',') FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000125b2')='stargazer', 'other sees shown only'; END $$;
RESET ROLE;

-- anon yalnız görünürü görür, is_admin yetkisi olmadan hata vermez
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims','',true);
DO $$ BEGIN ASSERT (SELECT string_agg(tier, ',') FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000125b2')='stargazer', 'anon sees shown only'; END $$;
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges WHERE NOT shown), 'anon sees no hidden'; END $$;
RESET ROLE;

-- admin hepsini görür
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000125a1","role":"authenticated"}',true);
DO $$ BEGIN ASSERT (SELECT count(*) FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000125b2')=2, 'admin sees all'; END $$;
RESET ROLE;

-- admin olmayan RPC'yi çağıramaz
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000125c3","role":"authenticated"}',true);
DO $$ BEGIN BEGIN PERFORM public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000125c3','ultra',true); RAISE EXCEPTION 'non-admin grant allowed'; EXCEPTION WHEN raise_exception THEN IF SQLERRM <> 'admin required' THEN RAISE; END IF; END; END $$;
RESET ROLE;

DO $$ BEGIN ASSERT (SELECT count(*) FROM public.admin_audit_log WHERE admin_id='00000000-0000-0000-0000-0000000125a1')=4, 'audit kept'; END $$;
SELECT '125 OK';
ROLLBACK;
