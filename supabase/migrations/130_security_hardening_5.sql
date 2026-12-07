-- ============================================================================
-- 130_security_hardening_5.sql
--   Güvenlik denetimi 2026-12, RAPOR-4 #1'in kalanı.
--   Dünya id'si istemcinin seçtiği bir metin ve bulutta yoksa herkes onunla
--   dünya açabiliyordu. "Make Offline" id'yi boşa çıkarıyor; id'yi bilen biri
--   (eski bir oyuncu, Realtime DELETE'ini dinleyen) aynı id ile dünya açıp
--   asıl DM'i davet koduyla "oyuncu" yapabiliyordu. DM'in istemcisi yerel
--   dünyasını o zaman oyuncu dünyası sayıyordu: paylaşılmamış kartlar
--   silinir, üyelik düşünce dünya tamamen silinirdi. id'yi alan kişi DM'in
--   dünyayı yeniden online'a almasını da kalıcı olarak engelliyordu.
--
--   Bir dünya id'si onu buluta ilk çıkaran hesabındır: world_id_claims.
--   Kayıt dünya silinince (offline) durur; yalnız sahibi hesabını silince
--   düşer. Bu migration'dan önce offline'a alınmış dünyaların id'leri
--   bilinmiyor; onları istemci korur (oyuncu rolü yalnız oyuncu olarak
--   kurulmuş yerel dünyaya uygulanır).
--   İstemci değişikliği gerekmez; eski istemciler aynen çalışır.
--   İdempotent.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.world_id_claims (
  world_id   TEXT PRIMARY KEY,
  owner_id   UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  claimed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Hesap silmede CASCADE taraması için.
CREATE INDEX IF NOT EXISTS idx_world_id_claims_owner
  ON public.world_id_claims (owner_id);

-- İstemciye kapalı: politika yok, izin yok. Yalnız trigger yazar.
ALTER TABLE public.world_id_claims ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.world_id_claims FROM PUBLIC, anon, authenticated;

INSERT INTO public.world_id_claims (world_id, owner_id)
SELECT id, owner_id FROM public.worlds
ON CONFLICT (world_id) DO NOTHING;

-- Doğrudan INSERT ("Worlds: owner insert") ve publish_world aynı kapıdan
-- geçer. Aynı yeni id'yi iki hesap aynı anda açarsa ikinci INSERT birincinin
-- kayıt satırını bekler, sonra reddedilir.
CREATE OR REPLACE FUNCTION public.tg_world_id_claim()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.world_id_claims (world_id, owner_id)
  VALUES (NEW.id, NEW.owner_id)
  ON CONFLICT (world_id) DO NOTHING;
  IF NOT EXISTS (SELECT 1 FROM public.world_id_claims
                  WHERE world_id = NEW.id AND owner_id = NEW.owner_id) THEN
    RAISE EXCEPTION 'world id belongs to another account'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_world_id_claim ON public.worlds;
CREATE TRIGGER trg_world_id_claim
  BEFORE INSERT ON public.worlds
  FOR EACH ROW EXECUTE FUNCTION public.tg_world_id_claim();

REVOKE ALL ON FUNCTION public.tg_world_id_claim() FROM PUBLIC, anon, authenticated;

NOTIFY pgrst, 'reload schema';
