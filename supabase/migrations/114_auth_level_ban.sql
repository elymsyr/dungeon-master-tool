-- ============================================================================
-- 114_auth_level_ban.sql
--   Ban artık yalnız resmi uygulamanın içinde değil, Supabase Auth'ta da
--   işler. Önceden ban_user kişiyi banned_users'a yazıyordu ama bunu yalnız
--   istemcideki am_i_banned okuyordu; değiştirilmiş bir istemci ya da düz
--   REST çağrısı giriş yapıp yazmaya devam edebiliyordu.
--
--   banned_users'taki her değişiklik auth.users.banned_until'e yansır.
--   Auth banlı hesaba giriş ve token yenileme vermez; elde kalan access token
--   en geç süresi dolunca (varsayılan 1 saat) biter.
--   'infinity' değil 100 yıl: Auth (Go) sonsuz zaman damgasını okuyamaz.
--
--   Tetikleyici INVOKER: banned_users'a yalnız definer ban_user / unban_user
--   ve auth.users silmesinin cascade'i yazar; hepsi auth.users'a yazabilen
--   bir rolle çalışır. Bu migration hata verirse (postgres auth.users'a
--   yazamıyorsa) 113 etkilenmez; aynı işi Auth Admin API'nin `ban_duration`'ı
--   yapar.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.tg_banned_users_auth()
RETURNS TRIGGER
LANGUAGE plpgsql SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    UPDATE auth.users SET banned_until = NULL WHERE id = OLD.user_id;
  ELSE
    UPDATE auth.users SET banned_until = now() + interval '100 years'
     WHERE id = NEW.user_id;
  END IF;
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_banned_users_auth ON public.banned_users;
CREATE TRIGGER trg_banned_users_auth
  AFTER INSERT OR UPDATE OR DELETE ON public.banned_users
  FOR EACH ROW EXECUTE FUNCTION public.tg_banned_users_auth();

-- Zaten banlı olanlar.
UPDATE auth.users u
   SET banned_until = now() + interval '100 years'
  FROM public.banned_users b
 WHERE b.user_id = u.id;
