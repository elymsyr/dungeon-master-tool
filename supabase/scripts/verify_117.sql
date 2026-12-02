-- ============================================================================
-- verify_117.sql — bülten senkronu (117) self-check. Hiçbir kalıcı
-- değişiklik yapmaz.
-- ============================================================================
-- Kullanım: Supabase Dashboard > SQL Editor > yapıştır > Run.
-- Sonunda ROLLBACK var; başarılıysa "117 OK" notice'i döner. ROLLBACK
-- pg_net kuyruğunu da geri alır, Resend'e istek gitmez.
--
-- Kapsam:
--   1. url_path_encode '/', '?', '#', '%' ve UTF-8'i kaçırıyor.
--   2. Hesap silinince aynı e-postanın user_id'siz (web) aboneliği gidiyor.
--   3. Abone ekleme/silme senkron trigger'ı yüzünden hata vermiyor.
-- ============================================================================

BEGIN;

DO $$
DECLARE
  v_u UUID := gen_random_uuid();
BEGIN
  ASSERT public.url_path_encode('x/../../d?#%@a.b') = 'x%2F..%2F..%2Fd%3F%23%25@a.b',
    '1.1 yol karakterleri kaçmıyor';
  ASSERT public.url_path_encode('ö.a+b_c-d~@a.b') = '%C3%B6.a+b_c-d~@a.b',
    '1.2 UTF-8 / güvenli karakterler yanlış';

  INSERT INTO auth.users (id, aud, role, email)
    VALUES (v_u, 'authenticated', 'authenticated', 'Verify117@Example.com');
  INSERT INTO public.newsletter_subscribers (email, source)
    VALUES ('verify117@example.com', 'web');
  DELETE FROM auth.users WHERE id = v_u;
  ASSERT NOT EXISTS (SELECT 1 FROM public.newsletter_subscribers
                     WHERE email = 'verify117@example.com'),
    '2.1 hesap silinince web aboneliği kaldı';

  INSERT INTO public.newsletter_subscribers (email, source)
    VALUES ('verify117b@example.com', 'web');
  DELETE FROM public.newsletter_subscribers WHERE email = 'verify117b@example.com';

  RAISE NOTICE '117 OK';
END $$;

ROLLBACK;
