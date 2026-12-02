-- ============================================================================
-- 117_newsletter_sync.sql
--   1) Bülten aboneleri Resend'e kendiliğinden gider (104'teki pg_net +
--      Vault deseni): satır eklenince POST /contacts, silinince (kullanıcı
--      çıkışı, admin silmesi, hesap silme) DELETE /contacts/{email}.
--   2) Hesap silinince aynı e-postanın web formundan gelen aboneliği de
--      silinir (user_id'siz satırları CASCADE yakalamıyor).
--
-- Kurulum (bir kez, SQL Editor). Contacts için "Full access" API key
-- gerekir; Supabase SMTP'deki "Sending access" key yetmez:
--   SELECT vault.create_secret('re_...', 'resend_api_key');
--   SELECT vault.create_secret('<segment id>', 'resend_segment_id');  -- opsiyonel
-- Secret yoksa trigger sessizce atlar; abonelik yine çalışır.
--
-- shortcut: Resend'deki abonelikten çık linki bu tabloya geri yazmıyor
-- (kişi Resend'de "unsubscribed" olur, bize abone görünür). Gerekirse
-- Resend webhook'u (contact.updated) → satırı silen bir uç.
-- İdempotent.
-- ============================================================================

-- E-posta URL yoluna giriyor: '/', '?', '#' kaçırılmazsa istek başka bir
-- Resend uç noktasına gider (ör. 'x/../../domains/<id>?@a.b').
CREATE OR REPLACE FUNCTION public.url_path_encode(p TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE STRICT
SET search_path = pg_catalog
AS $$
  SELECT coalesce(string_agg(
           CASE WHEN ch ~ '^[A-Za-z0-9._~@+-]$' THEN ch
                ELSE regexp_replace(upper(encode(convert_to(ch, 'UTF8'), 'hex')),
                                    '(..)', '%\1', 'g')
           END, '' ORDER BY i), '')
  FROM regexp_split_to_table(p, '') WITH ORDINALITY AS t(ch, i);
$$;

CREATE OR REPLACE FUNCTION public.sync_newsletter_resend()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_key     TEXT;
  v_segment TEXT;
  v_headers JSONB;
BEGIN
  IF to_regnamespace('net') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT decrypted_secret INTO v_key
    FROM vault.decrypted_secrets WHERE name = 'resend_api_key';
  IF v_key IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT decrypted_secret INTO v_segment
    FROM vault.decrypted_secrets WHERE name = 'resend_segment_id';
  v_headers := jsonb_build_object('Authorization', 'Bearer ' || v_key,
                                  'Content-Type', 'application/json');

  -- En iyi çaba: Resend'e ulaşılamasa da abonelik / çıkış / hesap silme
  -- bloklanmasın. Yanıtlar net._http_response'ta.
  BEGIN
    IF TG_OP = 'INSERT' THEN
      PERFORM net.http_post(
        url     := 'https://api.resend.com/contacts',
        body    := jsonb_build_object('email', NEW.email)
                   || CASE WHEN v_segment IS NULL THEN '{}'::jsonb
                      ELSE jsonb_build_object('segments',
                             jsonb_build_array(jsonb_build_object('id', v_segment)))
                      END,
        headers := v_headers);
    ELSE
      PERFORM net.http_delete(
        url     := 'https://api.resend.com/contacts/' || public.url_path_encode(OLD.email),
        headers := v_headers);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'newsletter resend sync skipped: %', SQLERRM;
  END;
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_newsletter_resend ON public.newsletter_subscribers;
CREATE TRIGGER trg_newsletter_resend
  AFTER INSERT OR DELETE ON public.newsletter_subscribers
  FOR EACH ROW EXECUTE FUNCTION public.sync_newsletter_resend();

CREATE OR REPLACE FUNCTION public.newsletter_forget_deleted_user()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  DELETE FROM public.newsletter_subscribers WHERE email = lower(OLD.email);
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_newsletter_forget_deleted_user ON auth.users;
CREATE TRIGGER trg_newsletter_forget_deleted_user
  AFTER DELETE ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.newsletter_forget_deleted_user();

REVOKE ALL ON FUNCTION public.url_path_encode(TEXT)             FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_newsletter_resend()          FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.newsletter_forget_deleted_user()  FROM PUBLIC, anon, authenticated;
