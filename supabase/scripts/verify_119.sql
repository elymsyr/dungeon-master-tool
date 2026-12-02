-- 119_supporter_badges doğrulaması (122'nin 3 argümanlı imzasıyla): admin rozet verir/değiştirir/kaldırır, admin olmayan ve doğrudan yazma reddedilir, anon okur, audit log yazılır. ROLLBACK ile biter.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000000a1','a@x'),('00000000-0000-0000-0000-0000000000b2','b@x');
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000000a1','adm119'),('00000000-0000-0000-0000-0000000000b2','usr119') ON CONFLICT DO NOTHING;
INSERT INTO public.app_admins(user_id) VALUES ('00000000-0000-0000-0000-0000000000a1');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000000b2','ultra',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000000b2','ultra',false);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000000b2','mystery',true);
DO $$ BEGIN ASSERT (SELECT tier FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000000b2')='mystery'; END $$;
-- non-admin rejected
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}',true);
DO $$ BEGIN BEGIN PERFORM public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000000b2','ultra',true); RAISE EXCEPTION 'nonadmin allowed'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'admin required' THEN RAISE; END IF; END; END $$;
-- direct write blocked
DO $$ BEGIN BEGIN INSERT INTO public.supporter_badges(user_id,tier) VALUES ('00000000-0000-0000-0000-0000000000a1','ultra'); RAISE EXCEPTION 'direct insert allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
-- anon reads
SET LOCAL ROLE anon;
DO $$ BEGIN ASSERT (SELECT count(*) FROM public.supporter_badges)=1; END $$;
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT count(*) FROM public.admin_audit_log WHERE action='badge_grant')=2; END $$;
-- revoke
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
SELECT public.admin_set_supporter_badge('00000000-0000-0000-0000-0000000000b2','mystery',false);
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges); END $$;
SELECT '119 OK';
ROLLBACK;
