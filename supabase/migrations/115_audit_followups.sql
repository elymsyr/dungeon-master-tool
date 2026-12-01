-- ============================================================================
-- 115_audit_followups.sql
--   Güvenlik denetimi 2026-12'nin kalan SQL maddeleri.
--   1. shared-payloads: girişli herkes bütün payload'ları listeleyip
--      indirebiliyordu. 004 okumayı shared_items.is_public'e bağlamayı
--      varsayıyordu; o tablo yok. Artık yalnız sahibi ya da hâlâ yayında
--      olan bir listing'in payload'ı okunur. Admin'in Storage silmesi DELETE
--      politikasına takılıp sessizce boşa gidiyordu; admin artık silebilir.
--   2. Kopya indeksler (UNIQUE kısıtının indeksiyle aynı kolon).
--   3. auth.users silmesinde taranan, büyüyebilen tablolardaki FK'lere indeks.
--   4. world_turn_control okuma politikası auth.uid()'i satır başına
--      çağırıyordu (splinter 0003).
-- ============================================================================

-- ── 1. shared-payloads ─────────────────────────────────────────────────────
-- Payload yolu: {owner_id}/listings/{listing_id}.json.gz. marketplace_listings
-- herkese açık okunur, alt sorgu özyineleme yapmaz.
CREATE INDEX IF NOT EXISTS idx_ml_payload_path
  ON public.marketplace_listings (payload_path);

DROP POLICY IF EXISTS "shared-payloads authenticated read" ON storage.objects;
DROP POLICY IF EXISTS "shared-payloads read" ON storage.objects;
CREATE POLICY "shared-payloads read"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'shared-payloads'
    AND (
      (storage.foldername(name))[1] = (SELECT auth.uid())::text
      OR EXISTS (SELECT 1 FROM public.marketplace_listings l
                  WHERE l.payload_path = storage.objects.name)
      OR (SELECT public.is_admin())
    )
  );

DROP POLICY IF EXISTS "shared-payloads admin delete" ON storage.objects;
CREATE POLICY "shared-payloads admin delete"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'shared-payloads' AND (SELECT public.is_admin()));

-- ── 2. Kopya indeksler ─────────────────────────────────────────────────────
-- profiles_username_key (UNIQUE) ve uq_world_invites_world (UNIQUE) kalır.
DROP INDEX IF EXISTS public.idx_profiles_username;
DROP INDEX IF EXISTS public.idx_world_invites_world;

-- ── 3. FK indeksleri ───────────────────────────────────────────────────────
-- Hesap silinince ON DELETE CASCADE / SET NULL bu kolonları tarar.
CREATE INDEX IF NOT EXISTS idx_world_dice_rolls_user
  ON public.world_dice_rolls (user_id);
CREATE INDEX IF NOT EXISTS idx_notification_reads_user
  ON public.notification_reads (user_id);
CREATE INDEX IF NOT EXISTS idx_notification_dismissals_user
  ON public.notification_dismissals (user_id);
CREATE INDEX IF NOT EXISTS idx_entity_shares_shared_by
  ON public.entity_shares (shared_by);
CREATE INDEX IF NOT EXISTS idx_entity_shares_shared_with
  ON public.entity_shares (shared_with);
CREATE INDEX IF NOT EXISTS idx_messages_author
  ON public.messages (author_id);
CREATE INDEX IF NOT EXISTS idx_user_package_entities_owner
  ON public.user_package_entities (owner_id);

-- ── 4. world_turn_control ──────────────────────────────────────────────────
DROP POLICY IF EXISTS "WTurn: dm or owner read" ON public.world_turn_control;
CREATE POLICY "WTurn: dm or owner read"
  ON public.world_turn_control FOR SELECT
  USING (
    public.is_world_dm(world_id)
    OR (owner_id = (SELECT auth.uid()) AND public.is_world_member(world_id))
  );
