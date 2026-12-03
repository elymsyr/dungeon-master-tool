-- 127_profiles_private doğrulaması: özel kolonlar profiles'ta yok; authenticated/anon profiles_private'ı
-- okuyamaz/yazamaz; profiles select=* (eski istemci) ve yeni istemcinin sorguları çalışır; heartbeat,
-- kısıtlama, ban ve admin RPC'leri yeni tabloyla çalışır. ROLLBACK ile biter.
-- psql ile çalıştır (\set yüzünden Supabase SQL Editor'da çalışmaz); yerel stub'a göre yazıldı.
\set ON_ERROR_STOP 1
BEGIN;
DO $$ BEGIN
  ASSERT NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='profiles'
    AND column_name IN ('last_active_at','online_restricted','online_restricted_reason','online_restricted_at',
                        'online_restricted_by','app_version','platform')), 'private cols still on profiles';
  ASSERT (SELECT relrowsecurity FROM pg_class WHERE oid='public.profiles_private'::regclass), 'rls off';
  ASSERT NOT has_table_privilege('authenticated','public.profiles_private','SELECT'), 'auth select';
  ASSERT NOT has_table_privilege('authenticated','public.profiles_private','INSERT'), 'auth insert';
  ASSERT NOT has_table_privilege('authenticated','public.profiles_private','UPDATE'), 'auth update';
  ASSERT NOT has_table_privilege('anon','public.profiles_private','SELECT'), 'anon select';
END $$;

INSERT INTO auth.users(id,email) VALUES
  ('00000000-0000-0000-0000-0000000127a1','adm127@x'),
  ('00000000-0000-0000-0000-0000000127b2','b127@x'),
  ('00000000-0000-0000-0000-0000000127c3','c127@x'),
  ('00000000-0000-0000-0000-0000000127d4','d127@x');
INSERT INTO public.profiles(user_id,username) VALUES
  ('00000000-0000-0000-0000-0000000127a1','adm127'),
  ('00000000-0000-0000-0000-0000000127b2','usr127b'),
  ('00000000-0000-0000-0000-0000000127d4','usr127d') ON CONFLICT DO NOTHING;
INSERT INTO public.app_admins(user_id) VALUES ('00000000-0000-0000-0000-0000000127a1');
INSERT INTO public.follows(follower_id, following_id) VALUES
  ('00000000-0000-0000-0000-0000000127a1','00000000-0000-0000-0000-0000000127b2');

-- b2: heartbeat (satır açılır, sonra güncellenir; boş sürüm eskisini korur)
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000127b2","role":"authenticated"}',true);
SELECT public.user_heartbeat('9.9.9', 'linux');
SELECT public.user_heartbeat('', NULL);
-- eski istemci: select=* ve gömme çalışır, özel kolon dönmez
DO $$ DECLARE r jsonb; BEGIN
  SELECT to_jsonb(p) INTO r FROM public.profiles p WHERE user_id='00000000-0000-0000-0000-0000000127b2';
  ASSERT r ? 'username' AND NOT r ? 'app_version' AND NOT r ? 'online_restricted', 'select * shape';
END $$;
SELECT f.*, p.* FROM public.follows f JOIN public.profiles p ON p.user_id = f.following_id;
SELECT user_id, username, display_name, bio, avatar_url, hidden_from_discover, created_at FROM public.profiles;
-- doğrudan erişim reddedilir
DO $$ BEGIN BEGIN PERFORM 1 FROM public.profiles_private; RAISE EXCEPTION 'private readable';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
DO $$ BEGIN BEGIN INSERT INTO public.profiles_private(user_id) VALUES ('00000000-0000-0000-0000-0000000127d4');
  RAISE EXCEPTION 'private insertable'; EXCEPTION WHEN insufficient_privilege THEN NULL; END; END $$;
DO $$ BEGIN ASSERT (SELECT NOT is_restricted FROM public.am_i_online_restricted()), 'b2 not restricted'; END $$;
RESET ROLE;
DO $$ BEGIN
  ASSERT (SELECT app_version='9.9.9' AND platform='linux' AND last_active_at IS NOT NULL
            FROM public.profiles_private WHERE user_id='00000000-0000-0000-0000-0000000127b2'), 'heartbeat row';
END $$;

-- c3: profili yok → heartbeat satır açmaz, hata vermez
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000127c3","role":"authenticated"}',true);
SELECT public.user_heartbeat('1.0.0', 'ios');
RESET ROLE;
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.profiles_private WHERE user_id='00000000-0000-0000-0000-0000000127c3'), 'no row w/o profile'; END $$;

-- admin: b2 ve d4'ü kısıtla (d4'ün satırı yok → açılır), listele, b2'yi aç
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000127a1","role":"authenticated"}',true);
SELECT public.set_online_restriction('00000000-0000-0000-0000-0000000127b2', true, 'spam');
SELECT public.set_online_restriction('00000000-0000-0000-0000-0000000127d4', true, 'x');
DO $$ BEGIN
  ASSERT (SELECT count(*) FROM public.get_restricted_users() WHERE user_id IN
           ('00000000-0000-0000-0000-0000000127b2','00000000-0000-0000-0000-0000000127d4')) = 2, 'restricted list';
  ASSERT (SELECT online_restricted AND app_version='9.9.9' FROM public.get_all_users_summary()
           WHERE user_id='00000000-0000-0000-0000-0000000127b2'), 'summary';
  ASSERT (SELECT online_restricted_reason='spam' FROM public.search_users('usr127b')
           WHERE user_id='00000000-0000-0000-0000-0000000127b2'), 'search';
  ASSERT (SELECT NOT online_restricted FROM public.get_all_users_summary()
           WHERE user_id='00000000-0000-0000-0000-0000000127c3'), 'no profile → not restricted';
END $$;
SELECT public.set_online_restriction('00000000-0000-0000-0000-0000000127b2', false);
RESET ROLE;

-- d4 kendini kısıtlı görür; is_online_restricted aynı sonucu verir
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000127d4","role":"authenticated"}',true);
DO $$ BEGIN
  ASSERT (SELECT is_restricted AND reason='x' FROM public.am_i_online_restricted()), 'd4 restricted';
  ASSERT public.is_online_restricted(), 'is_online_restricted';
END $$;
RESET ROLE;
DO $$ BEGIN
  ASSERT NOT EXISTS (SELECT 1 FROM public.profiles_private WHERE user_id='00000000-0000-0000-0000-0000000127b2' AND online_restricted), 'b2 unrestricted';
END $$;

-- ban: d4'ün kısıtı temizlenir, profil anonimleşir
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000127a1","role":"authenticated"}',true);
SELECT public.ban_user('00000000-0000-0000-0000-0000000127d4', 'bye');
RESET ROLE;
DO $$ BEGIN
  ASSERT (SELECT display_name='[banned user]' FROM public.profiles WHERE user_id='00000000-0000-0000-0000-0000000127d4'), 'ban profile';
  ASSERT NOT EXISTS (SELECT 1 FROM public.profiles_private WHERE user_id='00000000-0000-0000-0000-0000000127d4' AND online_restricted), 'ban clears restriction';
END $$;

-- profil silinince özel satır da gider
DELETE FROM public.profiles WHERE user_id='00000000-0000-0000-0000-0000000127b2';
DO $$ BEGIN ASSERT NOT EXISTS (SELECT 1 FROM public.profiles_private WHERE user_id='00000000-0000-0000-0000-0000000127b2'), 'cascade'; END $$;

SELECT '127 OK';
ROLLBACK;
