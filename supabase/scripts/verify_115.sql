-- ============================================================================
-- verify_115.sql — denetim kalanları (115) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run.
-- Sonunda ROLLBACK var; başarılıysa "115 OK" notice'i döner.
--
-- Kapsam:
--   1. shared-payloads: yabancı yalnız yayındaki listing'in payload'ını görür;
--      yayından kalkanı ve sahipsiz dosyayı görmez. Sahibi kendi klasörünü,
--      admin her şeyi görür. Silme politikası yalnız admin'e açık (canlıda
--      storage.protect_delete doğrudan DELETE'i engellediği için silme
--      denenmez; politika ve is_admin() kontrol edilir).
--   2. Kopya indeksler gitti, FK indeksleri var.
--   3. world_turn_control politikası auth.uid()'i initplan'de çağırıyor.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_a    UUID := gen_random_uuid();   -- yayıncı
  v_b    UUID := gen_random_uuid();   -- başka bir kullanıcı
  v_adm  UUID := gen_random_uuid();
  v_list UUID := gen_random_uuid();
  v_live TEXT;
  v_gone TEXT;
  v_n    BIGINT;
BEGIN
  v_live := v_a || '/listings/' || v_list || '.json.gz';
  v_gone := v_a || '/listings/' || gen_random_uuid() || '.json.gz';
  INSERT INTO auth.users (id, aud, role, email) VALUES
    (v_a,   'authenticated', 'authenticated', 'a115@test.local'),
    (v_b,   'authenticated', 'authenticated', 'b115@test.local'),
    (v_adm, 'authenticated', 'authenticated', 'adm115@test.local');
  INSERT INTO public.profiles (user_id, username) VALUES
    (v_a, 'verify115a') ON CONFLICT (user_id) DO NOTHING;
  INSERT INTO public.app_admins (user_id) VALUES (v_adm);
  INSERT INTO public.marketplace_listings
      (id, owner_id, item_type, title, content_hash, payload_path)
    VALUES (v_list, v_a, 'package', 'v115', 'h115', v_live);
  INSERT INTO storage.objects (bucket_id, name, owner) VALUES
    ('shared-payloads', v_live, v_a),
    ('shared-payloads', v_gone, v_a);

  -- ══ 1 — shared-payloads ════════════════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  SELECT count(*) INTO v_n FROM storage.objects
   WHERE bucket_id = 'shared-payloads' AND name LIKE v_a || '/%';
  ASSERT v_n = 1, format('1.1 yabancı %s payload görüyor, 1 bekleniyordu', v_n);
  ASSERT EXISTS (SELECT 1 FROM storage.objects WHERE name = v_live),
    '1.2 yabancı yayındaki payload''ı okuyamıyor';
  ASSERT NOT public.is_admin(), '1.3 yabancı admin sayılıyor';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  SELECT count(*) INTO v_n FROM storage.objects
   WHERE bucket_id = 'shared-payloads' AND name LIKE v_a || '/%';
  ASSERT v_n = 2, '1.4 sahibi kendi klasörünü göremiyor';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_adm, 'role', 'authenticated')::text, true);
  ASSERT public.is_admin(), '1.5 admin is_admin() true dönmüyor';
  SELECT count(*) INTO v_n FROM storage.objects
   WHERE bucket_id = 'shared-payloads' AND name LIKE v_a || '/%';
  ASSERT v_n = 2, '1.6 admin bütün payload''ları göremiyor';
  PERFORM set_config('role', 'postgres', true);
  ASSERT EXISTS (SELECT 1 FROM pg_policies
                  WHERE schemaname = 'storage' AND tablename = 'objects'
                    AND policyname = 'shared-payloads admin delete'
                    AND cmd = 'DELETE' AND qual LIKE '%is_admin()%'),
    '1.7 admin silme politikası yok';

  -- ══ 2 — İndeksler ══════════════════════════════════════════════════════
  ASSERT to_regclass('public.idx_profiles_username') IS NULL
     AND to_regclass('public.idx_world_invites_world') IS NULL,
    '2.1 kopya indeks kaldı';
  ASSERT to_regclass('public.idx_world_dice_rolls_user') IS NOT NULL
     AND to_regclass('public.idx_entity_shares_shared_with') IS NOT NULL
     AND to_regclass('public.idx_user_package_entities_owner') IS NOT NULL,
    '2.2 FK indeksi eksik';

  -- ══ 3 — world_turn_control ═════════════════════════════════════════════
  ASSERT (SELECT qual FROM pg_policies
           WHERE tablename = 'world_turn_control'
             AND policyname = 'WTurn: dm or owner read') LIKE '%SELECT auth.uid()%',
    '3.1 auth.uid() satır başına çağrılıyor';

  RAISE NOTICE '115 OK';
END $$;

ROLLBACK;
