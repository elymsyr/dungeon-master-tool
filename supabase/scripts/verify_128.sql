-- ============================================================================
-- verify_128.sql — güvenlik sertleştirmesi 3 (128) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run (ya da psql).
-- Sonunda ROLLBACK var; başarılıysa "128 OK" notice'i döner, aksi halde ilk
-- başarısız assertion exception olarak patlar.
--
-- Kapsam:
--   1. world_members: DM kimseyi eklemez / güncellemez, yalnız çıkarır; katılma
--      akışı (answer_join_request) ve DM satırı çalışmaya devam eder.
--   2. worlds.owner_id devredilemez; doğrudan INSERT dünya sınırına tabi.
--   3. Karakterin sahibi dünyanın üyesi olmalı; kendi karakteri, atama RPC'si,
--      üye çıkınca bırakma bozulmadı.
--   4. created_at / download_count istemciden yazılamaz; definer sayaç çalışır.
--   5. Kısıtlı kullanıcı: UPDATE'ler, marketplace ve 4 RPC kapalı, silme açık;
--      is_online_restricted başkasını sorgulamaz.
--   6. Sohbet başlığı ≤ 100, grup üyesi ≤ 50.
--   7. Medya: kota rezervasyonu yapana yazılır, sahiplik taşımaz; onaylanmayan
--      rezervasyon 2 saatte düşer; aynı sha'da dünya kapsamı önce gelir.
--   8. log_dice_roll dakikada 60'ta durur.
--   9. Karakter updated_at'i gelecekte olamaz; DM'in sonraki yazımı geçer.
--  10. Yeni trigger fonksiyonları istemciden çağrılamaz.
--  11. Davet kodu random() değil gen_random_uuid() baytından; biçim aynı.
--  12. publish_world'ün hatası dünyanın sahibini söylemez.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_dm   UUID := gen_random_uuid();   -- dünya sahibi
  v_pl   UUID := gen_random_uuid();   -- oyuncu 1
  v_pl2  UUID := gen_random_uuid();   -- oyuncu 2
  v_out  UUID := gen_random_uuid();   -- dünyada üye değil
  v_join UUID := gen_random_uuid();   -- katılma isteği
  v_lv   UUID := gen_random_uuid();   -- çıkarılacak üye
  v_rs   UUID := gen_random_uuid();   -- kısıtlı kullanıcı
  v_cnt  UUID := gen_random_uuid();   -- dünya sınırı
  v_max  INT  := public.max_online_worlds_per_user();
  v_n    BIGINT;
  v_ok   BOOLEAN;
  v_id   UUID;
  v_ts   TIMESTAMPTZ;
  v_txt  TEXT;
  v_res  JSONB;
  v_post_rs UUID; v_game_rs UUID; v_list_rs UUID; v_conv_rs UUID;
  v_list UUID; v_post UUID;
BEGIN
  INSERT INTO auth.users (id, aud, role, email) VALUES
    (v_dm,   'authenticated', 'authenticated', 'dm128@test.local'),
    (v_pl,   'authenticated', 'authenticated', 'pl128@test.local'),
    (v_pl2,  'authenticated', 'authenticated', 'pl2128@test.local'),
    (v_out,  'authenticated', 'authenticated', 'out128@test.local'),
    (v_join, 'authenticated', 'authenticated', 'join128@test.local'),
    (v_lv,   'authenticated', 'authenticated', 'lv128@test.local'),
    (v_rs,   'authenticated', 'authenticated', 'rs128@test.local'),
    (v_cnt,  'authenticated', 'authenticated', 'cnt128@test.local');
  INSERT INTO public.profiles (user_id, username) VALUES
    (v_dm, 'v128dm'), (v_pl, 'v128pl'), (v_pl2, 'v128pl2'), (v_out, 'v128out'),
    (v_join, 'v128join'), (v_lv, 'v128lv'), (v_rs, 'v128rs'), (v_cnt, 'v128cnt')
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.worlds (id, owner_id, world_name) VALUES ('w128', v_dm, 'W128');
  INSERT INTO public.world_members (world_id, user_id, role) VALUES
    ('w128', v_pl, 'player'), ('w128', v_pl2, 'player'), ('w128', v_lv, 'player')
  ON CONFLICT DO NOTHING;
  ASSERT (SELECT role FROM public.world_members
           WHERE world_id = 'w128' AND user_id = v_dm) = 'dm',
    '0.1 worlds tetikleyicisi DM satırını yazmadı';

  -- ══ 1 — world_members: DM yalnız çıkarır ═══════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);

  v_ok := false;
  BEGIN
    INSERT INTO public.world_members (world_id, user_id, role)
      VALUES ('w128', v_out, 'player');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '1.1 DM rızasız üye ekleyebildi';

  BEGIN
    UPDATE public.world_members SET user_id = v_out
     WHERE world_id = 'w128' AND user_id = v_pl;
    UPDATE public.world_members SET role = 'dm'
     WHERE world_id = 'w128' AND user_id = v_pl2;
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM set_config('role', 'postgres', true);
  ASSERT EXISTS (SELECT 1 FROM public.world_members
                  WHERE world_id = 'w128' AND user_id = v_pl AND role = 'player'),
    '1.2 DM üyenin user_id''sini değiştirebildi';
  ASSERT EXISTS (SELECT 1 FROM public.world_members
                  WHERE world_id = 'w128' AND user_id = v_pl2 AND role = 'player'),
    '1.3 DM oyuncuyu DM yapabildi';
  ASSERT NOT EXISTS (SELECT 1 FROM public.world_members
                      WHERE world_id = 'w128' AND user_id = v_out),
    '1.4 kimse eklenmemeliydi';

  PERFORM set_config('role', 'authenticated', true);
  SELECT count(*) INTO v_n FROM public.world_members WHERE world_id = 'w128';
  ASSERT v_n = 4, format('1.5 DM üye listesini göremiyor (%s)', v_n);

  -- Katılma: istek → DM kabul (definer) hâlâ üye yazar.
  PERFORM set_config('role', 'postgres', true);
  INSERT INTO public.world_join_requests (world_id, user_id) VALUES ('w128', v_join);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.answer_join_request('w128', v_join, true);
  PERFORM set_config('role', 'postgres', true);
  ASSERT EXISTS (SELECT 1 FROM public.world_members
                  WHERE world_id = 'w128' AND user_id = v_join AND role = 'player'),
    '1.6 answer_join_request üye yazamadı';

  -- DM çıkarır, oyuncu kendi çıkar.
  PERFORM set_config('role', 'authenticated', true);
  DELETE FROM public.world_members WHERE world_id = 'w128' AND user_id = v_join;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '1.7 DM oyuncuyu çıkaramadı';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl2, 'role', 'authenticated')::text, true);
  DELETE FROM public.world_members WHERE world_id = 'w128' AND user_id = v_pl2;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '1.8 oyuncu kendi çıkamadı';
  PERFORM set_config('role', 'postgres', true);
  INSERT INTO public.world_members (world_id, user_id, role)
    VALUES ('w128', v_pl2, 'player');

  -- Üye olmayan kimse kendini ekleyemez.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_out, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_ok := false;
  BEGIN
    INSERT INTO public.world_members (world_id, user_id, role)
      VALUES ('w128', v_out, 'player');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '1.9 üye olmayan kendini ekleyebildi';

  -- ══ 2 — Sahiplik, dünya sayısı ═════════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  v_ok := false;
  BEGIN
    UPDATE public.worlds SET owner_id = v_pl WHERE id = 'w128';
  EXCEPTION WHEN insufficient_privilege THEN
    v_ok := SQLERRM LIKE '%owner_id%';
  END;
  ASSERT v_ok, '2.1 DM dünyanın owner_id''sini devredebildi';
  UPDATE public.worlds SET world_name = 'W128 yeni' WHERE id = 'w128';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '2.2 sahibin dünya güncellemesi bozuldu';

  INSERT INTO public.worlds (id, owner_id, world_name) VALUES ('w128b', v_dm, 'B');
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT role FROM public.world_members
           WHERE world_id = 'w128b' AND user_id = v_dm) = 'dm',
    '2.3 doğrudan INSERT sonrası DM satırı yok';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_cnt, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  FOR i IN 1..v_max LOOP
    INSERT INTO public.worlds (id, owner_id, world_name)
      VALUES ('w128c' || i, v_cnt, 'C' || i);
  END LOOP;
  v_ok := false;
  BEGIN
    INSERT INTO public.worlds (id, owner_id, world_name)
      VALUES ('w128cx', v_cnt, 'CX');
  EXCEPTION WHEN check_violation THEN v_ok := true;
  END;
  ASSERT v_ok, '2.4 doğrudan INSERT dünya sınırını aştı';
  DELETE FROM public.worlds WHERE id = 'w128c1';
  INSERT INTO public.worlds (id, owner_id, world_name) VALUES ('w128cy', v_cnt, 'CY');

  -- ══ 3 — Karakter sahibi üye olmalı ═════════════════════════════════════
  PERFORM set_config('role', 'postgres', true);
  INSERT INTO public.world_characters (id, world_id, owner_id, template_id, template_name)
    VALUES ('c128o', 'w128', NULL,  't', 'T'),
           ('c128r', 'w128', v_lv,  't', 'T');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_ok := false;
  BEGIN
    UPDATE public.world_characters SET owner_id = v_out WHERE id = 'c128o';
  EXCEPTION WHEN insufficient_privilege THEN
    v_ok := SQLERRM LIKE '%member%';
  END;
  ASSERT v_ok, '3.1 DM üye olmayana karakter verebildi';
  v_ok := false;
  BEGIN
    INSERT INTO public.world_characters (id, world_id, owner_id, template_id, template_name)
      VALUES ('c128x', 'w128', v_out, 't', 'T');
  EXCEPTION WHEN insufficient_privilege THEN
    v_ok := SQLERRM LIKE '%member%';
  END;
  ASSERT v_ok, '3.2 DM üye olmayan sahipli karakter ekleyebildi';
  v_ok := false;
  BEGIN
    PERFORM public.assign_character('c128o', v_out);
  EXCEPTION WHEN SQLSTATE 'P0006' THEN v_ok := true;
  END;
  ASSERT v_ok, '3.3 assign_character üye olmayanı kabul etti';

  UPDATE public.world_characters SET owner_id = v_pl2 WHERE id = 'c128o';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '3.4 DM üyeye karakter veremedi';
  UPDATE public.world_characters SET owner_id = NULL WHERE id = 'c128o';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '3.5 DM karakteri bırakamadı';
  PERFORM public.assign_character('c128o', v_pl);
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT owner_id FROM public.world_characters WHERE id = 'c128o') = v_pl,
    '3.6 assign_character sahibi yazmadı';

  -- Oyuncunun kendi (dünyasız) karakteri.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  INSERT INTO public.world_characters (id, world_id, owner_id, template_id, template_name)
    VALUES ('c128w', NULL, v_pl, 't', 'T');
  UPDATE public.world_characters SET template_name = 'T2' WHERE id = 'c128w';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '3.7 oyuncu kendi dünyasız karakterini güncelleyemedi';

  -- Üye çıkarılınca karakter bırakılır (AFTER DELETE tetikleyicisi, owner NULL).
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  DELETE FROM public.world_members WHERE world_id = 'w128' AND user_id = v_lv;
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT owner_id FROM public.world_characters WHERE id = 'c128r') IS NULL,
    '3.8 çıkarılan üyenin karakteri bırakılmadı';

  -- ══ 4 — created_at / download_count ════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  INSERT INTO public.posts (author_id, body, created_at)
    VALUES (v_pl, 'eski', '2000-01-01') RETURNING id, created_at INTO v_post, v_ts;
  ASSERT v_ts = now(), format('4.1 post created_at istemciden geldi (%s)', v_ts);
  UPDATE public.posts SET created_at = '2099-01-01' WHERE id = v_post;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '4.2 post güncellemesi bozuldu';
  ASSERT (SELECT created_at FROM public.posts WHERE id = v_post) = now(),
    '4.3 post created_at güncellendi';

  INSERT INTO public.marketplace_listings
      (owner_id, item_type, title, content_hash, payload_path, download_count, created_at)
    VALUES (v_pl, 'package', 'v128', 'h128', 'p128', 5000, '2000-01-01')
    RETURNING id INTO v_list;
  ASSERT (SELECT download_count = 0 AND created_at = now()
            FROM public.marketplace_listings WHERE id = v_list),
    '4.4 listing sayaç / tarih istemciden geldi';
  UPDATE public.marketplace_listings SET download_count = 9999, changelog = 'v128b'
   WHERE id = v_list;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '4.5 listing güncellemesi bozuldu';
  ASSERT (SELECT download_count = 0 AND changelog = 'v128b'
            FROM public.marketplace_listings WHERE id = v_list),
    '4.6 download_count istemciden güncellendi';

  INSERT INTO public.game_listings (owner_id, title, created_at)
    VALUES (v_pl, 'oyun ilani', '2000-01-01') RETURNING id, created_at INTO v_id, v_ts;
  ASSERT v_ts = now(), '4.7 game_listings created_at istemciden geldi';

  -- definer sayaç çalışır
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  ASSERT public.increment_listing_downloads(v_list) = 1, '4.8 sayaç artmadı';
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT download_count FROM public.marketplace_listings WHERE id = v_list) = 1,
    '4.9 sayaç yazılmadı';
  -- yönetici yolu (SQL editörü / service_role) hâlâ değiştirebilir
  UPDATE public.posts SET created_at = '2001-01-01' WHERE id = v_post;
  ASSERT (SELECT created_at FROM public.posts WHERE id = v_post) = '2001-01-01',
    '4.10 postgres rolü created_at değiştiremedi';

  -- ══ 5 — Kısıtlı kullanıcı ══════════════════════════════════════════════
  INSERT INTO public.posts (author_id, body) VALUES (v_rs, 'rs') RETURNING id INTO v_post_rs;
  INSERT INTO public.game_listings (owner_id, title) VALUES (v_rs, 'rs game')
    RETURNING id INTO v_game_rs;
  INSERT INTO public.marketplace_listings (owner_id, item_type, title, content_hash, payload_path)
    VALUES (v_rs, 'package', 'rs', 'hrs', 'prs') RETURNING id INTO v_list_rs;
  INSERT INTO public.conversations (is_group, title, created_by)
    VALUES (true, 'rs', v_rs) RETURNING id INTO v_conv_rs;
  INSERT INTO public.profiles_private (user_id, online_restricted)
    VALUES (v_rs, true)
  ON CONFLICT (user_id) DO UPDATE SET online_restricted = true;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_rs, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  ASSERT public.is_online_restricted(), '5.0 is_online_restricted() kendi durumunu görmüyor';
  UPDATE public.posts SET body = 'reklam' WHERE id = v_post_rs;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 0, '5.1 kısıtlı kullanıcı post''unu güncelledi';
  UPDATE public.game_listings SET title = 'reklam' WHERE id = v_game_rs;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 0, '5.2 kısıtlı kullanıcı oyun ilanını güncelledi';
  UPDATE public.marketplace_listings SET changelog = 'reklam' WHERE id = v_list_rs;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 0, '5.3 kısıtlı kullanıcı listing''ini güncelledi';
  v_ok := false;
  BEGIN
    INSERT INTO public.marketplace_listings
        (owner_id, item_type, title, content_hash, payload_path)
      VALUES (v_rs, 'package', 'yeni', 'h', 'p');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.4 kısıtlı kullanıcı listing açtı';
  v_ok := false;
  BEGIN
    PERFORM public.publish_listing_snapshot(NULL::uuid, 'package', 't', 'd', 'en',
      ARRAY[]::text[], NULL, 'h', 'p', 1::bigint);
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.5 kısıtlı kullanıcı publish_listing_snapshot çağırdı';
  v_ok := false;
  BEGIN
    PERFORM public.update_listing_cover(v_list_rs, 'abc');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.6 kısıtlı kullanıcı kapak güncelledi';
  v_ok := false;
  BEGIN
    PERFORM public.create_group_conversation('t', ARRAY[]::uuid[]);
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.7 kısıtlı kullanıcı grup sohbeti açtı';
  v_ok := false;
  BEGIN
    PERFORM public.rename_conversation(v_conv_rs, 'yeni');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.8 kısıtlı kullanıcı sohbeti yeniden adlandırdı';
  v_ok := false;
  BEGIN
    INSERT INTO public.conversations (is_group, title, created_by)
      VALUES (true, 'yeni', v_rs);
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '5.9 kısıtlı kullanıcı doğrudan sohbet açtı';
  DELETE FROM public.posts WHERE id = v_post_rs;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '5.10 kısıtlı kullanıcı kendi post''unu silemiyor';

  -- başkasının durumu sorgulanamaz
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  ASSERT NOT public.is_online_restricted(v_rs),
    '5.11 is_online_restricted başkasının moderasyon durumunu sızdırdı';
  ASSERT NOT public.is_online_restricted(), '5.12 kısıtsız kullanıcı kısıtlı görünüyor';

  -- kısıtsız kullanıcı için aynı yollar çalışır
  v_id := public.publish_listing_snapshot(NULL::uuid, 'package', 't', 'd', 'en',
            ARRAY[]::text[], NULL, 'h', 'p', 1::bigint);
  ASSERT v_id IS NOT NULL, '5.13 kısıtsız kullanıcı publish_listing_snapshot yapamadı';
  PERFORM public.update_listing_cover(v_id, 'abc');
  ASSERT (SELECT cover_image_b64 FROM public.marketplace_listings WHERE id = v_id) = 'abc',
    '5.14 kapak güncellenmedi';
  UPDATE public.marketplace_listings SET changelog = 'v128c' WHERE id = v_id;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '5.15 kısıtsız kullanıcı listing güncelleyemedi';

  -- ══ 6 — Sohbet sınırları ═══════════════════════════════════════════════
  v_ok := false;
  BEGIN
    PERFORM public.create_group_conversation(repeat('x', 101), ARRAY[]::uuid[]);
  EXCEPTION WHEN SQLSTATE '22023' THEN v_ok := true;
  END;
  ASSERT v_ok, '6.1 101 karakterlik grup başlığı kabul edildi';
  v_ok := false;
  BEGIN
    PERFORM public.create_group_conversation('t',
      ARRAY(SELECT gen_random_uuid() FROM generate_series(1, 51)));
  EXCEPTION WHEN SQLSTATE '22023' THEN v_ok := true;
  END;
  ASSERT v_ok, '6.2 51 üyeli grup kabul edildi';
  v_id := public.create_group_conversation('grup', ARRAY[v_pl2]);
  ASSERT v_id IS NOT NULL, '6.3 normal grup açılamadı';
  v_ok := false;
  BEGIN
    PERFORM public.rename_conversation(v_id, repeat('y', 101));
  EXCEPTION WHEN SQLSTATE '22023' THEN v_ok := true;
  END;
  ASSERT v_ok, '6.4 101 karakterlik yeni başlık kabul edildi';
  PERFORM public.rename_conversation(v_id, '  yeni  ');
  ASSERT (SELECT title FROM public.conversations WHERE id = v_id) = 'yeni',
    '6.5 yeniden adlandırma bozuldu';
  v_ok := false;
  BEGIN
    INSERT INTO public.conversations (is_group, title, created_by)
      VALUES (true, repeat('z', 101), v_pl);
  EXCEPTION WHEN check_violation THEN v_ok := true;
  END;
  ASSERT v_ok, '6.6 doğrudan INSERT 101 karakterlik başlığı geçirdi';

  -- ══ 7 — Medya kotası ═══════════════════════════════════════════════════
  PERFORM set_config('role', 'postgres', true);
  INSERT INTO public.world_characters (id, world_id, owner_id, template_id, template_name)
    VALUES ('c128m', 'w128', v_pl, 't', 'T');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_res := public.media_reserve('character', 'c128m', jsonb_build_array(
    jsonb_build_object('sha', repeat('a', 64), 'ext', '.png', 'bytes', 1000,
                       'kind', 'world_entity_image', 'mime', 'image/png')));
  ASSERT v_res->'upload' ? repeat('a', 64), '7.1 rezervasyon upload listesine girmedi';
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT reserved_by FROM public.world_media WHERE sha256 = repeat('a', 64)) = v_pl,
    '7.2 reserved_by rezervasyonu yapana yazılmadı';
  ASSERT (SELECT user_used FROM public._media_usage(v_pl)) = 1000,
    '7.3 kota rezervasyonu yapana yazılmadı';

  -- DM karakteri başkasına devredince bayt taşınmaz
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.assign_character('c128m', v_pl2);
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT user_used FROM public._media_usage(v_pl2)) = 0,
    '7.4 devir alanın kotasına bayt yazdı';
  ASSERT (SELECT user_used FROM public._media_usage(v_pl)) = 1000,
    '7.5 devirden sonra bayt eski sahibin kotasından çıktı';

  -- DM, oyuncunun karakter kapsamına rezerve ederse kendi kotasından gider
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.media_reserve('character', 'c128m', jsonb_build_array(
    jsonb_build_object('sha', repeat('b', 64), 'ext', '.png', 'bytes', 2000,
                       'kind', 'world_entity_image', 'mime', 'image/png')));
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT user_used FROM public._media_usage(v_dm)) = 2000,
    '7.6 DM rezervasyonu DM''e yazılmadı';
  ASSERT (SELECT user_used FROM public._media_usage(v_pl2)) = 0,
    '7.7 DM rezervasyonu oyuncunun kotasını doldurdu';

  -- 2 saatten eski onaysız rezervasyon düşer; yenisi ve onaylı olan kalır
  INSERT INTO public.world_media
      (world_id, sha256, ext, bytes, kind, mime, uploaded, created_at, reserved_by)
    VALUES
      ('w128', repeat('c', 64), '.png', 5, 'world_entity_image', 'image/png',
       false, now() - interval '3 hours', v_dm),
      ('w128', repeat('d', 64), '.png', 5, 'world_entity_image', 'image/png',
       false, now() - interval '1 hour',  v_dm),
      ('w128', repeat('e', 64), '.png', 5, 'world_entity_image', 'image/png',
       true,  now() - interval '3 hours', v_dm);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.media_reserve('world', 'w128', '[]'::jsonb);
  PERFORM set_config('role', 'postgres', true);
  ASSERT NOT EXISTS (SELECT 1 FROM public.world_media WHERE sha256 = repeat('c', 64)),
    '7.8 2 saatten eski onaysız rezervasyon düşmedi';
  ASSERT EXISTS (SELECT 1 FROM public.world_media WHERE sha256 = repeat('d', 64)),
    '7.9 1 saatlik rezervasyon düştü';
  ASSERT EXISTS (SELECT 1 FROM public.world_media WHERE sha256 = repeat('e', 64)),
    '7.10 onaylı medya düştü';

  -- aynı sha iki kapsamdaysa dünya kapsamı önce gelir
  INSERT INTO public.world_media
      (world_id, character_id, sha256, ext, bytes, kind, mime, uploaded, created_at, reserved_by)
    VALUES (NULL, 'c128m', repeat('f', 64), '.png', 5, 'world_entity_image',
            'image/png', true, '2026-01-01', v_pl);
  INSERT INTO public.world_media
      (world_id, sha256, ext, bytes, kind, mime, uploaded, created_at, reserved_by)
    VALUES ('w128', repeat('f', 64), '.png', 5, 'world_entity_image',
            'image/png', true, '2026-06-01', v_dm);
  SELECT r2_key INTO v_txt FROM public.media_sign_get(v_pl2, ARRAY[repeat('f', 64)]);
  ASSERT v_txt = 'worlds/w128/' || repeat('f', 64) || '.png',
    format('7.11 aynı sha''da dünya kapsamı önce gelmedi (%s)', v_txt);

  -- ══ 8 — log_dice_roll hız sınırı ═══════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  FOR i IN 1..60 LOOP
    ASSERT public.log_dice_roll('w128', 'Kahraman', 'roll', 'd20', i, '1d20=' || i),
      format('8.1 %s. zar kaydedilmedi', i);
  END LOOP;
  ASSERT NOT public.log_dice_roll('w128', 'Kahraman', 'roll', 'd20', 1, '1d20=1'),
    '8.2 dakikada 60 sınırı yok';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl2, 'role', 'authenticated')::text, true);
  ASSERT public.log_dice_roll('w128', 'Kahraman', 'roll', 'd20', 1, '1d20=1'),
    '8.3 sınır kişi başı değil';
  PERFORM set_config('role', 'postgres', true);
  SELECT count(*) INTO v_n FROM public.world_dice_rolls
   WHERE world_id = 'w128' AND user_id = v_pl;
  ASSERT v_n = 60, format('8.4 yazılan zar sayısı %s', v_n);

  -- ══ 9 — Gelecek tarihli updated_at ═════════════════════════════════════
  INSERT INTO public.world_characters (id, world_id, owner_id, template_id, template_name)
    VALUES ('c128t', 'w128', v_pl2, 't', 'T');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl2, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  UPDATE public.world_characters SET updated_at = '2099-01-01' WHERE id = 'c128t';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '9.1 oyuncunun kendi güncellemesi bozuldu';
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT updated_at FROM public.world_characters WHERE id = 'c128t')
         <= now() + interval '1 minute',
    '9.2 updated_at gelecekte kaldı';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  UPDATE public.world_characters
     SET template_name = 'DM düzenledi', updated_at = now() + interval '2 minutes'
   WHERE id = 'c128t';
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT template_name FROM public.world_characters WHERE id = 'c128t')
         = 'DM düzenledi',
    '9.3 DM''in yazımı gelecek damgalı satır yüzünden yutuldu';

  -- ══ 10 — Mühür ═════════════════════════════════════════════════════════
  ASSERT NOT EXISTS (
    SELECT 1 FROM pg_proc p
     WHERE p.pronamespace = 'public'::regnamespace
       AND p.proname IN ('tg_worlds_owner_immutable', 'tg_char_owner_must_be_member',
                         'enforce_world_count', 'tg_pin_created_at',
                         'tg_pin_download_count', 'tg_clamp_future_updated_at')
       AND (has_function_privilege('authenticated', p.oid, 'EXECUTE')
            OR has_function_privilege('anon', p.oid, 'EXECUTE'))),
    '10.1 yeni trigger fonksiyonu istemciden çağrılabiliyor';
  ASSERT has_function_privilege('authenticated', 'public.is_online_restricted(uuid)', 'EXECUTE')
     AND has_function_privilege('authenticated', 'public.media_reserve(text,text,jsonb)', 'EXECUTE')
     AND has_function_privilege('authenticated', 'public.log_dice_roll(text,text,text,text,integer,text)', 'EXECUTE'),
    '10.2 authenticated bir istemci fonksiyonunu kaybetti';
  ASSERT (SELECT count(*) FROM pg_trigger
           WHERE tgname = 'trg_pin_created_at' AND NOT tgisinternal) = 4,
    '10.3 created_at mührü 4 tabloda değil';

  -- ══ 11 — Davet kodu kriptografik rastgelelikle ═════════════════════════
  ASSERT NOT EXISTS (
    SELECT 1 FROM pg_proc p
     WHERE p.pronamespace = 'public'::regnamespace
       AND p.proname IN ('create_world_invite', 'ensure_world_invite')
       AND pg_get_functiondef(p.oid) LIKE '%random()%'),
    '11.1 davet kodu hâlâ random() ile';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_txt := public.regenerate_world_invite('w128');
  ASSERT v_txt ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$',
    format('11.2 ensure kodu bozuk: %s', v_txt);
  ASSERT public.ensure_world_invite('w128') = v_txt, '11.3 aktif kod değişti';
  PERFORM set_config('role', 'postgres', true);
  DELETE FROM public.world_invites WHERE world_id = 'w128';
  PERFORM set_config('role', 'authenticated', true);
  v_txt := public.create_world_invite('w128', 3600, 1);
  ASSERT v_txt ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$',
    format('11.4 create kodu bozuk: %s', v_txt);

  -- ══ 12 — publish_world hatası sahibin id'sini vermez ════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_out, 'role', 'authenticated')::text, true);
  v_txt := NULL;
  BEGIN
    PERFORM public.publish_world('w128', 'gasp', NULL, NULL);
  EXCEPTION WHEN insufficient_privilege THEN v_txt := SQLERRM;
  END;
  ASSERT v_txt IS NOT NULL, '12.1 başkasının dünyası yayınlanabildi';
  ASSERT position(v_dm::text IN v_txt) = 0,
    format('12.2 hata sahibin id''sini veriyor: %s', v_txt);
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT world_name FROM public.worlds WHERE id = 'w128') <> 'gasp',
    '12.3 başkası dünyanın adını değiştirdi';

  RAISE NOTICE '128 OK';
END $$;

ROLLBACK;
