-- ============================================================================
-- verify_118.sql — bülten senkronu (117 + 118) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run.
-- Sonunda ROLLBACK var; başarılıysa "118 OK" notice'i döner. ROLLBACK
-- pg_net kuyruğunu da geri alır, worker'a istek gitmez.
--
-- Kapsam:
--   1. url_path_encode kalktı (118, kodlama worker'da).
--   2. Hesap silinince aynı e-postanın user_id'siz (web) aboneliği gidiyor.
--   3. Abone ekleme/silme senkron trigger'ı yüzünden hata vermiyor.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_u UUID := gen_random_uuid();
BEGIN
  ASSERT to_regprocedure('public.url_path_encode(text)') IS NULL,
    '1.1 url_path_encode hâlâ duruyor';

  INSERT INTO auth.users (id, aud, role, email)
    VALUES (v_u, 'authenticated', 'authenticated', 'Verify118@Example.com');
  INSERT INTO public.newsletter_subscribers (email, source)
    VALUES ('verify118@example.com', 'web');
  DELETE FROM auth.users WHERE id = v_u;
  ASSERT NOT EXISTS (SELECT 1 FROM public.newsletter_subscribers
                     WHERE email = 'verify118@example.com'),
    '2.1 hesap silinince web aboneliği kaldı';

  INSERT INTO public.newsletter_subscribers (email, source)
    VALUES ('verify118b@example.com', 'web');
  DELETE FROM public.newsletter_subscribers WHERE email = 'verify118b@example.com';

  RAISE NOTICE '118 OK';
END $$;

ROLLBACK;
