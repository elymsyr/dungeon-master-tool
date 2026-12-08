-- ============================================================================
-- 113_security_hardening_2.sql
--   Güvenlik denetimi 2026-12'nin SQL tarafı.
--   1. Yeni fonksiyonlar PUBLIC'e açık doğmasın (082'nin kilidi tutmuyordu).
--   2. pub_asset_release: girişsiz çağrı yok, yalnız kendi ref'in.
--   3. profiles: kullanıcı yalnız kendi yazdığı kolonları günceller;
--      online_restricted* admin'in. Satırı silemez.
--   4. world_media: dünya kapsamındaki satırları yalnız DM okur.
--   5. Storage: avatars / post-images / free-media'ya hesap başı dosya tavanı.
--   6. İndirme sayacı kişi başı bir kez artar.
--   7. Küçükler: ölü campaign-backups politikaları, iki trigger'da sabit
--      search_path.
--   8. Mühür: public'teki bütün SECURITY DEFINER fonksiyonlardan PUBLIC/anon
--      EXECUTE geri alınır (082'nin döngüsü). En sonda, çünkü üstteki
--      bölümlerin değiştirdiği fonksiyonları da kapsamalı.
--   Ban'ın Auth seviyesine taşınması 114'te: auth şemasına yazma yetkisine
--   bağlı, orada çıkacak bir sorun bunları geri aldırmasın.
-- ============================================================================

-- ── 1. Varsayılan EXECUTE ──────────────────────────────────────────────────
-- Fonksiyonlarda PUBLIC EXECUTE Postgres'in global, yerleşik varsayılanı.
-- 082'nin `IN SCHEMA public` REVOKE'u onu kaldıramaz (şema bazlı kayıt yalnız
-- şema bazlı bir GRANT'i geri alır); global kayıt kaldırır. Supabase'in
-- authenticated / service_role için şema bazlı varsayılanları yerinde kalır.
-- Bundan sonra: anon'un çağıracağı her fonksiyon açık bir
-- `GRANT EXECUTE ... TO anon` taşır; public dışındaki şemalarda yazılan
-- fonksiyonlar authenticated'a da açıkça GRANT edilir.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- ── 2. pub_asset_release ───────────────────────────────────────────────────
-- 089'da auth.uid() NULL ise sahiplik filtresi kalkıyordu ("service_role /
-- moderasyon" için). Öyle bir çağıran yok: admin silmesi 091'de doğrudan
-- DELETE, Worker çağırmıyor. Girişsiz çağrı artık hata.
CREATE OR REPLACE FUNCTION public.pub_asset_release(
  _ref_key TEXT,
  _sha     TEXT DEFAULT NULL
) RETURNS INT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  v_uid     UUID := auth.uid();
  v_removed INT;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_signed_in' USING ERRCODE = '42501';
  END IF;
  IF _ref_key IS NULL OR _ref_key = '' THEN
    RAISE EXCEPTION 'invalid_ref_key' USING ERRCODE = '22023';
  END IF;

  DELETE FROM public.pub_asset_refs r
   WHERE r.ref_key = _ref_key
     AND (_sha IS NULL OR r.sha256 = _sha)
     AND r.owner_id = v_uid;

  GET DIAGNOSTICS v_removed = ROW_COUNT;
  RETURN v_removed;
END $$;

-- ── 3. profiles kolon yetkisi ──────────────────────────────────────────────
-- "User manages own profile" (FOR ALL) satırı sahibine bağlıyor, kolonu
-- değil: kısıtlanan kullanıcı online_restricted'ı kendisi false yapabiliyor,
-- satırı silip yeniden ekleyerek de sıfırlayabiliyordu. Listede istemcinin
-- yazdığı kolonlar var (profiles_remote_ds create/update; upsert'ün SET'i
-- user_id'yi de içerir). last_active_at / app_version / platform definer
-- user_heartbeat'ten, online_restricted* definer admin RPC'lerinden yazılır;
-- hesap silme delete_my_account'ta (definer).
REVOKE UPDATE, DELETE ON public.profiles FROM authenticated;
GRANT UPDATE (user_id, username, display_name, bio, avatar_url,
              hidden_from_discover, updated_at)
  ON public.profiles TO authenticated;

-- ── 4. world_media okuma ───────────────────────────────────────────────────
-- Her üye dünyanın bütün medya satırlarını (SHA'larını) görüyordu; DM'in
-- paylaşmadığı kartların görselleri de imzalanabiliyordu. Dünya kapsamını
-- yalnız DM okur: dünya medyasını okuyan/yazan her yol DM tarafında
-- (WorldMediaSync upload/prune). Oyuncu paylaşılan kartlardaki SHA'larla
-- media_sign_get (definer) üzerinden eskisi gibi imza alır. Paket ve
-- karakter dalları değişmedi.
DROP POLICY IF EXISTS "world_media: scope read" ON public.world_media;
CREATE POLICY "world_media: scope read" ON public.world_media
  FOR SELECT USING (
    public.is_world_dm(world_id)
    OR EXISTS (SELECT 1 FROM public.user_packages p
                WHERE p.id = world_media.package_id
                  AND p.owner_id = (SELECT auth.uid()))
    OR EXISTS (SELECT 1 FROM public.world_characters c
                WHERE c.id = world_media.character_id
                  AND (c.owner_id = (SELECT auth.uid())
                       OR (c.world_id IS NOT NULL
                           AND public.is_world_member(c.world_id))))
  );

-- ── 5. Storage dosya tavanı ────────────────────────────────────────────────
-- Üç public bucket'ta "kendi klasörüne yaz" vardı, sınır yoktu. Sayım
-- politikada alt sorgu değil fonksiyon: storage.objects'in kendi
-- politikasında storage.objects'i sorgulamak, alt sorgulu bir SELECT
-- politikası eklendiği gün bütün yüklemeleri "infinite recursion" ile kırar.
-- INVOKER: sayım çağıranın RLS'iyle, kendi klasörü üzerinden yapılır
-- ("<bucket> owner read", 058).
-- Tavanlar: avatar sabit yola upsert (en çok 2 dosya), post görseli post
-- silinince gider, free-media portre + dünya/paket kapağı.
-- shortcut: aynı anda gelen yüklemeler tavanı birkaç dosya aşabilir; kötüye
-- kullanımı durdurmaya yeter, kesin kota gerekirse sayaç tablosuna geç.
CREATE OR REPLACE FUNCTION public.my_storage_object_count(p_bucket TEXT)
RETURNS BIGINT
LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT count(*) FROM storage.objects o
   WHERE o.bucket_id = p_bucket
     AND (storage.foldername(o.name))[1] = (SELECT auth.uid())::text;
$$;
GRANT EXECUTE ON FUNCTION public.my_storage_object_count(TEXT) TO authenticated;

DROP POLICY IF EXISTS "avatars owner write" ON storage.objects;
CREATE POLICY "avatars owner write"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'avatars'
    AND auth.uid()::text = (storage.foldername(name))[1]
    AND public.my_storage_object_count('avatars') < 10
  );

DROP POLICY IF EXISTS "post-images owner insert" ON storage.objects;
CREATE POLICY "post-images owner insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'post-images'
    AND auth.uid()::text = (storage.foldername(name))[1]
    AND public.my_storage_object_count('post-images') < 1000
  );

DROP POLICY IF EXISTS "free-media owner insert" ON storage.objects;
CREATE POLICY "free-media owner insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'free-media'
    AND auth.uid()::text = (storage.foldername(name))[1]
    AND public.my_storage_object_count('free-media') < 1000
  );

-- ── 6. İndirme sayacı ──────────────────────────────────────────────────────
-- Her çağrı +1 sayıyordu ve kimin çağırdığı tutulmuyordu; bir döngü bir
-- listing'i en üste taşıyabiliyordu. Artık kişi başı bir kez. Eski sayılar
-- korunur.
CREATE TABLE IF NOT EXISTS public.listing_downloads (
  listing_id UUID NOT NULL REFERENCES public.marketplace_listings(id) ON DELETE CASCADE,
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  PRIMARY KEY (listing_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_listing_downloads_user
  ON public.listing_downloads (user_id);
-- Yalnız aşağıdaki definer fonksiyon yazar.
ALTER TABLE public.listing_downloads ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.listing_downloads FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.increment_listing_downloads(p_id UUID)
RETURNS BIGINT
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  v_uid       UUID := auth.uid();
  v_new_count BIGINT;
BEGIN
  IF v_uid IS NULL THEN
    RETURN 0;
  END IF;

  INSERT INTO public.listing_downloads (listing_id, user_id)
  SELECT p_id, v_uid
   WHERE EXISTS (SELECT 1 FROM public.marketplace_listings WHERE id = p_id)
  ON CONFLICT DO NOTHING;

  IF FOUND THEN
    UPDATE public.marketplace_listings
       SET download_count = download_count + 1
     WHERE id = p_id
    RETURNING download_count INTO v_new_count;
  ELSE
    SELECT download_count INTO v_new_count
      FROM public.marketplace_listings WHERE id = p_id;
  END IF;

  RETURN COALESCE(v_new_count, 0);
END $$;

-- ── 7. Küçükler ────────────────────────────────────────────────────────────
-- 077 campaign-backups politikalarını adına göre silmişti; adında bucket
-- geçmeyen dördü kaldı. Gövdesine göre sil.
DO $$
DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT policyname FROM pg_policies
     WHERE schemaname = 'storage' AND tablename = 'objects'
       AND (qual LIKE '%campaign-backups%' OR with_check LIKE '%campaign-backups%')
  LOOP
    EXECUTE format('DROP POLICY %I ON storage.objects', r.policyname);
  END LOOP;
END $$;

-- 087'nin CREATE OR REPLACE'i 072'nin search_path'ini sıfırlamıştı.
ALTER FUNCTION public.enforce_listing_immutability() SET search_path = public, pg_temp;
ALTER FUNCTION public.tg_skip_row() SET search_path = public, pg_temp;

-- ── 8. Mühür ───────────────────────────────────────────────────────────────
-- 082'nin döngüsü: authenticated / service_role erişimi önce açık GRANT'e
-- çevrilir, sonra PUBLIC ve anon geri alınır. 082'den sonra yazılan
-- pub_asset_release, next_*_revision ve get_shared_entit* anon'a açık
-- kalmıştı. Idempotent.
DO $$
DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT p.oid, p.oid::regprocedure::text AS sig
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public' AND p.prosecdef
  LOOP
    IF has_function_privilege('authenticated', r.oid, 'EXECUTE') THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', r.sig);
    END IF;
    IF has_function_privilege('service_role', r.oid, 'EXECUTE') THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', r.sig);
    END IF;
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC', r.sig);
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM anon', r.sig);
  END LOOP;
END $$;

-- Bilinçli anon yüzeyi: misafir bildirimleri (111).
GRANT EXECUTE ON FUNCTION public.list_notifications() TO anon;

-- Bu ikisini yalnız definer tetikleyiciler çağırır (094/097/098/101);
-- istemciden çağrı, dünyadaki herkese boş bir senkron sinyali gönderir.
REVOKE EXECUTE ON FUNCTION public.next_world_revision(TEXT),
                           public.next_package_revision(TEXT) FROM authenticated;
-- Başkasının toplam kullanımını gösteriyordu. Çağıranlar admin listesi ve
-- check_asset_quota, ikisi de definer; istemci çağırmıyor.
REVOKE EXECUTE ON FUNCTION public.get_user_total_storage_used(UUID) FROM authenticated;

NOTIFY pgrst, 'reload schema';
