-- ============================================================================
-- verify_114.sql — Auth seviyesinde ban (114) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run.
-- Sonunda ROLLBACK var; başarılıysa "114 OK" notice'i döner, aksi halde ilk
-- başarısız assertion exception olarak patlar.
--
-- Kapsam:
--   1. ban_user auth.users.banned_until'i ileri bir tarihe yazar.
--   2. Tekrar ban (ON CONFLICT DO UPDATE yolu) banlı bırakır.
--   3. unban_user banned_until'i temizler.
--   4. Banlı bir hesabın silinmesi (cascade) takılmaz.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_admin  UUID := gen_random_uuid();
  v_target UUID := gen_random_uuid();
BEGIN
  INSERT INTO auth.users (id, aud, role, email) VALUES
    (v_admin,  'authenticated', 'authenticated', 'a114@test.local'),
    (v_target, 'authenticated', 'authenticated', 't114@test.local');
  INSERT INTO public.app_admins (user_id) VALUES (v_admin);

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  -- ══ 1 — ban Auth'a yansır ══════════════════════════════════════════════
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.ban_user(v_target, 'verify 114');
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT banned_until FROM auth.users WHERE id = v_target)
         > now() + interval '99 years',
    '1.1 ban_user banned_until yazmadı';

  -- ══ 2 — tekrar ban ═════════════════════════════════════════════════════
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.ban_user(v_target, 'verify 114 again');
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT banned_until FROM auth.users WHERE id = v_target)
         > now() + interval '99 years',
    '2.1 tekrar ban banned_until''i bozdu';

  -- ══ 3 — unban temizler ═════════════════════════════════════════════════
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.unban_user(v_target);
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT banned_until FROM auth.users WHERE id = v_target) IS NULL,
    '3.1 unban_user banned_until''i temizlemedi';

  -- ══ 4 — banlı hesabı silmek takılmaz ═══════════════════════════════════
  INSERT INTO public.banned_users (user_id, reason) VALUES (v_target, 'verify 114');
  DELETE FROM auth.users WHERE id = v_target;
  ASSERT NOT EXISTS (SELECT 1 FROM public.banned_users WHERE user_id = v_target),
    '4.1 banned_users satırı cascade ile gitmedi';

  RAISE NOTICE '114 OK';
END $$;

ROLLBACK;
