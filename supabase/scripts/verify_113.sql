-- ============================================================================
-- verify_113.sql — güvenlik sertleştirmesi 2 (113) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run.
-- Sonunda ROLLBACK var; başarılıysa "113 OK" notice'i döner, aksi halde ilk
-- başarısız assertion exception olarak patlar.
--
-- Kapsam:
--   1. anon'un çağırabildiği definer fonksiyon yalnız list_notifications;
--      yeni fonksiyon anon'a açık doğmuyor; next_*_revision ve
--      get_user_total_storage_used istemciye kapalı.
--   2. pub_asset_release: anon ve sub'sız çağrı reddedilir, başkasının ref'i
--      silinmez, sahibininki silinir.
--   3. profiles: online_restricted güncellenemez, satır silinemez;
--      istemcinin update ve upsert'ü çalışır.
--   4. world_media: oyuncu dünya kapsamını görmez, DM görür.
--   5. Storage: avatars'ta 10 dosyadan sonrası reddedilir, sayım kişi başı;
--      post-images / free-media normal yüklemeyi geçirir.
--   6. İndirme sayacı kişi başı bir kez artar; var olmayan listing'de 0.
--   7. campaign-backups politikası kalmadı; iki trigger'da search_path sabit.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_a     UUID := gen_random_uuid();   -- ref / listing sahibi
  v_b     UUID := gen_random_uuid();   -- başka bir kullanıcı (kısıtlı)
  v_dm    UUID := gen_random_uuid();
  v_pl    UUID := gen_random_uuid();
  v_sha   TEXT := repeat('d', 64);
  v_list  UUID;
  v_names TEXT[];
  v_n     BIGINT;
  v_ok    BOOLEAN;
BEGIN
  INSERT INTO auth.users (id, aud, role, email) VALUES
    (v_a,  'authenticated', 'authenticated', 'a113@test.local'),
    (v_b,  'authenticated', 'authenticated', 'b113@test.local'),
    (v_dm, 'authenticated', 'authenticated', 'dm113@test.local'),
    (v_pl, 'authenticated', 'authenticated', 'pl113@test.local');
  INSERT INTO public.profiles (user_id, username) VALUES
    (v_a, 'verify113a'), (v_b, 'verify113b')
  ON CONFLICT (user_id) DO NOTHING;

  -- ══ 1 — EXECUTE yüzeyi ═════════════════════════════════════════════════
  SELECT array_agg(p.proname::text ORDER BY p.proname) INTO v_names
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.prosecdef
     AND p.prorettype <> 'trigger'::regtype
     AND has_function_privilege('anon', p.oid, 'EXECUTE');
  ASSERT v_names = ARRAY['list_notifications', 'subscribe_newsletter'],
    format('1.1 anon''un çağırabildiği definer fonksiyonlar: %s', v_names);
  ASSERT NOT has_function_privilege('authenticated', 'public.next_world_revision(text)', 'EXECUTE')
     AND NOT has_function_privilege('authenticated', 'public.next_package_revision(text)', 'EXECUTE')
     AND NOT has_function_privilege('authenticated', 'public.get_user_total_storage_used(uuid)', 'EXECUTE'),
    '1.2 authenticated iç fonksiyonları çağırabiliyor';
  ASSERT has_function_privilege('authenticated', 'public.pub_asset_release(text,text)', 'EXECUTE')
     AND has_function_privilege('authenticated', 'public.increment_listing_downloads(uuid)', 'EXECUTE')
     AND has_function_privilege('authenticated', 'public.list_notifications()', 'EXECUTE')
     AND has_function_privilege('authenticated', 'public.my_storage_object_count(text)', 'EXECUTE'),
    '1.3 authenticated bir istemci fonksiyonunu kaybetti';

  CREATE FUNCTION public.v113_probe() RETURNS INT LANGUAGE sql AS 'SELECT 1';
  ASSERT NOT has_function_privilege('anon', 'public.v113_probe()', 'EXECUTE'),
    '1.4 yeni fonksiyon anon''a açık doğdu (global varsayılan tutmadı)';
  ASSERT has_function_privilege('authenticated', 'public.v113_probe()', 'EXECUTE'),
    '1.5 yeni fonksiyon authenticated''a kapalı doğdu';

  -- ══ 2 — pub_asset_release ══════════════════════════════════════════════
  INSERT INTO public.pub_assets (sha256, ext, bytes, mime_type)
    VALUES (v_sha, '.png', 1234, 'image/png');
  INSERT INTO public.pub_asset_refs (sha256, owner_id, ref_key)
    VALUES (v_sha, v_a, 'v113-listing');

  PERFORM set_config('request.jwt.claims', '{"role":"anon"}', true);
  PERFORM set_config('role', 'anon', true);
  BEGIN
    PERFORM public.pub_asset_release('v113-listing');
    RAISE EXCEPTION '2.1 anon pub_asset_release çağırabildi';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  PERFORM set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  PERFORM set_config('role', 'authenticated', true);
  BEGIN
    PERFORM public.pub_asset_release('v113-listing');
    RAISE EXCEPTION '2.2 sub''suz çağrı reddedilmedi';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  ASSERT public.pub_asset_release('v113-listing') = 0,
    '2.3 başkasının ref''i silindi';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  ASSERT public.pub_asset_release('v113-listing') = 1,
    '2.4 sahibi kendi ref''ini bırakamadı';
  PERFORM set_config('role', 'postgres', true);

  -- ══ 3 — profiles ═══════════════════════════════════════════════════════
  -- 127'den beri kısıt profiles_private'ta
  INSERT INTO public.profiles_private (user_id, online_restricted) VALUES (v_b, true);
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  BEGIN
    UPDATE public.profiles_private SET online_restricted = false WHERE user_id = v_b;
    RAISE EXCEPTION '3.1 kısıtlı kullanıcı kısıtını kaldırabildi';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    DELETE FROM public.profiles WHERE user_id = v_b;
    RAISE EXCEPTION '3.2 kullanıcı profil satırını silebildi';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  UPDATE public.profiles SET bio = 'v113', hidden_from_discover = true,
                             updated_at = now()
   WHERE user_id = v_b;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '3.3 istemcinin profil güncellemesi geçmedi';
  -- PostgREST upsert'ü: INSERT ... ON CONFLICT DO UPDATE SET <gönderilen kolonlar>
  INSERT INTO public.profiles (user_id, username, display_name, bio, avatar_url, updated_at)
    VALUES (v_b, 'verify113b', 'B', 'v113', NULL, now())
  ON CONFLICT (user_id) DO UPDATE
    SET user_id = EXCLUDED.user_id, username = EXCLUDED.username,
        display_name = EXCLUDED.display_name, bio = EXCLUDED.bio,
        avatar_url = EXCLUDED.avatar_url, updated_at = EXCLUDED.updated_at;
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT online_restricted FROM public.profiles_private WHERE user_id = v_b),
    '3.4 online_restricted değişti';

  -- ══ 4 — world_media ════════════════════════════════════════════════════
  INSERT INTO public.worlds (id, owner_id, world_name) VALUES ('w113', v_dm, 'Dünya');
  INSERT INTO public.world_members (world_id, user_id, role) VALUES
    ('w113', v_dm, 'dm'), ('w113', v_pl, 'player')
    ON CONFLICT DO NOTHING;   -- worlds trigger'ı sahibin satırını zaten yazıyor
  INSERT INTO public.world_media (world_id, sha256, ext, bytes, kind, mime)
    VALUES ('w113', repeat('e', 64), '.png', 1, 'world_entity_image', 'image/png');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  SELECT count(*) INTO v_n FROM public.world_media WHERE world_id = 'w113';
  ASSERT v_n = 0, '4.1 oyuncu dünya medyasının listesini görüyor';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  SELECT count(*) INTO v_n FROM public.world_media WHERE world_id = 'w113';
  ASSERT v_n = 1, '4.2 DM kendi dünya medyasını görmüyor';
  PERFORM set_config('role', 'postgres', true);

  -- ══ 5 — Storage tavanı ═════════════════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  FOR i IN 1..10 LOOP
    INSERT INTO storage.objects (bucket_id, name, owner)
      VALUES ('avatars', v_a || '/v113_' || i || '.png', v_a);
  END LOOP;
  v_ok := false;
  BEGIN
    INSERT INTO storage.objects (bucket_id, name, owner)
      VALUES ('avatars', v_a || '/v113_11.png', v_a);
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.1 avatars tavanı (10) aşıldı';

  -- Sayım kişi başı; diğer iki bucket normal yüklemeyi geçirir.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  INSERT INTO storage.objects (bucket_id, name, owner) VALUES
    ('avatars',     v_b || '/avatar.png', v_b),
    ('post-images', v_b || '/v113.png', v_b),
    ('free-media',  v_b || '/' || repeat('f', 64) || '.png', v_b);
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT count(*) FROM pg_policies
           WHERE schemaname = 'storage' AND tablename = 'objects'
             AND (with_check LIKE '%my_storage_object_count(''post-images''::text) < 1000%'
                  OR with_check LIKE '%my_storage_object_count(''free-media''::text) < 1000%')) = 2,
    '5.2 post-images / free-media tavanı politikada yok';

  -- ══ 6 — İndirme sayacı ═════════════════════════════════════════════════
  INSERT INTO public.marketplace_listings (owner_id, item_type, title, content_hash, payload_path)
    VALUES (v_a, 'package', 'v113', 'h113', 'p113')
    RETURNING id INTO v_list;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  ASSERT public.increment_listing_downloads(v_list) = 1, '6.1 ilk indirme sayılmadı';
  ASSERT public.increment_listing_downloads(v_list) = 1, '6.2 aynı kullanıcı iki kez sayıldı';
  ASSERT public.increment_listing_downloads(gen_random_uuid()) = 0,
    '6.3 var olmayan listing 0 dönmedi';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  ASSERT public.increment_listing_downloads(v_list) = 2, '6.4 ikinci kullanıcı sayılmadı';
  PERFORM set_config('role', 'postgres', true);

  -- ══ 7 — Küçükler ═══════════════════════════════════════════════════════
  ASSERT NOT EXISTS (SELECT 1 FROM pg_policies
                      WHERE schemaname = 'storage' AND tablename = 'objects'
                        AND (qual LIKE '%campaign-backups%'
                             OR with_check LIKE '%campaign-backups%')),
    '7.1 campaign-backups politikası kaldı';
  ASSERT (SELECT proconfig FROM pg_proc
           WHERE oid = 'public.tg_skip_row()'::regprocedure) IS NOT NULL
     AND (SELECT proconfig FROM pg_proc
           WHERE oid = 'public.enforce_listing_immutability()'::regprocedure) IS NOT NULL,
    '7.2 search_path sabit değil';

  RAISE NOTICE '113 OK';
END $$;

ROLLBACK;
