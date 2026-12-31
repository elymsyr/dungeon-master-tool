-- ============================================================================
-- 132_share_links.sql
--   Dünyayı (ya da paketi) linkle paylaşma: https://dungeon-master-tool.com/w/<code>
--   Marketplace snapshot'ları değişmez ve aralarında bağ yok (009), o yüzden
--   sabit link için ayrı satır: (sahip, tür, yerel kimlik) → güncel listing.
--   Yeniden yayınlayınca listing_id kayar, link aynı kalır. Listing silinirse
--   listing_id NULL olur ve link "artık paylaşılmıyor" der.
--   Tabloya istemci doğrudan dokunmaz; her şey iki RPC'den geçer.
-- İdempotent.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.share_links (
  code       text        PRIMARY KEY
             DEFAULT substr(replace(gen_random_uuid()::text, '-', ''), 1, 12),
  owner_id   uuid        NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  item_type  text        NOT NULL CHECK (item_type IN ('world','template','package','character')),
  local_id   text        NOT NULL CHECK (length(local_id) BETWEEN 1 AND 200),
  listing_id uuid        REFERENCES public.marketplace_listings(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (owner_id, item_type, local_id)
);
CREATE INDEX IF NOT EXISTS idx_share_links_listing ON public.share_links (listing_id);

ALTER TABLE public.share_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.share_links FROM PUBLIC, anon, authenticated;

-- p_create = false: yalnız var olan linki yeni listing'e taşır (yayın / silme
-- sonrası); link yoksa NULL döner.
CREATE OR REPLACE FUNCTION public.upsert_share_link(
  p_item_type  text,
  p_local_id   text,
  p_listing_id uuid,
  p_create     boolean DEFAULT true
) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid  uuid := auth.uid();
  v_code text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not authenticated' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM marketplace_listings
                  WHERE id = p_listing_id AND owner_id = v_uid
                    AND item_type = p_item_type) THEN
    RAISE EXCEPTION 'listing not found' USING ERRCODE = '42501';
  END IF;

  UPDATE share_links SET listing_id = p_listing_id
   WHERE owner_id = v_uid AND item_type = p_item_type AND local_id = p_local_id
  RETURNING code INTO v_code;

  IF v_code IS NULL AND p_create THEN
    INSERT INTO share_links (owner_id, item_type, local_id, listing_id)
    VALUES (v_uid, p_item_type, p_local_id, p_listing_id)
    ON CONFLICT (owner_id, item_type, local_id)
      DO UPDATE SET listing_id = EXCLUDED.listing_id
    RETURNING code INTO v_code;
  END IF;
  RETURN v_code;
END;
$$;

-- Link sayfası (Worker, anon) ve uygulama kodu listing'e çevirir. Dönen
-- alanlar marketplace_listings'te zaten herkese açık.
CREATE OR REPLACE FUNCTION public.resolve_share_link(p_code text)
RETURNS TABLE (
  listing_id      uuid,
  item_type       text,
  title           text,
  description     text,
  owner_username  text,
  content_rating  text,
  cover_image_b64 text
)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT l.id, l.item_type, l.title, l.description, p.username,
         l.content_rating, l.cover_image_b64
    FROM share_links s
    JOIN marketplace_listings l ON l.id = s.listing_id
    LEFT JOIN profiles p ON p.user_id = l.owner_id
   WHERE s.code = p_code
$$;

REVOKE ALL ON FUNCTION public.upsert_share_link(text, text, uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_share_link(text, text, uuid, boolean) TO authenticated;
REVOKE ALL ON FUNCTION public.resolve_share_link(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.resolve_share_link(text) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
