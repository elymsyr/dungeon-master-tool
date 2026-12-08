-- 124_badge_visibility doğrulaması: yeni rozet shown=true gelir; sahibi gizler / açar;
-- başkasının rozetine dokunamaz; anon çağıramaz; otomasyon yeniden verince yine seçili. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000124a1','a@x'), ('00000000-0000-0000-0000-0000000124a2','b@x');
INSERT INTO public.profiles(user_id,username) VALUES ('00000000-0000-0000-0000-0000000124a1','usr124a'), ('00000000-0000-0000-0000-0000000124a2','usr124b') ON CONFLICT DO NOTHING;
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('g-124','00000000-0000-0000-0000-0000000124a1','github');
INSERT INTO public.supporter_badges(user_id,tier,source) VALUES ('00000000-0000-0000-0000-0000000124a2','ultra','manual');

SET LOCAL ROLE service_role;
SELECT public.github_sync_fork('g-124','x');
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT shown FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000124a1' AND tier='pathfinder'); END $$;

-- sahibi gizler; başkasının rozeti değişmez
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000124a1","role":"authenticated"}',true);
SELECT public.set_my_badge_shown('pathfinder', false);
SELECT public.set_my_badge_shown('ultra', false);
RESET ROLE;
DO $$ BEGIN ASSERT NOT (SELECT shown FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000124a1' AND tier='pathfinder'); END $$;
DO $$ BEGIN ASSERT (SELECT shown FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000124a2'); END $$;

-- client tabloya doğrudan yazamaz (UPDATE policy yok → RLS 0 satır etkiler)
SET LOCAL ROLE authenticated;
UPDATE public.supporter_badges SET shown=false;
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT shown FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000124a2'); END $$;
SET LOCAL ROLE anon;
DO $$ BEGIN BEGIN PERFORM public.set_my_badge_shown('ultra', false); RAISE EXCEPTION 'anon call allowed'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
RESET ROLE;

-- unlink + yeniden bağla → rozet yeni satır, yine seçili
DELETE FROM auth.identities WHERE provider_id='g-124';
INSERT INTO auth.identities(provider_id,user_id,provider) VALUES ('g-124','00000000-0000-0000-0000-0000000124a1','github');
DO $$ BEGIN ASSERT (SELECT shown FROM public.supporter_badges WHERE user_id='00000000-0000-0000-0000-0000000124a1' AND tier='pathfinder'); END $$;
SELECT '124 OK';
ROLLBACK;
