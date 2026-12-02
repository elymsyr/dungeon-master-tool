-- ============================================================================
-- 124_badge_visibility.sql
--   Kullanıcı sahip olduğu rozetlerden hangilerinin görüneceğini seçer.
--   • supporter_badges.shown: varsayılan true, yani yeni verilen rozet
--     (elle ya da otomasyonla) otomatik seçili gelir. Otomasyonlar satırı
--     silip yeniden eklediğinde de true başlar.
--   • set_my_badge_shown(tier, shown): yalnız kendi satırını günceller.
--     Tablo client'a hâlâ salt-okunur; tek yazma yolu bu RPC.
-- ============================================================================

ALTER TABLE public.supporter_badges
  ADD COLUMN IF NOT EXISTS shown BOOLEAN NOT NULL DEFAULT true;

CREATE OR REPLACE FUNCTION public.set_my_badge_shown(p_tier TEXT, p_shown BOOLEAN)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'auth required';
  END IF;
  UPDATE supporter_badges
     SET shown = COALESCE(p_shown, true)
   WHERE user_id = auth.uid() AND tier = p_tier;
END $$;

REVOKE ALL ON FUNCTION public.set_my_badge_shown(TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_my_badge_shown(TEXT, BOOLEAN) TO authenticated;

NOTIFY pgrst, 'reload schema';
