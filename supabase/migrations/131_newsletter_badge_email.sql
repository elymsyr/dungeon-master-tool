-- ============================================================================
-- 131_newsletter_badge_email.sql
--   Haberci rozeti e-postayla da eşleşir (Patreon/GitHub'daki gibi): web
--   formundan abone olan, DMT'de aynı adresle ONAYLI hesabı varsa rozet alır.
--   Rozet adresin sahibine gider, formu dolduran kişiye değil; başkasının
--   adresiyle abone olmak yalnız o kişiye rozet kazandırır.
--   shortcut: hesabın e-postası sonradan değişirse eski eşleşmenin rozeti
--   kalır; bir sonraki abonelik olayında düzelir.
-- İdempotent.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.newsletter_badge_apply(p_user UUID)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF p_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = p_user) THEN
    RETURN;
  END IF;
  IF EXISTS (SELECT 1 FROM newsletter_subscribers WHERE user_id = p_user)
     OR EXISTS (
       SELECT 1 FROM newsletter_subscribers s
         JOIN auth.users u ON lower(u.email) = s.email
        WHERE u.id = p_user AND u.email_confirmed_at IS NOT NULL AND u.deleted_at IS NULL) THEN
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
  IF TG_OP <> 'DELETE' THEN
    PERFORM newsletter_badge_apply(NEW.user_id);
    PERFORM newsletter_badge_apply(u.id) FROM auth.users u WHERE lower(u.email) = NEW.email;
  END IF;
  IF TG_OP <> 'INSERT' THEN
    PERFORM newsletter_badge_apply(OLD.user_id);
    PERFORM newsletter_badge_apply(u.id) FROM auth.users u WHERE lower(u.email) = OLD.email;
  END IF;
  RETURN NULL;
END $$;

REVOKE ALL ON FUNCTION public.newsletter_badge_apply(UUID)   FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.newsletter_badge_changed()     FROM PUBLIC, anon, authenticated;

-- Mevcut web aboneleri.
SELECT public.newsletter_badge_apply(u.id)
  FROM public.newsletter_subscribers s
  JOIN auth.users u ON lower(u.email) = s.email;

NOTIFY pgrst, 'reload schema';
