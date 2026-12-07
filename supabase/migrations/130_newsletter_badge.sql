-- ============================================================================
-- 130_newsletter_badge.sql
--   Yeni rozet 'herald' (source 'newsletter'): bültene uygulamadan, hesabıyla
--   abone olan kullanıcı. Abonelik silinince (çıkış, Resend'den çıkış
--   webhook'u, admin silmesi, hesap silme) rozet de gider.
--   Yalnız user_id'si dolu abonelik sayılır: web formu e-posta doğrulamıyor,
--   e-posta eşlemesi başkasının adresiyle rozet verdirirdi. Web'den abone olan
--   uygulamada "Abone ol"a basınca newsletter_subscribe_self satırı hesaba
--   bağlar (UPDATE OF user_id) ve rozet gelir.
-- İdempotent.
-- ============================================================================

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_tier_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_tier_check
  CHECK (tier IN ('member', 'mystery', 'ultra', 'stargazer', 'contributor', 'pathfinder', 'herald'));

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_source_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_source_check
  CHECK (source IN ('manual', 'patreon', 'github', 'newsletter'));

-- Kullanıcının bülten durumunu rozetine yansıtır. Elle verilen 'herald'e dokunmaz.
CREATE OR REPLACE FUNCTION public.newsletter_badge_apply(p_user UUID)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  -- shortcut: profili olmayan hesap atlanır; profil oluşunca trg_newsletter_badge_profile uygular.
  IF p_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = p_user) THEN
    RETURN;
  END IF;
  IF EXISTS (SELECT 1 FROM newsletter_subscribers WHERE user_id = p_user) THEN
    INSERT INTO supporter_badges (user_id, tier, source)
    VALUES (p_user, 'herald', 'newsletter')
    ON CONFLICT (user_id, tier) DO NOTHING;
  ELSE
    DELETE FROM supporter_badges
     WHERE user_id = p_user AND tier = 'herald' AND source = 'newsletter';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.newsletter_badge_changed()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM newsletter_badge_apply(OLD.user_id);
    RETURN NULL;
  END IF;
  PERFORM newsletter_badge_apply(NEW.user_id);
  IF TG_OP = 'UPDATE' AND OLD.user_id IS DISTINCT FROM NEW.user_id THEN
    PERFORM newsletter_badge_apply(OLD.user_id);
  END IF;
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_newsletter_badge ON public.newsletter_subscribers;
CREATE TRIGGER trg_newsletter_badge
  AFTER INSERT OR DELETE OR UPDATE OF user_id ON public.newsletter_subscribers
  FOR EACH ROW EXECUTE FUNCTION public.newsletter_badge_changed();

CREATE OR REPLACE FUNCTION public.newsletter_badge_profile_created()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM newsletter_badge_apply(NEW.user_id);
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_newsletter_badge_profile ON public.profiles;
CREATE TRIGGER trg_newsletter_badge_profile
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.newsletter_badge_profile_created();

REVOKE ALL ON FUNCTION public.newsletter_badge_apply(UUID)          FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.newsletter_badge_changed()            FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.newsletter_badge_profile_created()    FROM PUBLIC, anon, authenticated;

-- Mevcut uygulama aboneleri.
SELECT public.newsletter_badge_apply(s.user_id)
  FROM public.newsletter_subscribers s
 WHERE s.user_id IS NOT NULL;

NOTIFY pgrst, 'reload schema';
