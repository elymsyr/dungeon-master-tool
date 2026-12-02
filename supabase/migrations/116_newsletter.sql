-- ============================================================================
-- 116_newsletter.sql
--   E-posta bülteni aboneleri. Web sitesinden (anon) ve uygulamadan
--   (oturum açık kullanıcı, hesabının e-postasıyla) abone olunur.
--   • Tabloya doğrudan erişim yok; her şey aşağıdaki RPC'lerden.
--   • subscribe_newsletter: anon dahil; aynı e-posta ikinci kez sessizce
--     yok sayılır (kayıtlı olup olmadığı dışarı sızmaz).
--   • *_self: oturum açık kullanıcı, auth.users'taki kendi e-postası.
--   • Admin: liste + silme, is_admin() ile.
--   • user_id yalnız uygulamadan abone olunca dolar; hesap silinince
--     abonelik de CASCADE ile gider.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.newsletter_subscribers (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email      TEXT NOT NULL UNIQUE
             CHECK (email = lower(email) AND length(email) <= 254
                    AND email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  user_id    UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  source     TEXT NOT NULL CHECK (source IN ('web', 'app')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.newsletter_subscribers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.newsletter_subscribers FROM anon, authenticated;

-- shortcut: bot koruması (Turnstile) ve double opt-in yok; ilk bülten
-- gönderilmeden önce eklenmeli.
CREATE OR REPLACE FUNCTION public.subscribe_newsletter(p_email TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_email TEXT := lower(btrim(coalesce(p_email, '')));
BEGIN
  IF length(v_email) > 254 OR v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN
    RAISE EXCEPTION 'invalid email';
  END IF;
  INSERT INTO public.newsletter_subscribers (email, source)
  VALUES (v_email, 'web')
  ON CONFLICT (email) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION public.newsletter_subscribe_self()
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_email TEXT;
BEGIN
  SELECT lower(email) INTO v_email FROM auth.users WHERE id = auth.uid();
  IF v_email IS NULL THEN
    RAISE EXCEPTION 'not signed in';
  END IF;
  INSERT INTO public.newsletter_subscribers (email, user_id, source)
  VALUES (v_email, auth.uid(), 'app')
  ON CONFLICT (email) DO UPDATE SET user_id = EXCLUDED.user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.newsletter_unsubscribe_self()
RETURNS VOID
LANGUAGE sql SECURITY DEFINER
SET search_path = public
AS $$
  DELETE FROM public.newsletter_subscribers
  WHERE user_id = auth.uid()
     OR email = (SELECT lower(email) FROM auth.users WHERE id = auth.uid());
$$;

CREATE OR REPLACE FUNCTION public.newsletter_status_self()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.newsletter_subscribers
    WHERE user_id = auth.uid()
       OR email = (SELECT lower(email) FROM auth.users WHERE id = auth.uid())
  );
$$;

CREATE OR REPLACE FUNCTION public.get_newsletter_subscribers()
RETURNS TABLE (id UUID, email TEXT, source TEXT, created_at TIMESTAMPTZ)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;
  RETURN QUERY
  SELECT s.id, s.email, s.source, s.created_at
  FROM public.newsletter_subscribers s
  ORDER BY s.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.remove_newsletter_subscriber(p_id UUID)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;
  DELETE FROM public.newsletter_subscribers WHERE id = p_id;
END;
$$;

REVOKE ALL ON FUNCTION public.subscribe_newsletter(TEXT)          FROM PUBLIC;
REVOKE ALL ON FUNCTION public.newsletter_subscribe_self()          FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.newsletter_unsubscribe_self()        FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.newsletter_status_self()             FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_newsletter_subscribers()         FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.remove_newsletter_subscriber(UUID)   FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.subscribe_newsletter(TEXT)        TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.newsletter_subscribe_self()       TO authenticated;
GRANT EXECUTE ON FUNCTION public.newsletter_unsubscribe_self()     TO authenticated;
GRANT EXECUTE ON FUNCTION public.newsletter_status_self()          TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_newsletter_subscribers()      TO authenticated;
GRANT EXECUTE ON FUNCTION public.remove_newsletter_subscriber(UUID) TO authenticated;

NOTIFY pgrst, 'reload schema';
