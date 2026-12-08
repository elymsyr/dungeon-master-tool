-- ============================================================================
-- 129_security_hardening_4.sql
--   Güvenlik denetimi 2026-12, 128'de bilerek bırakılanların kapanışı.
--   1. Bulut aynasına kullanıcı başı bayt tavanı (RAPOR-4 #3): ayna
--      tablolarının her yazımı `cloud_usage` sayacına işlenir, toplam
--      max_cloud_bytes_per_user()'ı (500 MB) geçen yazım reddedilir.
--      Tek satırlık canlı tablolar (world_projection, world_turn_control)
--      sayaca girmez, satır boyutu tavanı alır.
--   2. Medya onayı R2'de doğrulanır (RAPOR-4 #2, #8): `media_confirm`
--      dosyaya bakmadan uploaded = true diyordu. Worker cron'u onaylanan
--      satırı HEAD ile kontrol eder (media_verify_batch / media_verify_apply);
--      nesnesi olmayan ya da boyutu tutmayan satır silinir. Havuz tavanı
--      yalnız doğrulanmış baytı sayar, sahte onay havuzu dolduramaz.
--   3. Patreon rozeti yalnız onu veren Patreon hesabınca geri alınır
--      (RAPOR-4 #10): supporter_badges.source_ref.
--   4. character_revisions vekil anahtar alır: Realtime DELETE olayı hesabını
--      silenin id'sini yaymaz (RAPOR-4 #7'nin istemci gerektirmeyen yarısı).
--   İstemci değişikliği gerekmez; eski istemciler aynen çalışır.
--   RAPOR-4 #7'nin sunucu yarısı istemci yayılınca:
--   docs/audit-2026-12/bekleyen/world_members_surrogate_key.sql.
-- ============================================================================

-- ── 1. Bulut baytı ─────────────────────────────────────────────────────────
-- max_cloud_bytes_per_user() 094'ten beri tanımlı ama hiçbir yerde
-- çağrılmıyordu: tek hesap kendi dünyasına 256 KB'lık kartlarla birkaç yüz
-- istekte 500 MB yazıp Free planı salt okunur moda düşürebiliyordu.
--
-- Sayaç kapsam başına bir satır: (kullanıcı, dünya | paket | karakter).
-- Kapsam kolonları CASCADE'li FK: dünya / paket / karakter silinince sayacı
-- da düşer, sahibi ebeveyn üzerinden aramak gerekmez (128'deki engel buydu).
--   * Dünya tabloları dünyanın sahibine yazılır (owner_id 128'den beri
--     değişmez). Oyuncunun o dünyadaki satırları da DM'e yazılır: bayt
--     sahibini satırın owner_id'sinden okusaydık DM başka birine yazdırabilirdi.
--   * Paket tabloları paketin sahibine.
--   * Karakter dünyadaysa dünyanın sahibine (o dünyanın kapsamıyla, dünya
--     silinince düşsün), dünyasızsa kendi sahibine.
-- Ölçü satırın metin hâli (`row::text`); ekleme ve silme aynı ayarlarla
-- ölçülsün diye fonksiyonlar timezone / datestyle / extra_float_digits sabitler.
-- Tavan yalnız pg_trigger_depth() = 1'de, yani doğrudan yazımda uygulanır:
-- CASCADE, tombstone ve revision trigger'ları sayılır ama hiç reddedilmez
-- (silme ve dünya kapatma tavana takılmasın).
CREATE TABLE IF NOT EXISTS public.cloud_usage (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id      uuid   NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  world_id     text   REFERENCES public.worlds(id) ON DELETE CASCADE,
  package_id   text   REFERENCES public.user_packages(id) ON DELETE CASCADE,
  character_id text   REFERENCES public.world_characters(id) ON DELETE CASCADE,
  bytes        bigint NOT NULL DEFAULT 0,
  CONSTRAINT cloud_usage_key UNIQUE NULLS NOT DISTINCT
    (user_id, world_id, package_id, character_id)
);
CREATE INDEX IF NOT EXISTS idx_cloud_usage_world     ON public.cloud_usage (world_id);
CREATE INDEX IF NOT EXISTS idx_cloud_usage_package   ON public.cloud_usage (package_id);
CREATE INDEX IF NOT EXISTS idx_cloud_usage_character ON public.cloud_usage (character_id);

-- İstemci sayaca hiç dokunmaz: RLS açık, politika yok, yetki yok.
ALTER TABLE public.cloud_usage ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cloud_usage FROM PUBLIC, anon, authenticated;

-- Dünya kapsamlı, istemcinin yazabildiği tablolar (hepsinde world_id var).
CREATE OR REPLACE FUNCTION public._cloud_usage_world_tables()
RETURNS text[] LANGUAGE sql IMMUTABLE
SET search_path = public, pg_temp AS $$
  SELECT ARRAY[
    'world_entities', 'world_settings', 'world_map_data', 'world_sessions',
    'world_mind_map_nodes', 'world_mind_map_edges', 'world_encounters',
    'world_combatants', 'world_map_pins', 'world_timeline_pins',
    'world_installed_packages', 'world_member_state', 'world_packages',
    'world_invites', 'world_tombstones']
$$;

CREATE OR REPLACE FUNCTION public._cloud_usage_package_tables()
RETURNS text[] LANGUAGE sql IMMUTABLE
SET search_path = public, pg_temp AS $$
  SELECT ARRAY['user_package_entities', 'user_package_schemas',
               'user_package_tombstones']
$$;

-- Bir kapsamın sayacına delta ekler; artışta ve p_enforce'ta tavanı uygular.
CREATE OR REPLACE FUNCTION public._cloud_usage_add(
  p_user uuid, p_world text, p_package text, p_char text,
  p_delta bigint, p_enforce boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off AS $$
DECLARE
  v_total bigint;
BEGIN
  IF p_user IS NULL OR p_delta IS NULL OR p_delta = 0 THEN
    RETURN;
  END IF;
  IF p_delta < 0 THEN
    UPDATE public.cloud_usage
       SET bytes = greatest(bytes + p_delta, 0)
     WHERE user_id = p_user
       AND world_id     IS NOT DISTINCT FROM p_world
       AND package_id   IS NOT DISTINCT FROM p_package
       AND character_id IS NOT DISTINCT FROM p_char;
    RETURN;
  END IF;

  INSERT INTO public.cloud_usage AS u
    (user_id, world_id, package_id, character_id, bytes)
  VALUES (p_user, p_world, p_package, p_char, p_delta)
  ON CONFLICT (user_id, world_id, package_id, character_id)
  DO UPDATE SET bytes = u.bytes + EXCLUDED.bytes;

  IF p_enforce THEN
    SELECT sum(bytes) INTO v_total
      FROM public.cloud_usage WHERE user_id = p_user;
    IF v_total > public.max_cloud_bytes_per_user() THEN
      RAISE EXCEPTION 'cloud_quota_exceeded' USING ERRCODE = 'P0001',
        HINT = format('used=%s cap=%s', v_total,
                      public.max_cloud_bytes_per_user());
    END IF;
  END IF;
END $$;

-- Eski ve yeni anahtar aynıysa net fark tek kalemde (aynı boyutta bir
-- güncelleme, tavanı zaten aşmış kullanıcıyı da reddetmesin); değilse
-- eskiden düş, yeniye ekle.
CREATE OR REPLACE FUNCTION public._cloud_usage_move(
  o_user uuid, o_world text, o_package text, o_char text, o_bytes bigint,
  n_user uuid, n_world text, n_package text, n_char text, n_bytes bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off AS $$
DECLARE
  v_enforce boolean := pg_trigger_depth() <= 1;
BEGIN
  IF o_user IS NOT DISTINCT FROM n_user
     AND o_world   IS NOT DISTINCT FROM n_world
     AND o_package IS NOT DISTINCT FROM n_package
     AND o_char    IS NOT DISTINCT FROM n_char THEN
    PERFORM public._cloud_usage_add(n_user, n_world, n_package, n_char,
      coalesce(n_bytes, 0) - coalesce(o_bytes, 0), v_enforce);
  ELSE
    PERFORM public._cloud_usage_add(o_user, o_world, o_package, o_char,
      -coalesce(o_bytes, 0), false);
    PERFORM public._cloud_usage_add(n_user, n_world, n_package, n_char,
      coalesce(n_bytes, 0), v_enforce);
  END IF;
END $$;

-- pg_trigger_depth() trigger'ın içinden okunur: doğrudan yazımda 1.
-- _cloud_usage_move ayrı fonksiyon olduğu için derinliği aynı görür.
CREATE OR REPLACE FUNCTION public.tg_cloud_usage_world()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off
SET timezone = 'UTC' SET datestyle = 'ISO, YMD' SET extra_float_digits = 1 AS $$
DECLARE
  o_w text; o_u uuid; o_b bigint;
  n_w text; n_u uuid; n_b bigint;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    o_w := OLD.world_id;
    SELECT owner_id INTO o_u FROM public.worlds WHERE id = o_w;
    o_b := octet_length(OLD::text);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    n_w := NEW.world_id;
    IF TG_OP = 'UPDATE' AND n_w IS NOT DISTINCT FROM o_w THEN
      n_u := o_u;
    ELSE
      SELECT owner_id INTO n_u FROM public.worlds WHERE id = n_w;
    END IF;
    n_b := octet_length(NEW::text);
  END IF;
  PERFORM public._cloud_usage_move(o_u, o_w, NULL, NULL, o_b,
                                   n_u, n_w, NULL, NULL, n_b);
  RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION public.tg_cloud_usage_package()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off
SET timezone = 'UTC' SET datestyle = 'ISO, YMD' SET extra_float_digits = 1 AS $$
DECLARE
  o_p text; o_u uuid; o_b bigint;
  n_p text; n_u uuid; n_b bigint;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    o_p := OLD.package_id;
    SELECT owner_id INTO o_u FROM public.user_packages WHERE id = o_p;
    o_b := octet_length(OLD::text);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    n_p := NEW.package_id;
    IF TG_OP = 'UPDATE' AND n_p IS NOT DISTINCT FROM o_p THEN
      n_u := o_u;
    ELSE
      SELECT owner_id INTO n_u FROM public.user_packages WHERE id = n_p;
    END IF;
    n_b := octet_length(NEW::text);
  END IF;
  PERFORM public._cloud_usage_move(o_u, NULL, o_p, NULL, o_b,
                                   n_u, NULL, n_p, NULL, n_b);
  RETURN NULL;
END $$;

-- worlds ve user_packages: kapsamın kendisi, sahibi satırda.
CREATE OR REPLACE FUNCTION public.tg_cloud_usage_worlds()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off
SET timezone = 'UTC' SET datestyle = 'ISO, YMD' SET extra_float_digits = 1 AS $$
DECLARE
  o_w text; o_u uuid; o_b bigint;
  n_w text; n_u uuid; n_b bigint;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    o_w := OLD.id; o_u := OLD.owner_id; o_b := octet_length(OLD::text);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    n_w := NEW.id; n_u := NEW.owner_id; n_b := octet_length(NEW::text);
  END IF;
  PERFORM public._cloud_usage_move(o_u, o_w, NULL, NULL, o_b,
                                   n_u, n_w, NULL, NULL, n_b);
  RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION public.tg_cloud_usage_user_packages()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off
SET timezone = 'UTC' SET datestyle = 'ISO, YMD' SET extra_float_digits = 1 AS $$
DECLARE
  o_p text; o_u uuid; o_b bigint;
  n_p text; n_u uuid; n_b bigint;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    o_p := OLD.id; o_u := OLD.owner_id; o_b := octet_length(OLD::text);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    n_p := NEW.id; n_u := NEW.owner_id; n_b := octet_length(NEW::text);
  END IF;
  PERFORM public._cloud_usage_move(o_u, NULL, o_p, NULL, o_b,
                                   n_u, NULL, n_p, NULL, n_b);
  RETURN NULL;
END $$;

-- Karakter: dünyadaysa (DM, dünya, karakter), dünyasızsa (sahip, -, karakter).
-- Dünya silinince world_id SET NULL olur; eski satırın dünyası artık yok,
-- o kalem dünyanın CASCADE'iyle zaten düştü.
CREATE OR REPLACE FUNCTION public.tg_cloud_usage_character()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off
SET timezone = 'UTC' SET datestyle = 'ISO, YMD' SET extra_float_digits = 1 AS $$
DECLARE
  o_w text; o_c text; o_u uuid; o_b bigint;
  n_w text; n_c text; n_u uuid; n_b bigint;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    o_w := OLD.world_id; o_c := OLD.id; o_b := octet_length(OLD::text);
    IF o_w IS NULL THEN
      o_u := OLD.owner_id;
    ELSE
      SELECT owner_id INTO o_u FROM public.worlds WHERE id = o_w;
    END IF;
  END IF;
  IF TG_OP <> 'DELETE' THEN
    n_w := NEW.world_id; n_c := NEW.id; n_b := octet_length(NEW::text);
    IF n_w IS NULL THEN
      n_u := NEW.owner_id;
    ELSIF TG_OP = 'UPDATE' AND n_w IS NOT DISTINCT FROM o_w THEN
      n_u := o_u;
    ELSE
      SELECT owner_id INTO n_u FROM public.worlds WHERE id = n_w;
    END IF;
  END IF;
  PERFORM public._cloud_usage_move(o_u, o_w, NULL, o_c, o_b,
                                   n_u, n_w, NULL, n_c, n_b);
  RETURN NULL;
END $$;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY public._cloud_usage_world_tables() LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%s_cloud_usage ON public.%I', t, t);
    EXECUTE format('CREATE TRIGGER trg_%s_cloud_usage '
      'AFTER INSERT OR UPDATE OR DELETE ON public.%I '
      'FOR EACH ROW EXECUTE FUNCTION public.tg_cloud_usage_world()', t, t);
  END LOOP;
  FOREACH t IN ARRAY public._cloud_usage_package_tables() LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%s_cloud_usage ON public.%I', t, t);
    EXECUTE format('CREATE TRIGGER trg_%s_cloud_usage '
      'AFTER INSERT OR UPDATE OR DELETE ON public.%I '
      'FOR EACH ROW EXECUTE FUNCTION public.tg_cloud_usage_package()', t, t);
  END LOOP;
END $$;

DROP TRIGGER IF EXISTS trg_worlds_cloud_usage ON public.worlds;
CREATE TRIGGER trg_worlds_cloud_usage
  AFTER INSERT OR UPDATE OR DELETE ON public.worlds
  FOR EACH ROW EXECUTE FUNCTION public.tg_cloud_usage_worlds();

DROP TRIGGER IF EXISTS trg_user_packages_cloud_usage ON public.user_packages;
CREATE TRIGGER trg_user_packages_cloud_usage
  AFTER INSERT OR UPDATE OR DELETE ON public.user_packages
  FOR EACH ROW EXECUTE FUNCTION public.tg_cloud_usage_user_packages();

DROP TRIGGER IF EXISTS trg_world_characters_cloud_usage ON public.world_characters;
CREATE TRIGGER trg_world_characters_cloud_usage
  AFTER INSERT OR UPDATE OR DELETE ON public.world_characters
  FOR EACH ROW EXECUTE FUNCTION public.tg_cloud_usage_character();

-- Sayacı baştan kurar (bu migration ve elle onarım için, yalnız service_role).
-- Trigger'larla aynı ölçü ve aynı anahtar kuralı. Takma ad `t_row`: tek harfli
-- ad (`x`) world_mind_map_nodes.x gibi bir kolonla çakışıp satırı değil kolonu ölçer.
CREATE OR REPLACE FUNCTION public.cloud_usage_rebuild()
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp SET row_security = off
SET timezone = 'UTC' SET datestyle = 'ISO, YMD' SET extra_float_digits = 1 AS $$
DECLARE
  t text;
  v_sum bigint;
BEGIN
  DELETE FROM public.cloud_usage;

  FOREACH t IN ARRAY public._cloud_usage_world_tables() LOOP
    EXECUTE format(
      'INSERT INTO public.cloud_usage AS u (user_id, world_id, bytes) '
      'SELECT w.owner_id, t_row.world_id, sum(octet_length(t_row::text)) '
      '  FROM public.%I t_row JOIN public.worlds w ON w.id = t_row.world_id '
      ' GROUP BY 1, 2 '
      'ON CONFLICT (user_id, world_id, package_id, character_id) '
      'DO UPDATE SET bytes = u.bytes + EXCLUDED.bytes', t);
  END LOOP;
  FOREACH t IN ARRAY public._cloud_usage_package_tables() LOOP
    EXECUTE format(
      'INSERT INTO public.cloud_usage AS u (user_id, package_id, bytes) '
      'SELECT p.owner_id, t_row.package_id, sum(octet_length(t_row::text)) '
      '  FROM public.%I t_row JOIN public.user_packages p ON p.id = t_row.package_id '
      ' GROUP BY 1, 2 '
      'ON CONFLICT (user_id, world_id, package_id, character_id) '
      'DO UPDATE SET bytes = u.bytes + EXCLUDED.bytes', t);
  END LOOP;

  INSERT INTO public.cloud_usage AS u (user_id, world_id, bytes)
  SELECT t_row.owner_id, t_row.id, octet_length(t_row::text) FROM public.worlds t_row
  ON CONFLICT (user_id, world_id, package_id, character_id)
  DO UPDATE SET bytes = u.bytes + EXCLUDED.bytes;

  INSERT INTO public.cloud_usage AS u (user_id, package_id, bytes)
  SELECT t_row.owner_id, t_row.id, octet_length(t_row::text)
    FROM public.user_packages t_row
  ON CONFLICT (user_id, world_id, package_id, character_id)
  DO UPDATE SET bytes = u.bytes + EXCLUDED.bytes;

  INSERT INTO public.cloud_usage AS u (user_id, world_id, character_id, bytes)
  SELECT CASE WHEN t_row.world_id IS NULL THEN t_row.owner_id ELSE w.owner_id END,
         t_row.world_id, t_row.id, octet_length(t_row::text)
    FROM public.world_characters t_row
    LEFT JOIN public.worlds w ON w.id = t_row.world_id
   WHERE CASE WHEN t_row.world_id IS NULL THEN t_row.owner_id ELSE w.owner_id END
         IS NOT NULL
  ON CONFLICT (user_id, world_id, package_id, character_id)
  DO UPDATE SET bytes = u.bytes + EXCLUDED.bytes;

  SELECT coalesce(sum(bytes), 0) INTO v_sum FROM public.cloud_usage;
  RETURN v_sum;
END $$;

SELECT public.cloud_usage_rebuild();

-- Tek satırlık canlı tablolar sayaca girmez (sürükleme sırasında saniyede
-- birkaç yazım, sayacın satırında push'la sıraya girerdi); satır tavanı alır.
-- Realtime 1 MB'ı geçen projeksiyonu zaten oyuncuya iletmiyor; canlıdaki en
-- büyük satır 43 KB. move_turn_token yolu en çok 800 sayı yazıyor.
ALTER TABLE public.world_projection
  DROP CONSTRAINT IF EXISTS chk_world_projection_size;
ALTER TABLE public.world_projection
  ADD CONSTRAINT chk_world_projection_size
  CHECK (octet_length(state_json) <= 4194304) NOT VALID;

ALTER TABLE public.world_turn_control
  DROP CONSTRAINT IF EXISTS chk_world_turn_control_path_size;
ALTER TABLE public.world_turn_control
  ADD CONSTRAINT chk_world_turn_control_path_size
  CHECK (pg_column_size(path) <= 65536) NOT VALID;

-- ── 2. Medya onayı R2'de doğrulanır ────────────────────────────────────────
-- Presign `content-length`'i imzalıyor: R2'de nesne varsa boyutu rezervasyonla
-- aynıdır. Worker cron'u (5 dk) doğrulanmamış onaylı satırları HEAD'ler:
-- tutan satır verified_at alır, nesnesi olmayan silinir (tahliye kuyruğu
-- trigger'la beslenir; dürüst istemci bir sonraki rezervasyonda yeniden
-- yükler). Mevcut satırlar da doğrulanmamış başlar; cron onları da geçer.
ALTER TABLE public.world_media
  ADD COLUMN IF NOT EXISTS verified_at timestamptz;

CREATE INDEX IF NOT EXISTS idx_world_media_unverified
  ON public.world_media (created_at)
  WHERE uploaded AND verified_at IS NULL;

-- Havuz (9 GiB, herkes için) yalnız doğrulanmış baytı sayar: sahte onay ya
-- da yüklenmeyen rezervasyon havuzu dolduramaz. Kullanıcının kendi kotası
-- rezervasyon dahil her satırı saymaya devam eder.
CREATE OR REPLACE FUNCTION public._media_usage(_uid uuid)
RETURNS TABLE(user_used bigint, total_used bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp' AS $$
  SELECT
    (SELECT COALESCE(SUM(m.bytes), 0)::bigint
       FROM public.world_media m
       LEFT JOIN public.worlds w           ON w.id  = m.world_id
       LEFT JOIN public.user_packages p    ON p.id  = m.package_id
       LEFT JOIN public.world_characters c ON c.id  = m.character_id
       LEFT JOIN public.worlds cw          ON cw.id = c.world_id
      WHERE COALESCE(m.reserved_by, w.owner_id, p.owner_id,
                     c.owner_id, cw.owner_id) = _uid),
    ((SELECT COALESCE(SUM(bytes), 0) FROM public.world_media
       WHERE verified_at IS NOT NULL)
     + (SELECT COALESCE(SUM(bytes), 0) FROM public.pub_assets))::bigint
$$;

-- Aynı sha'da önce dünya kapsamı (yalnız DM yazar), sonra doğrulanmış satır.
CREATE OR REPLACE FUNCTION public.media_sign_get(p_user uuid, p_shas text[])
RETURNS TABLE(sha256 text, r2_key text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp' AS $$
  SELECT DISTINCT ON (m.sha256) m.sha256,
         public.media_r2_key(m.world_id, m.package_id, m.character_id,
                             m.sha256, m.ext)
    FROM public.world_media m
   WHERE m.sha256 = ANY(p_shas)
     AND m.uploaded
     AND (EXISTS (SELECT 1 FROM public.world_members wm
                   WHERE wm.world_id = m.world_id AND wm.user_id = p_user)
          OR EXISTS (SELECT 1 FROM public.user_packages up
                      WHERE up.id = m.package_id AND up.owner_id = p_user)
          OR EXISTS (SELECT 1 FROM public.world_characters c
                      WHERE c.id = m.character_id
                        AND (c.owner_id = p_user
                             OR EXISTS (SELECT 1 FROM public.world_members wm
                                         WHERE wm.world_id = c.world_id
                                           AND wm.user_id = p_user))))
   ORDER BY m.sha256, (m.world_id IS NULL), (m.verified_at IS NULL),
            m.created_at
$$;

-- Worker: doğrulanacak satırlar (eskiden yeniye) + en fazla 3 kanarya
-- (canary = true): en son doğrulanmış satırlar. Worker önce kanaryaları
-- HEAD'ler; biri yoksa R2 bağlaması yanlış bucket'ı gösteriyor demektir ve tur
-- hiçbir şey silmeden durur — yoksa her satır "yok" görünür, hepsi silinir ve
-- tahliye kuyruğu gerçek nesneleri de götürürdü.
DROP FUNCTION IF EXISTS public.media_verify_batch(int);
CREATE FUNCTION public.media_verify_batch(_limit int)
RETURNS TABLE(r2_key text, bytes bigint, canary boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp' AS $$
  (SELECT public.media_r2_key(m.world_id, m.package_id, m.character_id,
                              m.sha256, m.ext),
          m.bytes, false
     FROM public.world_media m
    WHERE m.uploaded AND m.verified_at IS NULL
    ORDER BY m.created_at
    LIMIT least(greatest(coalesce(_limit, 100), 1), 500))
  UNION ALL
  (SELECT public.media_r2_key(m.world_id, m.package_id, m.character_id,
                              m.sha256, m.ext),
          m.bytes, true
     FROM public.world_media m
    WHERE m.verified_at IS NOT NULL
    ORDER BY m.verified_at DESC
    LIMIT 3)
$$;

-- Worker: HEAD sonucu. Yalnız henüz doğrulanmamış onaylı satıra dokunur;
-- doğrulanmış bir satır yanlışlıkla `_bad`'e girse de silinmez.
CREATE OR REPLACE FUNCTION public.media_verify_apply(_ok text[], _bad text[])
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'pg_temp' AS $$
DECLARE
  v_ok  int := 0;
  v_bad int := 0;
BEGIN
  IF coalesce(cardinality(_ok), 0) > 0 THEN
    UPDATE public.world_media m
       SET verified_at = now()
     WHERE m.uploaded AND m.verified_at IS NULL
       AND m.sha256 = ANY(ARRAY(
             SELECT substring(k FROM '/([0-9a-f]{64})') FROM unnest(_ok) k))
       AND public.media_r2_key(m.world_id, m.package_id, m.character_id,
                               m.sha256, m.ext) = ANY(_ok);
    GET DIAGNOSTICS v_ok = ROW_COUNT;
  END IF;
  IF coalesce(cardinality(_bad), 0) > 0 THEN
    DELETE FROM public.world_media m
     WHERE m.uploaded AND m.verified_at IS NULL
       AND m.sha256 = ANY(ARRAY(
             SELECT substring(k FROM '/([0-9a-f]{64})') FROM unnest(_bad) k))
       AND public.media_r2_key(m.world_id, m.package_id, m.character_id,
                               m.sha256, m.ext) = ANY(_bad);
    GET DIAGNOSTICS v_bad = ROW_COUNT;
  END IF;
  RETURN jsonb_build_object('verified', v_ok, 'removed', v_bad);
END $$;

-- ── 3. Patreon rozeti: yalnız veren hesap geri alır ────────────────────────
-- Webhook yolu e-postanın doğrulanmış olup olmadığına bakmıyor; patreon_apply
-- eşlenen kullanıcının farklı kademedeki bütün Patreon rozetlerini siliyordu.
-- Gerçek bir destekçinin e-postasıyla açılan Patreon hesabı destek olup iptal
-- edince destekçinin rozeti gidiyordu. Artık rozet onu veren Patreon
-- hesabını (source_ref) taşır, DELETE yalnız o hesabın verdiğine dokunur.
-- source_ref'siz eski satırı yalnız kimliği bağlı (identity) hesap geri alır.
ALTER TABLE public.supporter_badges
  ADD COLUMN IF NOT EXISTS source_ref text;

-- Eski satırlar: o kademeyi taşıyan, kullanıcıya bağlı üyelik (önce identity).
UPDATE public.supporter_badges b
   SET source_ref = (
     SELECT pm.patreon_user_id
       FROM public.patreon_memberships pm
      WHERE pm.tier = b.tier
        AND (EXISTS (SELECT 1 FROM auth.identities i
                      WHERE i.provider = 'custom:patreon'
                        AND i.provider_id = pm.patreon_user_id
                        AND i.user_id = b.user_id)
             OR EXISTS (SELECT 1 FROM auth.users u
                         WHERE u.id = b.user_id
                           AND lower(u.email) = pm.email
                           AND u.email_confirmed_at IS NOT NULL))
      ORDER BY (EXISTS (SELECT 1 FROM auth.identities i
                         WHERE i.provider = 'custom:patreon'
                           AND i.provider_id = pm.patreon_user_id
                           AND i.user_id = b.user_id)) DESC,
               pm.patreon_user_id
      LIMIT 1)
 WHERE b.source = 'patreon' AND b.source_ref IS NULL;

CREATE OR REPLACE FUNCTION public.patreon_apply(p_patreon_user_id text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'pg_temp' AS $function$
DECLARE
  v_user        UUID;
  v_tier        TEXT;
  v_email       TEXT;
  v_by_identity BOOLEAN;
BEGIN
  SELECT tier, email INTO v_tier, v_email FROM patreon_memberships WHERE patreon_user_id = p_patreon_user_id;

  SELECT i.user_id INTO v_user
    FROM auth.identities i
   WHERE i.provider = 'custom:patreon' AND i.provider_id = p_patreon_user_id
   LIMIT 1;
  v_by_identity := v_user IS NOT NULL;
  IF v_user IS NULL AND v_email IS NOT NULL THEN
    SELECT u.id INTO v_user
      FROM auth.users u
     WHERE lower(u.email) = v_email AND u.email_confirmed_at IS NOT NULL AND u.deleted_at IS NULL
     LIMIT 1;
  END IF;
  -- shortcut: profili olmayan hesap (onboarding bitmemiş) atlanır; profil oluşunca
  -- trg_patreon_profile_created uygular.
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = v_user) THEN
    RETURN;
  END IF;

  DELETE FROM supporter_badges
   WHERE user_id = v_user AND source = 'patreon' AND tier IS DISTINCT FROM v_tier
     AND (source_ref = p_patreon_user_id
          OR (source_ref IS NULL AND v_by_identity));
  IF v_tier IS NOT NULL THEN
    INSERT INTO supporter_badges (user_id, tier, source, source_ref)
    VALUES (v_user, v_tier, 'patreon', p_patreon_user_id)
    ON CONFLICT (user_id, tier) DO UPDATE
      SET source_ref = EXCLUDED.source_ref
      WHERE supporter_badges.source = 'patreon'
        AND supporter_badges.source_ref IS NULL
        AND v_by_identity;
  END IF;
END $function$;

-- ── 4. character_revisions: DELETE olayı kimseyi söylemesin ───────────────
-- Realtime DELETE'te RLS uygulanmıyor, eski satırın birincil anahtarı her
-- aboneye gidiyor (RAPOR-4 #7). Anahtar owner_id olduğu için hesabını silen
-- herkesin id'si yayılıyordu. Vekil anahtar: DELETE yalnız rastgele `id`
-- taşır. İstemci bu tabloda yalnız newRecord['revision']'ı okuyor (DELETE'te
-- boş, yok sayılır); owner_id filtresi INSERT/UPDATE'in tam yeni satırında
-- çalışmaya devam eder. ON CONFLICT (owner_id) UNIQUE'e dayanır.
-- world_members'ın aynısı istemci yayılınca:
-- docs/audit-2026-12/bekleyen/world_members_surrogate_key.sql.
ALTER TABLE public.character_revisions
  ADD COLUMN IF NOT EXISTS id uuid NOT NULL DEFAULT gen_random_uuid();
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
                  WHERE conrelid = 'public.character_revisions'::regclass
                    AND conname = 'character_revisions_owner_key') THEN
    ALTER TABLE public.character_revisions
      ADD CONSTRAINT character_revisions_owner_key UNIQUE (owner_id);
  END IF;
  IF EXISTS (SELECT 1 FROM pg_constraint
              WHERE conrelid = 'public.character_revisions'::regclass
                AND contype = 'p'
                AND pg_get_constraintdef(oid) = 'PRIMARY KEY (owner_id)') THEN
    ALTER TABLE public.character_revisions
      DROP CONSTRAINT character_revisions_pkey;
    ALTER TABLE public.character_revisions
      ADD CONSTRAINT character_revisions_pkey PRIMARY KEY (id);
  END IF;
END $$;

-- ── 5. Yetkiler ────────────────────────────────────────────────────────────
-- Trigger ve iç fonksiyonlar istemciden çağrılamaz; Worker'ın iki RPC'si
-- yalnız service_role.
REVOKE ALL ON FUNCTION public._cloud_usage_world_tables()   FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._cloud_usage_package_tables() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._cloud_usage_add(uuid, text, text, text, bigint, boolean)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._cloud_usage_move(uuid, text, text, text, bigint,
                                                uuid, text, text, text, bigint)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tg_cloud_usage_world()         FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tg_cloud_usage_package()       FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tg_cloud_usage_worlds()        FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tg_cloud_usage_user_packages() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tg_cloud_usage_character()     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cloud_usage_rebuild()          FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.media_verify_batch(int)        FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.media_verify_apply(text[], text[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cloud_usage_rebuild()           TO service_role;
GRANT EXECUTE ON FUNCTION public.media_verify_batch(int)         TO service_role;
GRANT EXECUTE ON FUNCTION public.media_verify_apply(text[], text[]) TO service_role;
