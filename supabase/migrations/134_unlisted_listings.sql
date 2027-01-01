-- ============================================================================
-- 134_unlisted_listings.sql
--   Mağazaya koymadan linkle paylaşma: online bir dünya için "yalnız link"
--   snapshot'ı. Sıradan bir listing satırıdır (kota, medya pinleme, silme ve
--   admin kaldırma aynen işler) ama mağazada ve profilde başkasına görünmez;
--   linke sahip olan get_shared_listing(code) ile alır.
--   İşaret content_summary.unlisted'dan satır yazılırken okunur, böylece
--   publish_listing_snapshot imzası değişmez ve bir an bile açık kalmaz.
-- İdempotent.
-- ============================================================================

ALTER TABLE public.marketplace_listings
  ADD COLUMN IF NOT EXISTS unlisted boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.set_listing_unlisted()
RETURNS trigger LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  NEW.unlisted := COALESCE(NEW.content_summary->>'unlisted', '') = 'true';
  RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_listings_unlisted
  BEFORE INSERT ON public.marketplace_listings
  FOR EACH ROW EXECUTE FUNCTION public.set_listing_unlisted();

ALTER POLICY "Listings public read" ON public.marketplace_listings
  USING (NOT unlisted OR owner_id = (SELECT auth.uid()));

-- Payload okuma izni (115) listing'i görebilene bağlı; "yalnız link"
-- snapshot'ını alıcı tabloda göremez. Kodu gösteren girişli kullanıcıya o
-- payload için kayıt düşülür; kodu bilmeyen Storage'da listeleyemez.
CREATE TABLE IF NOT EXISTS public.share_link_grants (
  user_id      uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  listing_id   uuid NOT NULL REFERENCES public.marketplace_listings(id) ON DELETE CASCADE,
  payload_path text NOT NULL,
  PRIMARY KEY (user_id, listing_id)
);
CREATE INDEX IF NOT EXISTS idx_share_link_grants_listing
  ON public.share_link_grants (listing_id);

ALTER TABLE public.share_link_grants ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.share_link_grants FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.share_link_grants TO authenticated;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public'
                  AND tablename = 'share_link_grants') THEN
    CREATE POLICY "own grants read" ON public.share_link_grants
      FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
  END IF;
END $$;

ALTER POLICY "shared-payloads read" ON storage.objects
  USING (
    bucket_id = 'shared-payloads'
    AND (
      (storage.foldername(name))[1] = (SELECT auth.uid())::text
      OR EXISTS (SELECT 1 FROM public.marketplace_listings l
                  WHERE l.payload_path = storage.objects.name)
      OR EXISTS (SELECT 1 FROM public.share_link_grants g
                  WHERE g.payload_path = storage.objects.name)
      OR (SELECT public.is_admin())
    )
  );

CREATE OR REPLACE FUNCTION public.get_shared_listing(p_code text)
RETURNS SETOF public.marketplace_listings
LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_row marketplace_listings;
BEGIN
  SELECT l.* INTO v_row
    FROM share_links s
    JOIN marketplace_listings l ON l.id = s.listing_id
   WHERE s.code = p_code;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF v_row.unlisted AND auth.uid() IS NOT NULL THEN
    INSERT INTO share_link_grants (user_id, listing_id, payload_path)
    VALUES (auth.uid(), v_row.id, v_row.payload_path)
    ON CONFLICT DO NOTHING;
  END IF;
  RETURN NEXT v_row;
END $$;

REVOKE ALL ON FUNCTION public.get_shared_listing(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_shared_listing(text) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
