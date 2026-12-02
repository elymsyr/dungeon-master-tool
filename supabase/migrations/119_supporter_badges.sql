-- ============================================================================
-- 119_supporter_badges.sql
--   Patreon destekçi rozetleri. Şimdilik admin panelinden elle verilir.
--   • Tier: 'mystery' ($15) | 'ultra' ($25). Base Supporter ($3) rozet almaz.
--   • Kullanıcı başına tek satır; herkes okur (rozet profilde görünecek).
--   • Client yazamaz. Rozetler yalnızca admin_set_supporter_badge() RPC'si ile
--     verilir ya da alınır, her işlem admin_audit_log'a yazılır.
--   • profiles(user_id)'ye FK var, böylece PostgREST profiles → supporter_badges
--     gömmesini (embed) yapabilir.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.supporter_badges (
  user_id    UUID PRIMARY KEY REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  tier       TEXT NOT NULL CHECK (tier IN ('mystery', 'ultra')),
  granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  granted_by UUID REFERENCES auth.users(id) ON DELETE SET NULL
);

ALTER TABLE public.supporter_badges ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "supporter_badges read" ON public.supporter_badges;
CREATE POLICY "supporter_badges read"
  ON public.supporter_badges FOR SELECT
  USING (true);

GRANT SELECT ON public.supporter_badges TO anon, authenticated;

-- p_tier NULL → rozeti kaldırır.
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
    INSERT INTO public.supporter_badges (user_id, tier, granted_by)
    VALUES (p_target, p_tier, auth.uid())
    ON CONFLICT (user_id) DO UPDATE
      SET tier = EXCLUDED.tier,
          granted_at = now(),
          granted_by = EXCLUDED.granted_by;
  END IF;

  INSERT INTO public.admin_audit_log (admin_id, action, target_user_id, meta)
  VALUES (
    auth.uid(),
    CASE WHEN p_tier IS NULL THEN 'badge_revoke' ELSE 'badge_grant' END,
    p_target,
    jsonb_build_object('tier', p_tier)
  );
END $$;

REVOKE ALL ON FUNCTION public.admin_set_supporter_badge(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_supporter_badge(UUID, TEXT) TO authenticated;

NOTIFY pgrst, 'reload schema';
