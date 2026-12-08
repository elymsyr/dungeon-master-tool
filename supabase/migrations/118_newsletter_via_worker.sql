-- ============================================================================
-- 118_newsletter_via_worker.sql
--   Resend anahtarı veritabanından çıkıyor. 117'de trigger Resend'i Vault'taki
--   "Full access" anahtarla doğrudan çağırıyordu: SQL okuyabilen biri (ya da
--   pg_net'in istek kuyruğu) o anahtarla domain adına mail atabilirdi.
--   Artık trigger worker'ın /newsletter/sync ucunu dar bir token'la çağırır;
--   anahtar yalnız worker secret'ında. Token sızsa bile yapılabilecek tek şey
--   bir adresi listeye ekleyip çıkarmak. (104'teki SWEEP_TOKEN deseni.)
--   Ters yön (Resend'de abonelikten çıkış → satır silinir) worker'ın
--   /newsletter/webhook ucunda; DB tarafında değişiklik istemiyor.
--
-- Kurulum (bir kez):
--   openssl rand -hex 32                       -- aynı değer iki yere
--   npx wrangler secret put NEWSLETTER_TOKEN
--   SELECT vault.create_secret('<aynı hex>', 'dmt_newsletter_token');
--   (dmt_worker_url 104'ten zaten var.)
--   Eski anahtarı sil:
--   DELETE FROM vault.secrets WHERE name IN ('resend_api_key', 'resend_segment_id');
-- Secret yoksa trigger sessizce atlar; abonelik yine çalışır.
-- İdempotent.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.sync_newsletter_resend()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_url   TEXT;
  v_token TEXT;
BEGIN
  IF to_regnamespace('net') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT decrypted_secret INTO v_url
    FROM vault.decrypted_secrets WHERE name = 'dmt_worker_url';
  SELECT decrypted_secret INTO v_token
    FROM vault.decrypted_secrets WHERE name = 'dmt_newsletter_token';
  IF v_url IS NULL OR v_token IS NULL THEN
    RETURN NULL;
  END IF;

  -- En iyi çaba: worker'a ulaşılamasa da abonelik / çıkış / hesap silme
  -- bloklanmasın. Yanıtlar net._http_response'ta.
  BEGIN
    PERFORM net.http_post(
      url     := rtrim(v_url, '/') || '/newsletter/sync',
      body    := jsonb_build_object(
                   'op',    CASE WHEN TG_OP = 'INSERT' THEN 'add' ELSE 'remove' END,
                   'email', CASE WHEN TG_OP = 'INSERT' THEN NEW.email ELSE OLD.email END),
      headers := jsonb_build_object('Authorization', 'Bearer ' || v_token,
                                    'Content-Type', 'application/json'));
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'newsletter sync skipped: %', SQLERRM;
  END;
  RETURN NULL;
END $$;

-- E-posta artık URL yoluna burada girmiyor (worker kodluyor).
DROP FUNCTION IF EXISTS public.url_path_encode(TEXT);

REVOKE ALL ON FUNCTION public.sync_newsletter_resend() FROM PUBLIC, anon, authenticated;
