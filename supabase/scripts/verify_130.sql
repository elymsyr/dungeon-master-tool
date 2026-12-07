-- ============================================================================
-- verify_130.sql — güvenlik sertleştirmesi 5 (130) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run (ya da psql).
-- Sonunda ROLLBACK var; başarılıysa "130 OK" notice'i döner, aksi halde ilk
-- başarısız assertion exception olarak patlar.
--
-- Kapsam:
--   1. Var olan her dünyanın id'si sahibine kayıtlı.
--   2. Offline'a alınan dünyanın id'sini başka hesap ne publish_world ne de
--      doğrudan INSERT ile açabilir; sahibi yeniden açabilir.
--   3. Kayıt tablosu ve trigger fonksiyonu istemciye kapalı.
--   4. Sahip hesabını silince id serbest kalır.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_a   UUID := gen_random_uuid();   -- dünyanın sahibi
  v_b   UUID := gen_random_uuid();   -- id'yi almak isteyen
  v_ok  BOOLEAN;
  v_n   BIGINT;
BEGIN
  -- ══ 1 — Var olan dünyalar kayıtlı ═══════════════════════════════════════
  SELECT count(*) INTO v_n
    FROM public.worlds w
    LEFT JOIN public.world_id_claims c
      ON c.world_id = w.id AND c.owner_id = w.owner_id
   WHERE c.world_id IS NULL;
  ASSERT v_n = 0, format('1.1 kaydı olmayan dünya: %s', v_n);

  INSERT INTO auth.users (id, aud, role, email, email_confirmed_at) VALUES
    (v_a, 'authenticated', 'authenticated', 'a130@test.local', now()),
    (v_b, 'authenticated', 'authenticated', 'b130@test.local', now());
  INSERT INTO public.profiles (user_id, username) VALUES
    (v_a, 'v130a'), (v_b, 'v130b')
  ON CONFLICT (user_id) DO NOTHING;

  -- ══ 2 — Offline'a alınan id ═════════════════════════════════════════════
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.publish_world('w130', 'W130', 'tpl', 'h');
  DELETE FROM public.worlds WHERE id = 'w130';
  PERFORM set_config('role', 'postgres', true);
  ASSERT NOT EXISTS (SELECT 1 FROM public.worlds WHERE id = 'w130'),
    '2.0 dünya silinemedi';
  ASSERT EXISTS (SELECT 1 FROM public.world_id_claims
                  WHERE world_id = 'w130' AND owner_id = v_a),
    '2.1 silinen dünyanın kaydı düştü';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  v_ok := false;
  BEGIN
    PERFORM public.publish_world('w130', 'Başkası', 'tpl', 'h');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '2.2 başka hesap publish_world ile id''yi aldı';

  v_ok := false;
  BEGIN
    INSERT INTO public.worlds (id, owner_id, world_name)
      VALUES ('w130', v_b, 'Başkası');
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  ASSERT v_ok, '2.3 başka hesap doğrudan INSERT ile id''yi aldı';

  -- Yeni bir id'yi B serbestçe açar (kayıt B'nin olur).
  PERFORM public.publish_world('w130b', 'B130', 'tpl', 'h');
  PERFORM set_config('role', 'postgres', true);
  ASSERT EXISTS (SELECT 1 FROM public.world_id_claims
                  WHERE world_id = 'w130b' AND owner_id = v_b),
    '2.4 yeni dünyanın kaydı yazılmadı';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.publish_world('w130', 'W130 tekrar', 'tpl', 'h');
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT owner_id FROM public.worlds WHERE id = 'w130') = v_a,
    '2.5 sahibi dünyasını yeniden online''a alamadı';
  ASSERT (SELECT role FROM public.world_members
           WHERE world_id = 'w130' AND user_id = v_a) = 'dm',
    '2.6 yeniden açılan dünyada DM satırı yok';

  -- ══ 3 — İstemciye kapalı ════════════════════════════════════════════════
  PERFORM set_config('role', 'authenticated', true);
  v_ok := false;
  BEGIN
    PERFORM 1 FROM public.world_id_claims LIMIT 1;
  EXCEPTION WHEN insufficient_privilege THEN v_ok := true;
  END;
  PERFORM set_config('role', 'postgres', true);
  ASSERT v_ok, '3.1 authenticated kayıt tablosunu okuyabildi';
  ASSERT NOT has_table_privilege('anon', 'public.world_id_claims', 'SELECT'),
    '3.2 anon kayıt tablosunu okuyabiliyor';
  ASSERT NOT has_function_privilege('authenticated',
           'public.tg_world_id_claim()', 'EXECUTE')
     AND NOT has_function_privilege('anon',
           'public.tg_world_id_claim()', 'EXECUTE'),
    '3.3 trigger fonksiyonu istemciye açık';

  -- ══ 4 — Hesap silinince id serbest ══════════════════════════════════════
  DELETE FROM public.worlds WHERE id = 'w130';
  DELETE FROM auth.users WHERE id = v_a;
  ASSERT NOT EXISTS (SELECT 1 FROM public.world_id_claims
                      WHERE world_id = 'w130'),
    '4.1 silinen hesabın kaydı kaldı';
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  PERFORM set_config('role', 'authenticated', true);
  PERFORM public.publish_world('w130', 'Artık B', 'tpl', 'h');
  PERFORM set_config('role', 'postgres', true);
  ASSERT (SELECT owner_id FROM public.worlds WHERE id = 'w130') = v_b,
    '4.2 serbest kalan id açılamadı';

  RAISE NOTICE '130 OK';
END $$;

ROLLBACK;
