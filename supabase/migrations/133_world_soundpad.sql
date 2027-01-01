-- ============================================================================
-- 133 — Ortak Soundpad: dünyanın ses listesi ve DM'de şu an çalan
-- ============================================================================
-- DM, Soundpad'indeki seslerden seçtiklerini dünyaya ekler; oyuncular o
-- listedeki sesleri indirir ve DM ne çalarsa kendi cihazlarında çalar. Dünya
-- başına TEK satır:
--
--   sounds   → paylaşım eylemi (dünyaya + ile eklenen sesler). Kendi sesleri
--              `dmt-content://` ref'i (bayt `world_media`'da), resmi paketler
--              yalnız paket id'si.
--   playback → tema / durum / yoğunluk / ortam sesleri / son efekt.
--
--   DM      → INSERT / UPDATE / DELETE
--   Oyuncu  → yalnız okur (postgres_changes + get_world_soundpad)
--
-- DM çökerse `playback` satırda takılı kalır: DM çalarken 20 sn'de bir
-- yeniden yazar, oyuncu 60 sn'den eski yayını çalmaz. Yaş sunucuda
-- hesaplanır (cihaz saatleri farklı olabilir).
--
-- İdempotent.
-- ============================================================================

-- ── A — Tablo ───────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.world_soundpad (
  world_id   TEXT PRIMARY KEY REFERENCES public.worlds(id) ON DELETE CASCADE,
  sounds     JSONB NOT NULL DEFAULT '[]'::jsonb,
  playback   JSONB NOT NULL DEFAULT '{}'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT chk_world_soundpad_size CHECK (
    pg_column_size(sounds) <= 262144 AND pg_column_size(playback) <= 8192
  )
);

-- `updated_at` istemciye bırakılmaz — yaş hesabı buna dayanıyor.
CREATE OR REPLACE FUNCTION public.touch_world_soundpad()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_touch_world_soundpad ON public.world_soundpad;
CREATE TRIGGER trg_touch_world_soundpad
  BEFORE INSERT OR UPDATE ON public.world_soundpad
  FOR EACH ROW EXECUTE FUNCTION public.touch_world_soundpad();

-- ── B — RLS ─────────────────────────────────────────────────────────────────

ALTER TABLE public.world_soundpad ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "WSound: member read" ON public.world_soundpad;
CREATE POLICY "WSound: member read"
  ON public.world_soundpad FOR SELECT
  USING (public.is_world_member(world_id));

DROP POLICY IF EXISTS "WSound: dm writes" ON public.world_soundpad;
CREATE POLICY "WSound: dm writes"
  ON public.world_soundpad FOR ALL
  USING (public.is_world_dm(world_id))
  WITH CHECK (public.is_world_dm(world_id));

GRANT SELECT, INSERT, UPDATE, DELETE ON public.world_soundpad TO authenticated;

-- ── C — Okuma: satır + yaşı ─────────────────────────────────────────────────
-- SECURITY INVOKER: RLS çağırana uygulanır.

CREATE OR REPLACE FUNCTION public.get_world_soundpad(p_world_id TEXT)
RETURNS TABLE (sounds JSONB, playback JSONB, age_seconds INT)
LANGUAGE sql STABLE
SET search_path = public
AS $$
  SELECT s.sounds, s.playback,
         GREATEST(0, EXTRACT(EPOCH FROM (now() - s.updated_at))::int)
    FROM public.world_soundpad s
   WHERE s.world_id = p_world_id;
$$;

REVOKE ALL ON FUNCTION public.get_world_soundpad(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_world_soundpad(TEXT) TO authenticated;

-- ── D — Realtime ────────────────────────────────────────────────────────────

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'world_soundpad'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.world_soundpad;
  END IF;
END $$;
