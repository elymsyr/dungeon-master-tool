-- ============================================================================
-- 128_security_hardening_3.sql
--   Güvenlik denetimi 2026-12, 4. tur (RAPOR-4) sunucu tarafı.
--   1. world_members: DM kimseyi üye olarak EKLEYEMEZ ya da güncelleyemez,
--      yalnız çıkarır. Üyelik yalnız katılanın başlattığı definer
--      RPC'lerle (redeem_world_invite → answer_join_request) ve sahibin
--      kendi dünyasındaki DM satırıyla oluşur (#1).
--   2. Sahiplik doğrudan tablo yazımıyla devredilemez: worlds.owner_id
--      değişmez, karakterin sahibi dünyanın üyesi olmalı (#4).
--   3. worlds'e doğrudan INSERT de kullanıcı başına online dünya sınırına
--      tabi (#3). Grup sohbeti başlığı ≤ 100, üye ≤ 50 (#3, #6).
--   4. posts / game_listings / messages / marketplace_listings: created_at
--      ve download_count istemciden gelmez (#5).
--   5. Kısıtlı (online_restricted) kullanıcı: kalan yazma kapıları kapanır,
--      is_online_restricted başkasını sorgulamaz (#6, #9).
--   6. Medya: kota rezervasyonu yapana yazılır, onaylanmayan rezervasyon
--      2 saatte düşer, aynı sha için dünya kapsamı önce gelir (#2, #8).
--   7. Küçükler: log_dice_roll hız sınırı, karakter updated_at'i gelecekte
--      olamaz (LWW'yi kilitlemesin), davet kodu kriptografik rastgelelikle,
--      publish_world'ün hatası sahibin id'sini vermez (#7'nin küçük parçası).
--   Bilerek yapılmayanlar (RAPOR-4 #3 bayt sayacı, #7 Realtime DELETE, #10
--   Patreon) docs/audit-2026-12 altındaki uygulama notunda gerekçesiyle.
-- ============================================================================

-- ── 1. world_members: DM yalnız çıkarır ────────────────────────────────────
-- "Members: dm manages" FOR ALL idi: DM herhangi bir kullanıcıyı rızasını
-- sormadan herhangi bir rolle ekleyebiliyor, mevcut satırın user_id'sini
-- değiştirebiliyordu. İstemci world_members'a yalnız SELECT ve DELETE
-- (removeMember / leaveWorld) yapıyor; INSERT/UPDATE'i definer fonksiyonlar
-- (publish_world, tg_world_insert_dm_member, answer_join_request,
-- report_missing_shas) row_security kapalı yazıyor, bu yüzden etkilenmez.
DROP POLICY IF EXISTS "Members: dm manages" ON public.world_members;
DROP POLICY IF EXISTS "Members: dm removes" ON public.world_members;
CREATE POLICY "Members: dm removes" ON public.world_members
  FOR DELETE USING (public.is_world_dm(world_id));

-- ── 2. Sahiplik ────────────────────────────────────────────────────────────
-- "Worlds: dm update" owner_id'yi herhangi bir kullanıcıya devredebiliyordu;
-- hedefin 10 dünya hakkı dolardı. Devir özelliği yok; hesap silme zinciri
-- (ON DELETE CASCADE) bu trigger'a takılmaz.
CREATE OR REPLACE FUNCTION public.tg_worlds_owner_immutable()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
BEGIN
  RAISE EXCEPTION 'worlds.owner_id değiştirilemez' USING ERRCODE = '42501';
END $$;

DROP TRIGGER IF EXISTS trg_worlds_owner_immutable ON public.worlds;
CREATE TRIGGER trg_worlds_owner_immutable
  BEFORE UPDATE OF owner_id ON public.worlds
  FOR EACH ROW WHEN (NEW.owner_id IS DISTINCT FROM OLD.owner_id)
  EXECUTE FUNCTION public.tg_worlds_owner_immutable();

-- "Chars: dm full" / "Chars: update" DM'in owner_id'yi üyelik aramadan
-- yazmasına izin veriyordu (assign_character'ın kuralı RPC'ye bağlıydı).
-- Sahip, çağıranın kendisi ya da karakterin dünyasının üyesi olmalı.
-- Yalnız sahiplik KURULURKEN bakılır: tg_release_owned_chars_on_leave'in
-- NULL'ı ve sahibi değişmeyen güncellemeler geçer. `auth.uid()` boşsa
-- (service_role, bakım betikleri) çağıran bir kullanıcı değil, atlanır.
-- Adı trg_world_characters_lww_upd'den SONRA sıralanır: eski damgalı bir
-- satırı LWW zaten sessizce atlıyor, bu trigger onu hataya çevirmesin.
CREATE OR REPLACE FUNCTION public.tg_char_owner_must_be_member()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public SET row_security = off AS $$
BEGIN
  IF NEW.owner_id IS NOT NULL
     AND auth.uid() IS NOT NULL
     AND NEW.owner_id <> auth.uid()
     AND (TG_OP = 'INSERT' OR NEW.owner_id IS DISTINCT FROM OLD.owner_id)
     AND NOT EXISTS (SELECT 1 FROM public.world_members m
                      WHERE m.world_id = NEW.world_id
                        AND m.user_id  = NEW.owner_id) THEN
    RAISE EXCEPTION 'character owner must be a member of the world'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_world_characters_owner_member ON public.world_characters;
CREATE TRIGGER trg_world_characters_owner_member
  BEFORE INSERT OR UPDATE ON public.world_characters
  FOR EACH ROW EXECUTE FUNCTION public.tg_char_owner_must_be_member();

-- ── 3. Dünya sayısı, sohbet sınırları ──────────────────────────────────────
-- Sınır yalnız publish_world içindeydi; "Worlds: owner insert" ile doğrudan
-- INSERT onu atlıyordu. publish_world'ün kendi kontrolü yerinde kalır.
CREATE OR REPLACE FUNCTION public.enforce_world_count()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public SET row_security = off AS $$
DECLARE v_count INT;
BEGIN
  SELECT count(*) INTO v_count FROM public.worlds WHERE owner_id = NEW.owner_id;
  IF v_count >= public.max_online_worlds_per_user() THEN
    RAISE EXCEPTION 'online world limit reached (%/%)',
      v_count, public.max_online_worlds_per_user()
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_enforce_world_count ON public.worlds;
CREATE TRIGGER trg_enforce_world_count
  BEFORE INSERT ON public.worlds
  FOR EACH ROW EXECUTE FUNCTION public.enforce_world_count();

-- Başlık uzunluğu: RPC'ler aşağıda; doğrudan INSERT ("anyone can create")
-- için de kolon sınırı. NOT VALID: var olan satırlar taranmaz.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
                  WHERE conrelid = 'public.conversations'::regclass
                    AND conname = 'conversations_title_len') THEN
    ALTER TABLE public.conversations
      ADD CONSTRAINT conversations_title_len
      CHECK (title IS NULL OR length(title) <= 100) NOT VALID;
  END IF;
END $$;

-- ── 4. created_at / download_count sunucuda ────────────────────────────────
-- authenticated bu kolonlara INSERT ve UPDATE yazabiliyordu: post hız sınırı
-- (created_at > now() - …) eski tarihle atlanıyor, "en yeni" sıralaması
-- 2099'la ele geçiriliyor, indirme sayacı (RAPOR #16) PATCH ile
-- şişiriliyordu. İstemci bu kolonları hiç göndermiyor. `current_user`:
-- definer fonksiyonlar (increment_listing_downloads, publish_listing_snapshot)
-- sahibi olarak çalıştığı için etkilenmez; SQL editörü / service_role de.
CREATE OR REPLACE FUNCTION public.tg_pin_created_at()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.created_at := CASE WHEN TG_OP = 'INSERT' THEN now()
                           ELSE OLD.created_at END;
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.tg_pin_download_count()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.download_count := CASE WHEN TG_OP = 'INSERT' THEN 0
                               ELSE OLD.download_count END;
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_pin_created_at ON public.posts;
CREATE TRIGGER trg_pin_created_at BEFORE INSERT OR UPDATE ON public.posts
  FOR EACH ROW EXECUTE FUNCTION public.tg_pin_created_at();
DROP TRIGGER IF EXISTS trg_pin_created_at ON public.game_listings;
CREATE TRIGGER trg_pin_created_at BEFORE INSERT OR UPDATE ON public.game_listings
  FOR EACH ROW EXECUTE FUNCTION public.tg_pin_created_at();
DROP TRIGGER IF EXISTS trg_pin_created_at ON public.messages;
CREATE TRIGGER trg_pin_created_at BEFORE INSERT OR UPDATE ON public.messages
  FOR EACH ROW EXECUTE FUNCTION public.tg_pin_created_at();
DROP TRIGGER IF EXISTS trg_pin_created_at ON public.marketplace_listings;
CREATE TRIGGER trg_pin_created_at BEFORE INSERT OR UPDATE ON public.marketplace_listings
  FOR EACH ROW EXECUTE FUNCTION public.tg_pin_created_at();
DROP TRIGGER IF EXISTS trg_pin_download_count ON public.marketplace_listings;
CREATE TRIGGER trg_pin_download_count BEFORE INSERT OR UPDATE ON public.marketplace_listings
  FOR EACH ROW EXECUTE FUNCTION public.tg_pin_download_count();

-- ── 5. Kısıtlı kullanıcı ───────────────────────────────────────────────────
-- is_online_restricted(p_user) SECURITY DEFINER ve authenticated'a açıktı:
-- profil aramasından alınan her id için moderasyon durumu sorgulanabiliyordu
-- (127'nin amacı). Parametre yok sayılır; imza, ona bağlı politikalar için
-- kalır (hepsi parametresiz çağırıyor).
CREATE OR REPLACE FUNCTION public.is_online_restricted(p_user uuid DEFAULT auth.uid())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(
    (SELECT online_restricted FROM public.profiles_private
      WHERE user_id = auth.uid()),
    false)
$$;

-- INSERT politikaları bayrağa zaten bakıyordu (posts, game_listings,
-- messages); UPDATE'ler ve marketplace bakmıyordu: kısıtlı spamcı eski
-- post'unu reklamla değiştirebiliyor, listing açabiliyordu. Silme serbest.
ALTER POLICY "posts author update" ON public.posts
  USING (((SELECT auth.uid()) = author_id) AND NOT (SELECT public.is_online_restricted()))
  WITH CHECK (((SELECT auth.uid()) = author_id) AND NOT (SELECT public.is_online_restricted()));
ALTER POLICY "game_listings owner update" ON public.game_listings
  USING (((SELECT auth.uid()) = owner_id) AND NOT (SELECT public.is_online_restricted()))
  WITH CHECK (((SELECT auth.uid()) = owner_id) AND NOT (SELECT public.is_online_restricted()));
ALTER POLICY "Owner inserts own listings" ON public.marketplace_listings
  WITH CHECK (((SELECT auth.uid()) = owner_id) AND NOT (SELECT public.is_online_restricted()));
ALTER POLICY "Owner updates own listings" ON public.marketplace_listings
  USING (((SELECT auth.uid()) = owner_id) AND NOT (SELECT public.is_online_restricted()))
  WITH CHECK (((SELECT auth.uid()) = owner_id) AND NOT (SELECT public.is_online_restricted()));
ALTER POLICY "Conversations: anyone can create" ON public.conversations
  WITH CHECK (((SELECT auth.uid()) = created_by) AND NOT (SELECT public.is_online_restricted()));

CREATE OR REPLACE FUNCTION public.publish_listing_snapshot(
  p_listing_id uuid, p_item_type text, p_title text, p_description text,
  p_language text, p_tags text[], p_changelog text, p_content_hash text,
  p_payload_path text, p_size_bytes bigint,
  p_cover_image_b64 text DEFAULT NULL::text,
  p_template_name text DEFAULT NULL::text,
  p_content_summary jsonb DEFAULT NULL::jsonb,
  p_content_rating text DEFAULT 'all'::text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  v_new_id UUID := COALESCE(p_listing_id, gen_random_uuid());
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'auth required to publish to the marketplace'
      USING ERRCODE = '42501';
  END IF;
  IF public.is_online_restricted() THEN
    RAISE EXCEPTION 'online_restricted' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.marketplace_listings (
    id, owner_id, item_type, title, description, language,
    tags, changelog, content_hash, payload_path, size_bytes, cover_image_b64,
    template_name, content_summary, content_rating
  ) VALUES (
    v_new_id, auth.uid(), p_item_type, p_title, p_description, p_language,
    COALESCE(p_tags, '{}'), p_changelog, p_content_hash, p_payload_path,
    p_size_bytes, p_cover_image_b64, p_template_name, p_content_summary,
    COALESCE(p_content_rating, 'all')
  );
  RETURN v_new_id;
END $$;

CREATE OR REPLACE FUNCTION public.update_listing_cover(p_id uuid, p_cover_image_b64 text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  IF public.is_online_restricted() THEN
    RAISE EXCEPTION 'online_restricted' USING ERRCODE = '42501';
  END IF;
  UPDATE public.marketplace_listings
     SET cover_image_b64 = p_cover_image_b64
   WHERE id = p_id
     AND owner_id = auth.uid();
END $$;

CREATE OR REPLACE FUNCTION public.create_group_conversation(p_title text, p_members uuid[])
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  v_uid     UUID := auth.uid();
  v_conv_id UUID;
  v_member  UUID;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not authenticated';
  END IF;
  IF public.is_online_restricted() THEN
    RAISE EXCEPTION 'online_restricted' USING ERRCODE = '42501';
  END IF;
  IF p_title IS NULL OR length(btrim(p_title)) = 0 THEN
    RAISE EXCEPTION 'title required';
  END IF;
  IF length(p_title) > 100 THEN
    RAISE EXCEPTION 'title too long' USING ERRCODE = '22023';
  END IF;
  IF p_members IS NOT NULL AND cardinality(p_members) > 50 THEN
    RAISE EXCEPTION 'too many members' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.conversations (is_group, title, created_by)
  VALUES (true, p_title, v_uid)
  RETURNING id INTO v_conv_id;

  -- Yaratıcıyı her zaman ekle.
  INSERT INTO public.conversation_members (conversation_id, user_id)
  VALUES (v_conv_id, v_uid)
  ON CONFLICT DO NOTHING;

  IF p_members IS NOT NULL THEN
    FOREACH v_member IN ARRAY p_members LOOP
      IF v_member IS NOT NULL AND v_member <> v_uid THEN
        INSERT INTO public.conversation_members (conversation_id, user_id)
        VALUES (v_conv_id, v_member)
        ON CONFLICT DO NOTHING;
      END IF;
    END LOOP;
  END IF;

  RETURN v_conv_id;
END $$;

CREATE OR REPLACE FUNCTION public.rename_conversation(p_conv_id uuid, p_title text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE
  v_uid UUID := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not authenticated';
  END IF;
  IF public.is_online_restricted() THEN
    RAISE EXCEPTION 'online_restricted' USING ERRCODE = '42501';
  END IF;
  IF p_title IS NULL OR length(btrim(p_title)) = 0 THEN
    RAISE EXCEPTION 'title required';
  END IF;
  IF length(btrim(p_title)) > 100 THEN
    RAISE EXCEPTION 'title too long' USING ERRCODE = '22023';
  END IF;

  -- Yalnızca admin + grup olan konuşma
  IF NOT EXISTS (
    SELECT 1 FROM conversations
    WHERE id = p_conv_id AND created_by = v_uid AND is_group = true
  ) THEN
    RAISE EXCEPTION 'only admin can rename group';
  END IF;

  UPDATE conversations SET title = btrim(p_title) WHERE id = p_conv_id;
END $$;

-- ── 6. Medya kotası ────────────────────────────────────────────────────────
-- Kota, baytların o anki SAHİBİNE yazılıyordu (dünya / paket / karakterin
-- owner_id'si). DM bir karakterin sahibini başka birine verip onun adına
-- 9 GiB'lık havuzu rezervasyonla (tek bayt yüklemeden) dolduruyordu.
-- Artık baytlar rezervasyonu YAPANA yazılır; sahiplik değişince kota
-- taşınmaz. Mevcut satırlar bugünkü sahibe yazılır (eski hesabın aynısı).
ALTER TABLE public.world_media
  ADD COLUMN IF NOT EXISTS reserved_by uuid
  REFERENCES auth.users(id) ON DELETE SET NULL;

UPDATE public.world_media m
   SET reserved_by = (
     SELECT COALESCE(w.owner_id, p.owner_id, c.owner_id, cw.owner_id)
       FROM (SELECT 1) x
       LEFT JOIN public.worlds w           ON w.id  = m.world_id
       LEFT JOIN public.user_packages p    ON p.id  = m.package_id
       LEFT JOIN public.world_characters c ON c.id  = m.character_id
       LEFT JOIN public.worlds cw          ON cw.id = c.world_id)
 WHERE m.reserved_by IS NULL;

CREATE INDEX IF NOT EXISTS idx_world_media_reserved_by
  ON public.world_media (reserved_by);

-- reserved_by boşsa (doğrudan eklenen satır, hesabı silinen) eski hesap: sahibine.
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
    ((SELECT COALESCE(SUM(bytes), 0) FROM public.world_media)
     + (SELECT COALESCE(SUM(bytes), 0) FROM public.pub_assets))::bigint
$$;

-- media_reserve: (a) rezervasyon `reserved_by` ile yazılır, (b) yüklenip
-- onaylanmayan rezervasyon 2 saat sonra düşer (presign 1 saat; istemci
-- bir sonraki rezervasyonda onları yeniden döner). Düşmeyen satır kotadan
-- sonsuza dek sayılıyordu. Silme R2 tahliye kuyruğunu kendiliğinden
-- besler (trg_world_media_evict); satır yoksa kick_r2_evict_sweep susar.
CREATE OR REPLACE FUNCTION public.media_reserve(_scope text, _id text, _items jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public', 'pg_temp' AS $$
DECLARE
  v_uid       UUID := auth.uid();
  v_world     TEXT := CASE WHEN _scope = 'world'     THEN _id END;
  v_package   TEXT := CASE WHEN _scope = 'package'   THEN _id END;
  v_character TEXT := CASE WHEN _scope = 'character' THEN _id END;
  v_item      JSONB;
  v_sha       TEXT;
  v_ext       TEXT;
  v_kind      TEXT;
  v_mime      TEXT;
  v_bytes     BIGINT;
  v_max       BIGINT;
  v_uploaded  BOOLEAN;
  v_new       JSONB := '[]'::jsonb;   -- bulutta hiç olmayanlar
  v_new_bytes BIGINT := 0;
  v_upload    TEXT[] := '{}';
  v_too_large TEXT[] := '{}';
  v_u         RECORD;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_signed_in' USING ERRCODE = '42501';
  END IF;
  IF NOT public._media_scope_owner(_scope, _id, v_uid) THEN
    RAISE EXCEPTION 'not_scope_owner' USING ERRCODE = '42501';
  END IF;
  IF jsonb_typeof(_items) IS DISTINCT FROM 'array'
     OR jsonb_array_length(_items) > 500 THEN
    RAISE EXCEPTION 'invalid_items' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('media_reserve'));

  DELETE FROM public.world_media
   WHERE NOT uploaded AND created_at < now() - interval '2 hours';

  FOR v_item IN SELECT * FROM jsonb_array_elements(_items) LOOP
    v_sha   := lower(v_item->>'sha');
    v_ext   := lower(COALESCE(v_item->>'ext', ''));
    v_kind  := v_item->>'kind';
    v_mime  := lower(COALESCE(v_item->>'mime', ''));
    v_bytes := (v_item->>'bytes')::bigint;
    v_max   := public.world_media_max_bytes(v_kind);

    IF v_sha IS NULL OR v_sha !~ '^[0-9a-f]{64}$'
       OR v_ext !~ '^(\.[a-z0-9]{1,10})?$'
       OR v_max IS NULL
       OR v_bytes IS NULL OR v_bytes <= 0
       OR NOT (v_mime ~ '^(image|audio)/[a-z0-9.+-]+$'
               OR v_mime IN ('application/pdf', 'application/octet-stream')) THEN
      RAISE EXCEPTION 'invalid_item' USING ERRCODE = '22023',
        HINT = v_item::text;
    END IF;

    IF v_bytes > v_max THEN
      v_too_large := array_append(v_too_large, v_sha);
      CONTINUE;
    END IF;
    IF v_sha = ANY(v_upload) THEN
      CONTINUE;   -- aynı partide iki kez
    END IF;

    SELECT uploaded INTO v_uploaded FROM public.world_media
     WHERE sha256 = v_sha
       AND (world_id = v_world OR package_id = v_package
            OR character_id = v_character);
    IF FOUND THEN
      IF NOT v_uploaded THEN
        v_upload := array_append(v_upload, v_sha);
      END IF;
      CONTINUE;
    END IF;

    v_upload := array_append(v_upload, v_sha);
    v_new := v_new || jsonb_build_object('sha', v_sha, 'ext', v_ext,
               'bytes', v_bytes, 'kind', v_kind, 'mime', v_mime);
    v_new_bytes := v_new_bytes + v_bytes;
  END LOOP;

  IF v_new_bytes > 0 THEN
    SELECT * INTO v_u FROM public._media_usage(v_uid);
    IF v_u.user_used + v_new_bytes > public.world_media_user_cap_bytes() THEN
      RAISE EXCEPTION 'media_user_full' USING ERRCODE = 'P0001',
        HINT = format('used=%s new=%s cap=%s', v_u.user_used, v_new_bytes,
                      public.world_media_user_cap_bytes());
    END IF;
    IF v_u.total_used + v_new_bytes > public.media_total_cap_bytes() THEN
      RAISE EXCEPTION 'media_pool_full' USING ERRCODE = 'P0001',
        HINT = format('used=%s new=%s cap=%s', v_u.total_used, v_new_bytes,
                      public.media_total_cap_bytes());
    END IF;

    INSERT INTO public.world_media
      (world_id, package_id, character_id, sha256, ext, bytes, kind, mime,
       reserved_by)
    SELECT v_world, v_package, v_character, n->>'sha', n->>'ext',
           (n->>'bytes')::bigint, n->>'kind', n->>'mime', v_uid
      FROM jsonb_array_elements(v_new) n;
  END IF;

  RETURN jsonb_build_object('upload', to_jsonb(v_upload),
                            'too_large', to_jsonb(v_too_large));
END $$;

-- media_sign_get: aynı sha birden çok kapsamda varsa en eski satır
-- seçiliyordu; dünyada karakteri olan bir oyuncu, DM'in ileride ekleyeceği
-- görselin sha'sını kendi karakter kapsamında önceden "onaylayıp" (R2'ye
-- hiçbir şey yüklemeden) anahtarı kendisine alabiliyor, DM'in görseli
-- herkes için kırılıyordu. Dünya kapsamı (yalnız DM yazar) önce gelir.
-- Kalıcı çözüm onayı R2'de doğrulamak (RAPOR-4 #2/#8, uygulama notunda).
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
   ORDER BY m.sha256, (m.world_id IS NULL), m.created_at
$$;

-- ── 7. Küçükler ────────────────────────────────────────────────────────────
-- log_dice_roll: DM'in oturum günlüğüne yazan oyuncu için hız sınırı yoktu
-- (1 saatlik saklama var, dakika başına sınır yok). Sınırda sessizce FALSE.
CREATE OR REPLACE FUNCTION public.log_dice_roll(
  p_world_id text, p_character text, p_kind text, p_label text,
  p_total integer, p_detail text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public' SET row_security TO 'off' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.is_world_member(p_world_id) THEN
    RETURN FALSE;
  END IF;
  IF p_kind IS NULL OR p_kind NOT IN ('roll', 'skill', 'save')
     OR p_total IS NULL OR p_detail IS NULL
     OR length(p_detail) > 200
     OR length(coalesce(p_character, '')) > 80
     OR length(coalesce(p_label, '')) > 80 THEN
    RAISE EXCEPTION 'invalid dice roll' USING ERRCODE = '22023';
  END IF;

  IF (SELECT count(*) FROM public.world_dice_rolls
       WHERE world_id = p_world_id AND user_id = auth.uid()
         AND created_at > now() - interval '1 minute') >= 60 THEN
    RETURN FALSE;
  END IF;

  DELETE FROM public.world_dice_rolls
   WHERE world_id = p_world_id
     AND created_at < now() - interval '1 hour';

  INSERT INTO public.world_dice_rolls
    (world_id, user_id, character, kind, label, total, detail)
  VALUES
    (p_world_id, auth.uid(), nullif(p_character, ''), p_kind,
     nullif(p_label, ''), p_total, p_detail);
  RETURN TRUE;
END $$;

-- Oyuncu kendi karakterinin updated_at'ini 2099 yaparsa
-- trg_world_characters_lww_upd (new.updated_at < old.updated_at) DM'in o
-- karakterdeki her değişikliğini ve oyuncu atılınca çalışan
-- tg_release_owned_chars_on_leave'i sessizce yutuyordu. Saat sapmasına
-- 1 dakika pay (kırpma kabul etmeyi bozmaz, yalnız damgayı keser). Adı LWW trigger'larından ÖNCE sıralanır.
CREATE OR REPLACE FUNCTION public.tg_clamp_future_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
BEGIN
  IF NEW.updated_at > now() + interval '1 minute' THEN
    NEW.updated_at := now() + interval '1 minute';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_world_characters_clamp_ts ON public.world_characters;
CREATE TRIGGER trg_world_characters_clamp_ts
  BEFORE INSERT OR UPDATE ON public.world_characters
  FOR EACH ROW EXECUTE FUNCTION public.tg_clamp_future_updated_at();

-- Davet kodu random()'la üretiliyordu (kriptografik değil). gen_random_uuid()
-- pg_strong_random kullanıyor; ilk baytı tamamen rastgele (sürüm/varyant
-- bitleri 6. ve 8. baytta) ve 256 alfabenin 32 uzunluğuna tam bölünüyor:
-- sapma yok. Gövdeler canlıdakinin aynısı, yalnız o ifade değişti.
CREATE OR REPLACE FUNCTION public.create_world_invite(p_world_id text, p_expires_secs integer DEFAULT NULL::integer, p_uses integer DEFAULT 1)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
 SET row_security TO 'off'
AS $function$
DECLARE
  v_alpha   CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_code    TEXT;
  v_attempt INT := 0;
BEGIN
  IF NOT public.is_world_dm(p_world_id) THEN
    RAISE EXCEPTION 'dm role required for world %', p_world_id USING ERRCODE = '42501';
  END IF;
  IF p_uses < 1 OR p_uses > 100 THEN
    RAISE EXCEPTION 'p_uses must be between 1 and 100';
  END IF;

  LOOP
    v_attempt := v_attempt + 1;
    IF v_attempt > 10 THEN
      RAISE EXCEPTION 'could not generate unique invite code after 10 attempts';
    END IF;

    v_code := '';
    FOR i IN 1..8 LOOP
      v_code := v_code || substr(v_alpha, 1 + get_byte(uuid_send(gen_random_uuid()), 0) % length(v_alpha), 1);
    END LOOP;

    BEGIN
      INSERT INTO public.world_invites (code, world_id, created_by, expires_at, uses_left)
      VALUES (
        v_code,
        p_world_id,
        auth.uid(),
        CASE WHEN p_expires_secs IS NULL THEN NULL
             ELSE now() + (p_expires_secs || ' seconds')::INTERVAL END,
        p_uses
      );
      RETURN v_code;
    EXCEPTION WHEN unique_violation THEN
      CONTINUE;
    END;
  END LOOP;
END $function$;

CREATE OR REPLACE FUNCTION public.ensure_world_invite(p_world_id text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
 SET row_security TO 'off'
AS $function$
DECLARE
  v_code   TEXT;
  v_alpha  CONSTANT TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_attempt INT := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'auth required' USING ERRCODE = '42501';
  END IF;
  IF NOT public.is_world_dm(p_world_id) THEN
    RAISE EXCEPTION 'dm role required' USING ERRCODE = '42501';
  END IF;

  SELECT code INTO v_code
  FROM public.world_invites
  WHERE world_id = p_world_id;

  IF v_code IS NOT NULL THEN
    RETURN v_code;
  END IF;

  LOOP
    v_attempt := v_attempt + 1;
    IF v_attempt > 10 THEN
      RAISE EXCEPTION 'could not generate unique invite code';
    END IF;
    v_code := '';
    FOR i IN 1..8 LOOP
      v_code := v_code || substr(v_alpha,
        1 + get_byte(uuid_send(gen_random_uuid()), 0) % length(v_alpha), 1);
    END LOOP;
    BEGIN
      INSERT INTO public.world_invites
        (code, world_id, created_by, uses_left, expires_at)
      VALUES (v_code, p_world_id, auth.uid(), 99999, NULL);
      RETURN v_code;
    EXCEPTION WHEN unique_violation THEN
      CONTINUE;
    END;
  END LOOP;
END $function$;

-- publish_world'ün hatası başkasının dünyasının sahibini (id) söylüyordu:
-- Realtime DELETE'ten toplanan dünya id'leri böyle kişiye bağlanıyordu
-- (RAPOR-4 #7). Metin id'siz, ERRCODE aynı; gövdenin geri kalanı canlıdakinin
-- aynısı.
CREATE OR REPLACE FUNCTION public.publish_world(p_world_id text, p_world_name text, p_template_id text, p_template_hash text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
 SET row_security TO 'off'
AS $function$
DECLARE
  v_existing_owner UUID;
  v_world_count    INT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'auth required' USING ERRCODE = '42501';
  END IF;

  SELECT owner_id INTO v_existing_owner
  FROM public.worlds WHERE id = p_world_id;

  IF v_existing_owner IS NULL THEN
    -- Yeni dünya — per-user online dünya limiti.
    SELECT count(*) INTO v_world_count
    FROM public.worlds WHERE owner_id = auth.uid();
    IF v_world_count >= public.max_online_worlds_per_user() THEN
      RAISE EXCEPTION 'online world limit reached (%/%)',
        v_world_count, public.max_online_worlds_per_user()
        USING ERRCODE = 'check_violation';
    END IF;

    INSERT INTO public.worlds (
      id, owner_id, world_name, template_id, template_hash
    ) VALUES (
      p_world_id, auth.uid(), p_world_name, p_template_id, p_template_hash
    );
  ELSIF v_existing_owner = auth.uid() THEN
    UPDATE public.worlds
       SET world_name    = p_world_name,
           template_id   = p_template_id,
           template_hash = p_template_hash,
           updated_at    = now()
     WHERE id = p_world_id;
  ELSE
    RAISE EXCEPTION 'world % owned by different user', p_world_id
      USING ERRCODE = '42501';
  END IF;

  -- DM membership idempotent.
  INSERT INTO public.world_members (world_id, user_id, role)
  VALUES (p_world_id, auth.uid(), 'dm')
  ON CONFLICT (world_id, user_id) DO UPDATE SET role = 'dm';
END $function$;

-- ── Mühür: yeni trigger fonksiyonları istemciden çağrılamaz ────────────────
REVOKE ALL ON FUNCTION public.tg_worlds_owner_immutable(),
                       public.tg_char_owner_must_be_member(),
                       public.enforce_world_count(),
                       public.tg_pin_created_at(),
                       public.tg_pin_download_count(),
                       public.tg_clamp_future_updated_at()
  FROM PUBLIC, anon, authenticated;

NOTIFY pgrst, 'reload schema';
