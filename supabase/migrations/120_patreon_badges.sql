-- ============================================================================
-- 120_patreon_badges.sql
--   Patreon rozetleri otomatik: worker'ın /patreon/webhook'u üyelik değişince
--   patreon_sync_member()'ı service_role ile çağırır.
--   • Yeni tier 'member': Free ve Base Supporter ($3) üyeler. $15 mystery,
--     $25 ultra aynen kalır.
--   • supporter_badges.source: 'manual' (admin verdi) | 'patreon'. Otomasyon
--     yalnız source='patreon' satırlara dokunur; elle verilmiş rozet ezilmez.
--   • patreon_memberships: Patreon tarafının son bilinen durumu, kullanıcı
--     hesabını henüz bağlamamış olsa da tutulur. Bağladığı anda auth.identities
--     trigger'ı rozeti uygular; bağlantıyı kaldırınca patreon rozeti silinir.
-- ============================================================================

ALTER TABLE public.supporter_badges
  ADD COLUMN IF NOT EXISTS source TEXT NOT NULL DEFAULT 'manual';

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_source_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_source_check CHECK (source IN ('manual', 'patreon'));

ALTER TABLE public.supporter_badges DROP CONSTRAINT IF EXISTS supporter_badges_tier_check;
ALTER TABLE public.supporter_badges
  ADD CONSTRAINT supporter_badges_tier_check CHECK (tier IN ('member', 'mystery', 'ultra'));

-- Client erişimi yok (RLS açık, policy yok); yalnız aşağıdaki fonksiyonlar yazar.
CREATE TABLE IF NOT EXISTS public.patreon_memberships (
  patreon_user_id TEXT PRIMARY KEY,
  tier            TEXT CHECK (tier IN ('member', 'mystery', 'ultra')),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.patreon_memberships ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.patreon_memberships FROM anon, authenticated;

-- Patreon kullanıcısının bilinen tier'ını bağlı DMT hesabına yansıtır.
CREATE OR REPLACE FUNCTION public.patreon_apply(p_patreon_user_id TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_user UUID;
  v_tier TEXT;
BEGIN
  SELECT i.user_id INTO v_user
    FROM auth.identities i
   WHERE i.provider = 'custom:patreon' AND i.provider_id = p_patreon_user_id
   LIMIT 1;
  -- shortcut: profili olmayan hesap (onboarding bitmemiş) atlanır; o kullanıcı
  -- bir sonraki webhook'ta ya da yeniden bağlayınca rozetini alır.
  IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM profiles WHERE user_id = v_user) THEN
    RETURN;
  END IF;

  SELECT tier INTO v_tier FROM patreon_memberships WHERE patreon_user_id = p_patreon_user_id;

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

-- Worker'ın tek giriş noktası. p_tier NULL → Patreon üyeliği yok.
CREATE OR REPLACE FUNCTION public.patreon_sync_member(p_patreon_user_id TEXT, p_tier TEXT)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  INSERT INTO patreon_memberships (patreon_user_id, tier)
  VALUES (p_patreon_user_id, p_tier)
  ON CONFLICT (patreon_user_id) DO UPDATE
    SET tier = EXCLUDED.tier, updated_at = now();
  PERFORM patreon_apply(p_patreon_user_id);
END $$;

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
  END IF;
  RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_patreon_identity_linked ON auth.identities;
CREATE TRIGGER trg_patreon_identity_linked
  AFTER INSERT ON auth.identities
  FOR EACH ROW WHEN (NEW.provider = 'custom:patreon')
  EXECUTE FUNCTION public.patreon_identity_changed();

DROP TRIGGER IF EXISTS trg_patreon_identity_unlinked ON auth.identities;
CREATE TRIGGER trg_patreon_identity_unlinked
  AFTER DELETE ON auth.identities
  FOR EACH ROW WHEN (OLD.provider = 'custom:patreon')
  EXECUTE FUNCTION public.patreon_identity_changed();

-- 119'un fonksiyonu; tek fark elle verilen rozetin source='manual' olması.
CREATE OR REPLACE FUNCTION public.admin_set_supporter_badge(
  p_target UUID,
  p_tier   TEXT
)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  IF p_tier IS NULL THEN
    DELETE FROM public.supporter_badges WHERE user_id = p_target;
  ELSE
    INSERT INTO public.supporter_badges (user_id, tier, granted_by, source)
    VALUES (p_target, p_tier, auth.uid(), 'manual')
    ON CONFLICT (user_id) DO UPDATE
      SET tier = EXCLUDED.tier,
          granted_at = now(),
          granted_by = EXCLUDED.granted_by,
          source = 'manual';
  END IF;

  INSERT INTO public.admin_audit_log (admin_id, action, target_user_id, meta)
  VALUES (
    auth.uid(),
    CASE WHEN p_tier IS NULL THEN 'badge_revoke' ELSE 'badge_grant' END,
    p_target,
    jsonb_build_object('tier', p_tier)
  );
END $$;

REVOKE ALL ON FUNCTION public.patreon_apply(TEXT)              FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.patreon_identity_changed()       FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.patreon_sync_member(TEXT, TEXT)  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.patreon_sync_member(TEXT, TEXT) TO service_role;

NOTIFY pgrst, 'reload schema';
