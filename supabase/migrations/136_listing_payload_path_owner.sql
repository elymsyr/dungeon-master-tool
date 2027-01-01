-- 136: ilan dosyası ilanı açanın klasöründe olmalı.
CREATE OR REPLACE FUNCTION public._listing_payload_path_own()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public', 'pg_temp'
AS $$
BEGIN
  IF split_part(NEW.payload_path, '/', 1) <> NEW.owner_id::text THEN
    RAISE EXCEPTION 'invalid_payload_path' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_listing_payload_path ON public.marketplace_listings;
CREATE TRIGGER trg_listing_payload_path
  BEFORE INSERT OR UPDATE OF payload_path, owner_id ON public.marketplace_listings
  FOR EACH ROW EXECUTE FUNCTION public._listing_payload_path_own();
