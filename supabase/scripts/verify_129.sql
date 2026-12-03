-- ============================================================================
-- verify_129.sql — güvenlik sertleştirmesi 4 (129) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run (ya da psql).
-- Sonunda ROLLBACK var; başarılıysa "129 OK" notice'i döner, aksi halde ilk
-- başarısız assertion exception olarak patlar.
--
-- Kapsam:
--   1. Bulut baytı: dünya / paket / karakter yazımı sayaca doğru kapsamla
--      işlenir; oyuncunun satırı DM'e yazılır; karakter dünyaya girip çıkınca
--      kapsam taşınır; artımlı sayaç baştan kurulanla aynı.
--   2. Tavan: aşan yazım reddedilir; küçülten ve silen yazım tavanı aşmış
--      kullanıcıda da geçer; dünyayı silmek takılmaz.
--   3. world_projection / world_turn_control satır tavanı.
--   4. Medya: sahte onay havuzu doldurmaz; Worker RPC'leri doğrular / siler,
--      doğrulanmış satıra dokunmaz; imza önce dünya, sonra doğrulanmış satır.
--   5. Patreon: başka bir Patreon hesabı rozeti geri alamaz; veren alır;
--      kimliği bağlı hesap source_ref'siz eski rozeti alır.
--   5b. character_revisions'ın anahtarı vekil id; revision sayacı çalışıyor.
--   6. Yetkiler: sayaç ve iç fonksiyonlar istemciye kapalı, Worker RPC'leri
--      yalnız service_role.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_dm   UUID := gen_random_uuid();   -- dünya sahibi
  v_pl   UUID := gen_random_uuid();   -- oyuncu
  v_pk   UUID := gen_random_uuid();   -- paket sahibi
  v_vic  UUID := gen_random_uuid();   -- Patreon destekçisi
  v_lnk  UUID := gen_random_uuid();   -- Patreon kimliği bağlı kullanıcı
  v_cap  BIGINT := public.max_cloud_bytes_per_user();
  v_n    BIGINT;
  v_b    BIGINT;
  v_ok   BOOLEAN;
  v_txt  TEXT;
  v_res  JSONB;
  v_sha1 TEXT := repeat('1', 64);
  v_sha2 TEXT := repeat('2', 64);
  v_sha3 TEXT := repeat('3', 64);
  v_k1 TEXT; v_k2 TEXT;
BEGIN
  INSERT INTO auth.users (id, aud, role, email, email_confirmed_at) VALUES
    (v_dm,  'authenticated', 'authenticated', 'dm129@test.local',  now()),
    (v_pl,  'authenticated', 'authenticated', 'pl129@test.local',  now()),
    (v_pk,  'authenticated', 'authenticated', 'pk129@test.local',  now()),
    (v_vic, 'authenticated', 'authenticated', 'vic129@test.local', now()),
    (v_lnk, 'authenticated', 'authenticated', 'lnk129@test.local', now());
  INSERT INTO public.profiles (user_id, username) VALUES
    (v_dm, 'v129dm'), (v_pl, 'v129pl'), (v_pk, 'v129pk'),
    (v_vic, 'v129vic'), (v_lnk, 'v129lnk')
  ON CONFLICT (user_id) DO NOTHING;

  -- ══ 1 — Sayaç ═══════════════════════════════════════════════════════════
  INSERT INTO public.worlds (id, owner_id, world_name) VALUES ('w129', v_dm, 'W129');
  INSERT INTO public.world_members (world_id, user_id, role)
    VALUES ('w129', v_pl, 'player') ON CONFLICT DO NOTHING;

  SELECT bytes INTO v_b FROM public.cloud_usage
   WHERE user_id = v_dm AND world_id = 'w129' AND character_id IS NULL;
  ASSERT v_b > 0, '1.1 dünya satırı sayılmadı';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  INSERT INTO public.world_entities (id, world_id, category_slug, name, description)
    VALUES ('e129a', 'w129', 'npc', 'A', repeat('x', 3000)),
           ('e129b', 'w129', 'npc', 'B', repeat('y', 5000));
  PERFORM set_config('role', 'postgres', true);

  SELECT bytes INTO v_n FROM public.cloud_usage
   WHERE user_id = v_dm AND world_id = 'w129' AND character_id IS NULL;
  ASSERT v_n - v_b >= 8000, format('1.2 kartlar sayılmadı (%s → %s)', v_b, v_n);

  -- Oyuncunun o dünyadaki satırı DM'e yazılır, oyuncuya değil.
  INSERT INTO public.world_mind_map_nodes (id, world_id, map_id, owner_id, label)
    VALUES ('n129', 'w129', 'm129', v_pl, repeat('z', 2000));
  ASSERT NOT EXISTS (SELECT 1 FROM public.cloud_usage WHERE user_id = v_pl),
    '1.3 oyuncunun dünyadaki satırı oyuncuya yazıldı';

  -- Karakter: dünyasızken sahibine, dünyaya girince DM'e, çıkınca geri.
  -- Oyuncu kendi karakterini yazar (128: sahibi başkasıysa üye olmalı).
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_pl, 'role', 'authenticated')::text, true);
  INSERT INTO public.world_characters (id, owner_id, template_id, template_name, payload_json)
    VALUES ('c129', v_pl, 't', 'T', repeat('c', 4000));
  ASSERT (SELECT bytes FROM public.cloud_usage
           WHERE user_id = v_pl AND character_id = 'c129' AND world_id IS NULL) > 4000,
    '1.4 dünyasız karakter sahibine yazılmadı';
  UPDATE public.world_characters SET world_id = 'w129' WHERE id = 'c129';
  ASSERT (SELECT bytes FROM public.cloud_usage
           WHERE user_id = v_pl AND character_id = 'c129') = 0,
    '1.5 dünyaya giren karakter sahibinden düşmedi';
  ASSERT (SELECT bytes FROM public.cloud_usage
           WHERE user_id = v_dm AND world_id = 'w129' AND character_id = 'c129') > 4000,
    '1.6 dünyaya giren karakter DM''e yazılmadı';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);

  -- Paket: sahibine; paket silinince sayacı da gider.
  INSERT INTO public.user_packages (id, owner_id, name) VALUES ('p129', v_pk, 'P129');
  INSERT INTO public.user_package_entities (id, package_id, owner_id, category_slug, name, description)
    VALUES ('pe129', 'p129', v_pk, 'npc', 'PE', repeat('p', 6000));
  ASSERT (SELECT bytes FROM public.cloud_usage
           WHERE user_id = v_pk AND package_id = 'p129') > 6000,
    '1.7 paket kartı sahibine yazılmadı';

  -- Güncelleme ve silme farkı doğru işler.
  UPDATE public.world_entities SET description = 'kisa' WHERE id = 'e129b';
  DELETE FROM public.world_entities WHERE id = 'e129a';

  -- Artımlı sayaç = baştan kurulan (yalnız bu testin kullanıcıları).
  CREATE TEMP TABLE _cu129 ON COMMIT DROP AS
    SELECT user_id, world_id, package_id, character_id, bytes
      FROM public.cloud_usage
     WHERE user_id IN (v_dm, v_pl, v_pk) AND bytes > 0;
  PERFORM public.cloud_usage_rebuild();
  SELECT count(*) INTO v_n FROM (
    (SELECT * FROM _cu129
     EXCEPT SELECT user_id, world_id, package_id, character_id, bytes
              FROM public.cloud_usage WHERE user_id IN (v_dm, v_pl, v_pk) AND bytes > 0)
    UNION ALL
    (SELECT user_id, world_id, package_id, character_id, bytes
       FROM public.cloud_usage WHERE user_id IN (v_dm, v_pl, v_pk) AND bytes > 0
     EXCEPT SELECT * FROM _cu129)) d;
  ASSERT v_n = 0, format('1.8 artımlı sayaç baştan kurulandan %s satırda farklı', v_n);

  DELETE FROM public.user_packages WHERE id = 'p129';
  ASSERT NOT EXISTS (SELECT 1 FROM public.cloud_usage WHERE package_id = 'p129'),
    '1.9 paket silinince sayaç kaldı';

  -- ══ 2 — Tavan ═══════════════════════════════════════════════════════════
  UPDATE public.world_entities SET description = repeat('y', 2000) WHERE id = 'e129b';
  -- DM'i tavanın 1 KB altına getir.
  SELECT sum(bytes) INTO v_n FROM public.cloud_usage WHERE user_id = v_dm;
  UPDATE public.cloud_usage SET bytes = bytes + (v_cap - v_n - 1000)
   WHERE user_id = v_dm AND world_id = 'w129' AND character_id IS NULL;

  PERFORM set_config('role', 'authenticated', true);
  v_ok := false;
  BEGIN
    INSERT INTO public.world_entities (id, world_id, category_slug, name, description)
      VALUES ('e129c', 'w129', 'npc', 'C', repeat('q', 3000));
  EXCEPTION WHEN raise_exception THEN v_ok := SQLERRM = 'cloud_quota_exceeded';
  END;
  ASSERT v_ok, '2.1 tavanı aşan kart yazıldı';
  ASSERT NOT EXISTS (SELECT 1 FROM public.world_entities WHERE id = 'e129c'),
    '2.2 reddedilen kart kaldı';

  -- Tavanı aşmış kullanıcı (sayaç tavanın üstünde): küçülten ve silen yazım
  -- geçer. Birkaç bayt bile büyüten geçmez (revision hanesi, zaman damgası):
  -- büyümeye eşik tanınsaydı küçük satırlar adım adım büyütülüp tavan aşılırdı.
  PERFORM set_config('role', 'postgres', true);
  UPDATE public.cloud_usage SET bytes = bytes + 5000
   WHERE user_id = v_dm AND world_id = 'w129' AND character_id IS NULL;
  PERFORM set_config('role', 'authenticated', true);
  UPDATE public.world_entities SET description = 'k' WHERE id = 'e129b';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '2.3 tavanı aşmış DM kartı küçültemedi';
  DELETE FROM public.world_entities WHERE id = 'e129b';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '2.3b tavanı aşmış DM kart silemedi';
  v_ok := false;
  BEGIN
    INSERT INTO public.world_entities (id, world_id, category_slug, name)
      VALUES ('e129d', 'w129', 'npc', 'D');
  EXCEPTION WHEN raise_exception THEN v_ok := true;
  END;
  ASSERT v_ok, '2.4 tavanı aşmış DM yeni kart yazabildi';

  -- Tavanı aşmış DM dünyayı silebilir (CASCADE / tombstone / karakterin
  -- SET NULL'u reddedilmez); dünyanın sayaçları gider.
  -- Dünyada hâlâ zihin haritası düğümü, karakter (SET NULL) ve tombstone var.
  DELETE FROM public.worlds WHERE id = 'w129';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  ASSERT v_n = 1, '2.5 tavanı aşmış DM dünyasını silemedi';
  PERFORM set_config('role', 'postgres', true);
  ASSERT NOT EXISTS (SELECT 1 FROM public.cloud_usage WHERE world_id = 'w129'),
    '2.6 dünya silinince sayaç kaldı';
  ASSERT NOT EXISTS (SELECT 1 FROM public.cloud_usage
                      WHERE user_id = v_dm AND bytes > 0),
    '2.7 DM''in sayacı sıfırlanmadı';

  -- ══ 3 — Canlı tabloların satır tavanı ═══════════════════════════════════
  INSERT INTO public.worlds (id, owner_id, world_name) VALUES ('w129b', v_dm, 'W129b');
  v_ok := false;
  BEGIN
    INSERT INTO public.world_projection (world_id, state_json)
      VALUES ('w129b', repeat('s', 4194305));
  EXCEPTION WHEN check_violation THEN v_ok := true;
  END;
  ASSERT v_ok, '3.1 4 MB''lık projeksiyon yazıldı';
  INSERT INTO public.world_projection (world_id, state_json)
    VALUES ('w129b', repeat('s', 50000));
  v_ok := false;
  BEGIN
    INSERT INTO public.world_turn_control
      (world_id, encounter_id, combatant_id, owner_id, origin_x, origin_y, x, y, path)
    VALUES ('w129b', 'enc', 'cmb', v_pl, 0, 0, 0, 0,
            (SELECT jsonb_agg(g) FROM generate_series(1, 20000) g));
  EXCEPTION WHEN check_violation THEN v_ok := true;
  END;
  ASSERT v_ok, '3.2 dev token yolu yazıldı';

  -- ══ 4 — Medya doğrulaması ══════════════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_dm, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.media_reserve('world', 'w129b', jsonb_build_array(
    jsonb_build_object('sha', v_sha1, 'ext', '.png', 'bytes', 1000,
                       'kind', 'world_entity_image', 'mime', 'image/png'),
    jsonb_build_object('sha', v_sha2, 'ext', '.png', 'bytes', 2000,
                       'kind', 'world_entity_image', 'mime', 'image/png')));
  PERFORM public.media_confirm('world', 'w129b', ARRAY[v_sha1, v_sha2]);
  PERFORM set_config('role', 'postgres', true);
  SELECT (public._media_usage(v_dm)).total_used INTO v_b;
  ASSERT v_b = (SELECT COALESCE(SUM(bytes), 0) FROM public.world_media
                 WHERE verified_at IS NOT NULL)
             + (SELECT COALESCE(SUM(bytes), 0) FROM public.pub_assets),
    '4.1 havuz doğrulanmamış onayı saydı';

  v_k1 := public.media_r2_key('w129b', NULL, NULL, v_sha1, '.png');
  v_k2 := public.media_r2_key('w129b', NULL, NULL, v_sha2, '.png');
  -- Parti en eskiden başlıyor; canlıda henüz doğrulanmamış yüzlerce satır
  -- varken yeni test satırları ilk 500'e girmez. Onları en eskiye al.
  UPDATE public.world_media SET created_at = '2000-01-01'
   WHERE world_id = 'w129b' AND sha256 IN (v_sha1, v_sha2);
  PERFORM set_config('role', 'service_role', true);
  ASSERT (SELECT count(*) FROM public.media_verify_batch(500) b
           WHERE b.r2_key IN (v_k1, v_k2) AND NOT b.canary) = 2,
    '4.2 doğrulanacak satırlar listelenmedi';
  -- k1 R2'de var, k2 yok (sahte onay).
  v_res := public.media_verify_apply(ARRAY[v_k1], ARRAY[v_k2]);
  ASSERT (v_res->>'verified')::int = 1 AND (v_res->>'removed')::int = 1,
    format('4.3 media_verify_apply: %s', v_res);
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT verified_at IS NOT NULL FROM public.world_media
           WHERE world_id = 'w129b' AND sha256 = v_sha1),
    '4.4 doğrulanan satır işaretlenmedi';
  ASSERT NOT EXISTS (SELECT 1 FROM public.world_media
                      WHERE world_id = 'w129b' AND sha256 = v_sha2),
    '4.5 sahte onay silinmedi';
  -- Doğrulanmış satır yanlışlıkla _bad'e girse de silinmez.
  PERFORM set_config('role', 'service_role', true);
  v_res := public.media_verify_apply(NULL, ARRAY[v_k1]);
  PERFORM set_config('role', 'postgres', true);
  ASSERT EXISTS (SELECT 1 FROM public.world_media
                  WHERE world_id = 'w129b' AND sha256 = v_sha1),
    '4.6 doğrulanmış satır silindi';
  -- Doğrulanan satır artık kanarya olarak döner, doğrulanacaklar arasında değil.
  -- Kanarya en son doğrulanan 3 satır; canlı cron bu arada başka satır
  -- doğrularsa test satırı dışarıda kalmasın diye en yeniye al.
  UPDATE public.world_media SET verified_at = now() + interval '1 day'
   WHERE world_id = 'w129b' AND sha256 = v_sha1;
  PERFORM set_config('role', 'service_role', true);
  ASSERT EXISTS (SELECT 1 FROM public.media_verify_batch(500) b
                  WHERE b.r2_key = v_k1 AND b.canary),
    '4.6b doğrulanmış satır kanarya olarak dönmedi';
  ASSERT NOT EXISTS (SELECT 1 FROM public.media_verify_batch(500) b
                      WHERE b.r2_key = v_k1 AND NOT b.canary),
    '4.6c doğrulanmış satır yeniden doğrulanacaklar arasında';
  PERFORM set_config('role', 'postgres', true);

  -- İmza: aynı sha'da karakter kapsamı doğrulanmış olsa da dünya önce gelir;
  -- iki karakter kapsamından doğrulanmış olan seçilir.
  INSERT INTO public.world_members (world_id, user_id, role)
    VALUES ('w129b', v_pl, 'player') ON CONFLICT DO NOTHING;
  INSERT INTO public.world_characters (id, world_id, owner_id, template_id, template_name)
    VALUES ('c129x', 'w129b', v_pl, 't', 'T'), ('c129y', 'w129b', v_pl, 't', 'T');
  INSERT INTO public.world_media
    (character_id, sha256, ext, bytes, kind, mime, uploaded, created_at, verified_at, reserved_by)
  VALUES
    ('c129x', v_sha1, '.png', 1000, 'world_entity_image', 'image/png', true,
     now() - interval '1 day', now(), v_pl),
    ('c129x', v_sha3, '.png', 1000, 'world_entity_image', 'image/png', true,
     now() - interval '1 day', NULL, v_pl),
    ('c129y', v_sha3, '.png', 1000, 'world_entity_image', 'image/png', true,
     now(), now(), v_pl);
  ASSERT (SELECT s.r2_key FROM public.media_sign_get(v_pl, ARRAY[v_sha1]) s)
         = v_k1, '4.7 imza dünya kapsamını seçmedi';
  ASSERT (SELECT s.r2_key FROM public.media_sign_get(v_pl, ARRAY[v_sha3]) s)
         = public.media_r2_key(NULL, NULL, 'c129y', v_sha3, '.png'),
    '4.8 imza doğrulanmamış satırı seçti';

  -- ══ 5 — Patreon ═════════════════════════════════════════════════════════
  -- Destekçinin kendi Patreon hesabı (pa) rozet verir.
  PERFORM public.patreon_sync_member('pa129', 'member', 'vic129@test.local');
  ASSERT (SELECT source_ref FROM public.supporter_badges
           WHERE user_id = v_vic AND source = 'patreon') = 'pa129',
    '5.1 rozet veren hesabı kaydetmedi';
  -- Aynı e-postayla açılan başka bir hesap (pb) destek olup iptal eder.
  PERFORM public.patreon_sync_member('pb129', 'member', 'vic129@test.local');
  PERFORM public.patreon_sync_member('pb129', NULL, 'vic129@test.local');
  ASSERT EXISTS (SELECT 1 FROM public.supporter_badges
                  WHERE user_id = v_vic AND source = 'patreon'),
    '5.2 başka bir Patreon hesabı destekçinin rozetini sildi';
  -- Veren hesap iptal edince rozet gider.
  PERFORM public.patreon_sync_member('pa129', NULL, 'vic129@test.local');
  ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges
                      WHERE user_id = v_vic AND source = 'patreon'),
    '5.3 veren hesap iptal edince rozet kalmadı olmalıydı';

  -- source_ref'siz eski rozet: e-postayla eşlenen geri alamaz, bağlı alır.
  INSERT INTO public.supporter_badges (user_id, tier, source)
    VALUES (v_vic, 'member', 'patreon');
  PERFORM public.patreon_sync_member('pd129', NULL, 'vic129@test.local');
  ASSERT EXISTS (SELECT 1 FROM public.supporter_badges
                  WHERE user_id = v_vic AND source = 'patreon'),
    '5.4 e-postayla eşlenen hesap eski rozeti sildi';
  INSERT INTO auth.identities (provider_id, user_id, provider, identity_data)
    VALUES ('pc129', v_lnk, 'custom:patreon', '{}'::jsonb);
  INSERT INTO public.supporter_badges (user_id, tier, source)
    VALUES (v_lnk, 'member', 'patreon');
  PERFORM public.patreon_sync_member('pc129', NULL, NULL);
  ASSERT NOT EXISTS (SELECT 1 FROM public.supporter_badges
                      WHERE user_id = v_lnk AND source = 'patreon'),
    '5.5 kimliği bağlı hesap eski rozetini geri alamadı';

  -- ══ 5b — character_revisions vekil anahtar ═════════════════════════════
  ASSERT (SELECT pg_get_constraintdef(oid) FROM pg_constraint
           WHERE conrelid = 'public.character_revisions'::regclass
             AND contype = 'p') = 'PRIMARY KEY (id)',
    '5b.1 character_revisions anahtarı hâlâ owner_id';
  v_n := public.next_character_revision(v_pk);
  ASSERT public.next_character_revision(v_pk) = v_n + 1,
    '5b.2 karakter revision sayacı (ON CONFLICT owner_id) bozuldu';
  ASSERT (SELECT count(*) FROM public.character_revisions WHERE owner_id = v_pk) = 1,
    '5b.3 kullanıcı başına tek satır kalmadı';

  -- ══ 6 — Yetkiler ════════════════════════════════════════════════════════
  PERFORM set_config('role', 'authenticated', true);
  v_ok := false;
  BEGIN
    PERFORM 1 FROM public.cloud_usage LIMIT 1;
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '6.1 istemci sayacı okuyabildi';
  v_ok := false;
  BEGIN
    PERFORM public._cloud_usage_add(v_dm, 'w129b', NULL, NULL, -999999, false);
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '6.2 istemci sayacı düşürebildi';
  v_ok := false;
  BEGIN
    PERFORM public.media_verify_apply(ARRAY[v_k1], NULL);
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '6.3 istemci medyayı doğrulanmış işaretleyebildi';
  v_ok := false;
  BEGIN
    PERFORM public.cloud_usage_rebuild();
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '6.4 istemci sayacı baştan kurabildi';
  PERFORM set_config('role', 'postgres', true);

  SELECT string_agg(p.proname, ', ') INTO v_txt
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname IN ('_cloud_usage_add', '_cloud_usage_move',
                       '_cloud_usage_world_tables', '_cloud_usage_package_tables',
                       'tg_cloud_usage_world', 'tg_cloud_usage_package',
                       'tg_cloud_usage_worlds', 'tg_cloud_usage_user_packages',
                       'tg_cloud_usage_character', 'cloud_usage_rebuild',
                       'media_verify_batch', 'media_verify_apply')
     AND (has_function_privilege('anon', p.oid, 'EXECUTE')
          OR has_function_privilege('authenticated', p.oid, 'EXECUTE'));
  ASSERT v_txt IS NULL, format('6.5 istemciye açık iç fonksiyon: %s', v_txt);

  RAISE NOTICE '129 OK';
END $$;

ROLLBACK;
