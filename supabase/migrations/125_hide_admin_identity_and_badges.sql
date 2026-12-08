-- ============================================================================
-- 125_hide_admin_identity_and_badges.sql
--   • Admin kimliği hiçbir tabloda okunmaz (yalnız is_admin() bool'u):
--     supporter_badges.granted_by ve notifications.admin_id kaldırılır. Kim
--     yaptı bilgisi zaten admin_audit_log'da. notifications realtime yayınında
--     olduğu için kolon izni yerine kolon silinir.
--   • Gizlenen rozet (shown = false) yalnız sahibine ve admin'e görünür.
--     anon is_admin()'i çalıştıramaz (113), o yüzden anon ayrı politikada.
--   • Ölü increment_shared_item_downloads (shared_items tablosu yok) silinir.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.admin_set_supporter_badge(
  p_target UUID,
  p_tier   TEXT,
  p_grant  BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required';
  END IF;

  IF p_grant THEN
    INSERT INTO public.supporter_badges (user_id, tier, source)
    VALUES (p_target, p_tier, 'manual')
    ON CONFLICT (user_id, tier) DO UPDATE
      SET granted_at = now(),
          source = 'manual';
  ELSE
    DELETE FROM public.supporter_badges WHERE user_id = p_target AND tier = p_tier;
  END IF;

  INSERT INTO public.admin_audit_log (admin_id, action, target_user_id, meta)
  VALUES (
    auth.uid(),
    CASE WHEN p_grant THEN 'badge_grant' ELSE 'badge_revoke' END,
    p_target,
    jsonb_build_object('tier', p_tier)
  );
END $$;

CREATE OR REPLACE FUNCTION public.admin_create_notification(
  p_title TEXT,
  p_blocks JSONB
)
RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_id UUID;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'forbidden' USING ERRCODE = '42501';
  END IF;
  IF p_title IS NULL OR length(btrim(p_title)) = 0 THEN
    RAISE EXCEPTION 'title required';
  END IF;

  INSERT INTO public.notifications (title, blocks)
  VALUES (btrim(p_title), COALESCE(p_blocks, '[]'::jsonb))
  RETURNING id INTO v_id;

  INSERT INTO public.admin_audit_log (admin_id, action, target_entity_id)
  VALUES (auth.uid(), 'notification_create', v_id::TEXT);

  RETURN v_id;
END $$;

ALTER TABLE public.supporter_badges DROP COLUMN IF EXISTS granted_by;
ALTER TABLE public.notifications    DROP COLUMN IF EXISTS admin_id;

DROP POLICY IF EXISTS "supporter_badges read"         ON public.supporter_badges;
DROP POLICY IF EXISTS "supporter_badges read shown"   ON public.supporter_badges;
DROP POLICY IF EXISTS "supporter_badges read signed"  ON public.supporter_badges;
CREATE POLICY "supporter_badges read shown"
  ON public.supporter_badges FOR SELECT TO anon
  USING (shown);
CREATE POLICY "supporter_badges read signed"
  ON public.supporter_badges FOR SELECT TO authenticated
  USING (shown OR user_id = (SELECT auth.uid()) OR (SELECT public.is_admin()));

DROP FUNCTION IF EXISTS public.increment_shared_item_downloads(UUID);

NOTIFY pgrst, 'reload schema';
