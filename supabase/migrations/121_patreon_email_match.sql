-- ============================================================================
-- 121_patreon_email_match.sql
--   Patreon hesabını uygulamada bağlamamış üye, Patreon email'i DMT'deki
--   onaylı email'iyle aynıysa da rozetini alır. Bağlı identity önceliklidir.
--   • patreon_memberships.email (küçük harf). Worker/backfill gönderir; NULL
--     gelirse eskisi korunur (webhook payload'ında email olmayabilir).
--   • DMT'ye sonradan kaydolan üye: profil oluşunca rozet uygulanır.
--   Doğrulama gerekmez: başkasının email'iyle Patreon'a üye olmak ancak o
--   kişiye rozet kazandırır, kendine değil.
-- ============================================================================

ALTER TABLE public.patreon_memberships ADD COLUMN IF NOT EXISTS email TEXT;
CREATE INDEX IF NOT EXISTS patreon_memberships_email_idx ON public.patreon_memberships (email);

CREATE OR REPLACE FUNCTION public.patreon_apply(p_patreon_user_id TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user  UUID;
  v_tier  TEXT;
  v_email TEXT;
BEGIN
  SELECT tier, email INTO v_tier, v_email FROM patreon_memberships WHERE patreon_user_id = p_patreon_user_id;

  SELECT i.user_id INTO v_user
    FROM auth.identities i
   WHERE i.provider = 'custom:patreon' AND i.provider_id = p_patreon_user_id
   LIMIT 1;
  IF v_user IS NULL AND v_email IS NOT NULL THEN
    SELECT u.id INTO v_user
      FROM auth.users u
     WHERE lower(u.email) = v_email AND u.email_confirmed_at IS NOT NULL AND u.deleted_at IS NULL
     LIMIT 1;
  END IF;
  -- shortcut: profili olmayan hesap (onboarding bitmemiş) atlanır; profil oluşunca
  -- trg_patreon_profile_created uygular.
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = v_user) THEN
    RETURN;
  END IF;

  IF v_tier IS NULL THEN
    DELETE FROM supporter_badges WHERE user_id = v_user AND source = 'patreon';
  ELSE
    INSERT INTO supporter_badges (user_id, tier, source)
    VALUES (v_user, v_tier, 'patreon')
    ON CONFLICT (user_id) DO UPDATE
      SET tier = EXCLUDED.tier, granted_at = now()
      WHERE supporter_badges.source = 'patreon'
        AND supporter_badges.tier IS DISTINCT FROM EXCLUDED.tier;
  END IF;
END $$;

-- İmza değişiyor; eski 2 argümanlı sürüm PostgREST'te çakışmasın diye düşer.
-- p_email varsayılanı NULL olduğu için eski worker çağrısı da çalışır.
DROP FUNCTION IF EXISTS public.patreon_sync_member(TEXT, TEXT);
CREATE OR REPLACE FUNCTION public.patreon_sync_member(p_patreon_user_id TEXT, p_tier TEXT, p_email TEXT DEFAULT NULL)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  INSERT INTO patreon_memberships (patreon_user_id, tier, email)
  VALUES (p_patreon_user_id, p_tier, nullif(lower(trim(p_email)), ''))
  ON CONFLICT (patreon_user_id) DO UPDATE
    SET tier = EXCLUDED.tier,
        email = coalesce(EXCLUDED.email, patreon_memberships.email),
        updated_at = now();
  PERFORM patreon_apply(p_patreon_user_id);
END $$;

-- Unlink: patreon rozetini sil, sonra email eşleşmesi varsa yeniden uygula.
CREATE OR REPLACE FUNCTION public.patreon_identity_changed()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM patreon_apply(NEW.provider_id);
  ELSE
    DELETE FROM supporter_badges WHERE user_id = OLD.user_id AND source = 'patreon';
    PERFORM patreon_apply(OLD.provider_id);
  END IF;
  RETURN NULL;
END $$;

-- Profil (onboarding) oluşunca bağlı ya da email'i eşleşen üyelikleri uygula.
CREATE OR REPLACE FUNCTION public.patreon_profile_created()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  PERFORM patreon_apply(m.patreon_user_id)
     FROM patreon_memberships m
    WHERE m.patreon_user_id IN (
            SELECT i.provider_id FROM auth.identities i
             WHERE i.user_id = NEW.user_id AND i.provider = 'custom:patreon')
       OR m.email = (SELECT lower(u.email) FROM auth.users u
                      WHERE u.id = NEW.user_id AND u.email_confirmed_at IS NOT NULL);
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_patreon_profile_created ON public.profiles;
CREATE TRIGGER trg_patreon_profile_created
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.patreon_profile_created();

REVOKE ALL ON FUNCTION public.patreon_apply(TEXT)                     FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.patreon_identity_changed()              FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.patreon_profile_created()               FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.patreon_sync_member(TEXT, TEXT, TEXT)   FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.patreon_sync_member(TEXT, TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
