-- ============================================================================
-- 127_profiles_private.sql
--   Moderasyon (online_restricted*), son görülme (last_active_at), app_version
--   ve platform profiles'tan profiles_private'a taşınır. profiles herkese açık
--   profil olarak kalır; profiles_private'a client erişimi yok (RLS açık,
--   politika yok, grant yok) — yalnız SECURITY DEFINER RPC'ler okur/yazar.
--   Kolon izni yerine taşıma: eski istemciler profiles'ı select=* ile okur,
--   kolon izni onları kırardı; taşımada * yalnız açık kolonları döndürür.
--   Satır yalnız gerektiğinde açılır (heartbeat / kısıtlama); satırı olmayan
--   kullanıcı = kısıtlı değil, hiç görülmedi.
--   Kolonlar silinmeden önce backup.profiles_private_cols_127'e kopyalanır
--   (API'ye açık olmayan şema); doğrulandıktan sonra elle silinebilir.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.profiles_private (
  user_id                  UUID PRIMARY KEY REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  last_active_at           TIMESTAMPTZ,
  online_restricted        BOOLEAN NOT NULL DEFAULT false,
  online_restricted_reason TEXT,
  online_restricted_at     TIMESTAMPTZ,
  online_restricted_by     UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  app_version              TEXT,
  platform                 TEXT
);
ALTER TABLE public.profiles_private ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.profiles_private FROM anon, authenticated;

CREATE INDEX IF NOT EXISTS idx_profiles_private_last_active_at
  ON public.profiles_private (last_active_at DESC);
CREATE INDEX IF NOT EXISTS idx_profiles_private_online_restricted
  ON public.profiles_private (online_restricted) WHERE online_restricted;

-- Yedek + taşıma (yalnız eski kolonlar hâlâ varsa; tekrar çalıştırmak güvenli).
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
              WHERE table_schema = 'public' AND table_name = 'profiles'
                AND column_name = 'online_restricted') THEN
    CREATE SCHEMA IF NOT EXISTS backup;
    REVOKE ALL ON SCHEMA backup FROM PUBLIC, anon, authenticated;
    EXECUTE $q$
      CREATE TABLE IF NOT EXISTS backup.profiles_private_cols_127 AS
      SELECT user_id, last_active_at, online_restricted, online_restricted_reason,
             online_restricted_at, online_restricted_by, app_version, platform, now() AS backed_up_at
        FROM public.profiles
    $q$;
    EXECUTE $q$
      INSERT INTO public.profiles_private (user_id, last_active_at, online_restricted,
             online_restricted_reason, online_restricted_at, online_restricted_by, app_version, platform)
      SELECT user_id, last_active_at, online_restricted, online_restricted_reason,
             online_restricted_at, online_restricted_by, app_version, platform
        FROM public.profiles
       WHERE last_active_at IS NOT NULL OR online_restricted OR online_restricted_reason IS NOT NULL
          OR online_restricted_at IS NOT NULL OR online_restricted_by IS NOT NULL
          OR app_version IS NOT NULL OR platform IS NOT NULL
      ON CONFLICT (user_id) DO NOTHING
    $q$;
  END IF;
END $$;

-- ── RPC'ler (imza ve dönüş tipleri aynı; grant'ler korunur) ──

CREATE OR REPLACE FUNCTION public.user_heartbeat()
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_user UUID := auth.uid();
BEGIN
  IF v_user IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.profiles_private (user_id, last_active_at)
  SELECT v_user, now()
   WHERE EXISTS (SELECT 1 FROM public.profiles WHERE user_id = v_user)
  ON CONFLICT (user_id) DO UPDATE SET last_active_at = EXCLUDED.last_active_at;
END $$;

CREATE OR REPLACE FUNCTION public.user_heartbeat(p_app_version TEXT DEFAULT NULL, p_platform TEXT DEFAULT NULL)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_user UUID := auth.uid();
BEGIN
  IF v_user IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.profiles_private (user_id, last_active_at, app_version, platform)
  SELECT v_user, now(), NULLIF(p_app_version, ''), NULLIF(p_platform, '')
   WHERE EXISTS (SELECT 1 FROM public.profiles WHERE user_id = v_user)
  ON CONFLICT (user_id) DO UPDATE
    SET last_active_at = EXCLUDED.last_active_at,
        app_version    = COALESCE(EXCLUDED.app_version, profiles_private.app_version),
        platform       = COALESCE(EXCLUDED.platform,    profiles_private.platform);
END $$;

CREATE OR REPLACE FUNCTION public.is_online_restricted(p_user UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT COALESCE(
    (SELECT online_restricted FROM public.profiles_private WHERE user_id = p_user),
    false
  );
$$;

CREATE OR REPLACE FUNCTION public.am_i_online_restricted()
RETURNS TABLE(is_restricted BOOLEAN, reason TEXT, restricted_at TIMESTAMPTZ)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  RETURN QUERY
  SELECT pp.online_restricted, pp.online_restricted_reason, pp.online_restricted_at
    FROM public.profiles_private pp
   WHERE pp.user_id = auth.uid()
   LIMIT 1;

  IF NOT FOUND THEN
    RETURN QUERY SELECT false, NULL::TEXT, NULL::TIMESTAMPTZ;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.set_online_restriction(p_target UUID, p_restricted BOOLEAN, p_reason TEXT DEFAULT NULL)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  PERFORM public._assert_admin_rate_limit();

  IF EXISTS (SELECT 1 FROM public.app_admins WHERE user_id = p_target) THEN
    RAISE EXCEPTION 'cannot restrict an admin';
  END IF;

  IF p_restricted THEN
    INSERT INTO public.profiles_private (user_id, online_restricted, online_restricted_reason,
                                         online_restricted_at, online_restricted_by)
    SELECT p_target, true, NULLIF(p_reason, ''), now(), auth.uid()
     WHERE EXISTS (SELECT 1 FROM public.profiles WHERE user_id = p_target)
    ON CONFLICT (user_id) DO UPDATE
      SET online_restricted        = true,
          online_restricted_reason = EXCLUDED.online_restricted_reason,
          online_restricted_at     = EXCLUDED.online_restricted_at,
          online_restricted_by     = EXCLUDED.online_restricted_by;
  ELSE
    UPDATE public.profiles_private
       SET online_restricted        = false,
           online_restricted_reason = NULL,
           online_restricted_at     = NULL,
           online_restricted_by     = NULL
     WHERE user_id = p_target;
  END IF;

  INSERT INTO public.admin_audit_log (admin_id, action, target_user_id, reason)
  VALUES (
    auth.uid(),
    CASE WHEN p_restricted THEN 'online_restrict' ELSE 'online_unrestrict' END,
    p_target,
    NULLIF(p_reason, '')
  );
END $$;

CREATE OR REPLACE FUNCTION public.get_restricted_users()
RETURNS TABLE(user_id UUID, email TEXT, username TEXT, reason TEXT, restricted_at TIMESTAMPTZ)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  RETURN QUERY
  SELECT pp.user_id,
         u.email::TEXT,
         p.username,
         pp.online_restricted_reason,
         pp.online_restricted_at
    FROM public.profiles_private pp
    JOIN public.profiles p ON p.user_id = pp.user_id
    JOIN auth.users u      ON u.id = pp.user_id
   WHERE pp.online_restricted = true
   ORDER BY pp.online_restricted_at DESC;
END $$;

CREATE OR REPLACE FUNCTION public.ban_user(p_target UUID, p_reason TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  PERFORM public._assert_admin_rate_limit();

  IF EXISTS (SELECT 1 FROM public.app_admins WHERE user_id = p_target) THEN
    RAISE EXCEPTION 'cannot ban an admin';
  END IF;

  INSERT INTO public.banned_users (user_id, reason, banned_by)
  VALUES (p_target, NULLIF(p_reason, ''), auth.uid())
  ON CONFLICT (user_id) DO UPDATE
    SET reason    = EXCLUDED.reason,
        banned_at = now(),
        banned_by = EXCLUDED.banned_by;

  -- ── Cleanup: tüm online veri ──
  DELETE FROM public.community_assets          WHERE uploader_id  = p_target;
  DELETE FROM public.post_likes                WHERE user_id      = p_target;
  DELETE FROM public.posts                     WHERE author_id    = p_target;
  DELETE FROM public.follows                   WHERE follower_id  = p_target
                                                  OR following_id = p_target;
  DELETE FROM public.game_listing_applications WHERE applicant_id = p_target;
  DELETE FROM public.game_listings             WHERE owner_id     = p_target;
  DELETE FROM public.messages                  WHERE author_id    = p_target;
  DELETE FROM public.conversation_members      WHERE user_id      = p_target;
  DELETE FROM public.marketplace_listings      WHERE owner_id     = p_target;
  DELETE FROM public.bug_reports               WHERE user_id      = p_target;

  -- Profil kaydı korunur ama anonimleştirilir.
  UPDATE public.profiles
     SET display_name         = '[banned user]',
         bio                  = NULL,
         avatar_url           = NULL,
         hidden_from_discover = true
   WHERE user_id = p_target;
  UPDATE public.profiles_private
     SET online_restricted        = false,
         online_restricted_reason = NULL,
         online_restricted_at     = NULL,
         online_restricted_by     = NULL
   WHERE user_id = p_target;

  INSERT INTO public.admin_audit_log (admin_id, action, target_user_id, reason)
  VALUES (auth.uid(), 'ban', p_target, NULLIF(p_reason, ''));
END;
$$;

CREATE OR REPLACE FUNCTION public.get_all_users_summary()
RETURNS TABLE(user_id UUID, email TEXT, username TEXT, provider TEXT, created_at TIMESTAMPTZ,
              is_banned BOOLEAN, storage_bytes BIGINT, last_active_at TIMESTAMPTZ, app_version TEXT,
              platform TEXT, online_restricted BOOLEAN, online_restricted_reason TEXT)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  RETURN QUERY
  SELECT
    u.id AS user_id,
    u.email::TEXT,
    p.username,
    COALESCE(u.raw_app_meta_data->>'provider', 'email')::TEXT AS provider,
    u.created_at,
    EXISTS (SELECT 1 FROM public.banned_users bu WHERE bu.user_id = u.id)    AS is_banned,
    COALESCE(public.get_user_total_storage_used(u.id), 0)::BIGINT            AS storage_bytes,
    pp.last_active_at,
    pp.app_version,
    pp.platform,
    COALESCE(pp.online_restricted, false),
    pp.online_restricted_reason
  FROM auth.users u
  LEFT JOIN public.profiles p          ON p.user_id = u.id
  LEFT JOIN public.profiles_private pp ON pp.user_id = u.id
  ORDER BY u.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.search_users(p_query TEXT)
RETURNS TABLE(user_id UUID, email TEXT, username TEXT, provider TEXT, created_at TIMESTAMPTZ,
              is_banned BOOLEAN, storage_bytes BIGINT, last_active_at TIMESTAMPTZ, app_version TEXT,
              platform TEXT, online_restricted BOOLEAN, online_restricted_reason TEXT)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  q TEXT := '%' || lower(COALESCE(p_query, '')) || '%';
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  RETURN QUERY
  SELECT
    u.id AS user_id,
    u.email::TEXT,
    p.username,
    COALESCE(u.raw_app_meta_data->>'provider', 'email')::TEXT AS provider,
    u.created_at,
    EXISTS (SELECT 1 FROM public.banned_users bu WHERE bu.user_id = u.id)    AS is_banned,
    COALESCE(public.get_user_total_storage_used(u.id), 0)::BIGINT            AS storage_bytes,
    pp.last_active_at,
    pp.app_version,
    pp.platform,
    COALESCE(pp.online_restricted, false),
    pp.online_restricted_reason
  FROM auth.users u
  LEFT JOIN public.profiles p          ON p.user_id = u.id
  LEFT JOIN public.profiles_private pp ON pp.user_id = u.id
  WHERE lower(COALESCE(u.email, '')) LIKE q
     OR lower(COALESCE(p.username, '')) LIKE q
  ORDER BY u.created_at DESC
  LIMIT 200;
END;
$$;

-- ── Eski kolonlar (indeksler ve online_restricted_by FK'si onlarla gider) ──
ALTER TABLE public.profiles
  DROP COLUMN IF EXISTS last_active_at,
  DROP COLUMN IF EXISTS online_restricted,
  DROP COLUMN IF EXISTS online_restricted_reason,
  DROP COLUMN IF EXISTS online_restricted_at,
  DROP COLUMN IF EXISTS online_restricted_by,
  DROP COLUMN IF EXISTS app_version,
  DROP COLUMN IF EXISTS platform;

NOTIFY pgrst, 'reload schema';
