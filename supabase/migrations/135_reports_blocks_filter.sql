-- ============================================================================
-- 135_reports_blocks_filter.sql
--   Kullanıcı içeriği kuralları (Apple 1.2): şikâyet, engelleme, süzgeç.
--   - content_reports: yalnız RPC'lerden yazılır/okunur; admin panelinden görülür.
--   - user_blocks: engelleyen, engellediğinin gönderi/ilan/listing/mesajını
--     görmez; engellenen ona mesaj atamaz, takip edemez, başvuramaz.
--   - moderation_terms: herkese açık metinlerde reddedilen kelimeler. Liste
--     veri olarak durur; sıkılığı değiştirmek için satır ekle/sil yeter.
--   Yalnız ekleme yapar; eski istemciler çalışmaya devam eder.
-- İdempotent.
-- ============================================================================

-- ── 1. Engelleme ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.user_blocks (
  blocker_id uuid NOT NULL DEFAULT auth.uid()
             REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked ON public.user_blocks (blocked_id);
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_blocks FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.user_blocks TO authenticated;

DROP POLICY IF EXISTS "own blocks" ON public.user_blocks;
CREATE POLICY "own blocks" ON public.user_blocks FOR ALL TO authenticated
  USING (blocker_id = (SELECT auth.uid()))
  WITH CHECK (blocker_id = (SELECT auth.uid()));

-- RLS içinde satır başına değil sorgu başına bir kez hesaplansın diye dizi.
CREATE OR REPLACE FUNCTION public.my_blocked_ids()
RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT COALESCE(array_agg(blocked_id), '{}'::uuid[])
    FROM user_blocks WHERE blocker_id = auth.uid();
$$;

-- İki yönden biri engellediyse true (yalnız çağıranın kendi ilişkisi için).
CREATE OR REPLACE FUNCTION public.is_blocked_with(p_other uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM user_blocks
     WHERE (blocker_id = auth.uid() AND blocked_id = p_other)
        OR (blocker_id = p_other AND blocked_id = auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION public.my_blocked_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_blocked_with(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_blocked_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_blocked_with(uuid) TO authenticated;

-- Engelleyince iki yöndeki takip düşer.
CREATE OR REPLACE FUNCTION public.tg_block_drops_follows()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  DELETE FROM follows
   WHERE (follower_id = NEW.blocker_id AND following_id = NEW.blocked_id)
      OR (follower_id = NEW.blocked_id AND following_id = NEW.blocker_id);
  RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_block_drops_follows
  AFTER INSERT ON public.user_blocks
  FOR EACH ROW EXECUTE FUNCTION public.tg_block_drops_follows();

-- Engellenen, engelleyeni konuşmaya ekleyemez (RPC'ler SECURITY DEFINER
-- olduğu için policy yetmez).
CREATE OR REPLACE FUNCTION public.tg_block_conversation_member()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM user_blocks
              WHERE blocker_id = NEW.user_id AND blocked_id = auth.uid()) THEN
    RAISE EXCEPTION 'blocked' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_block_conversation_member
  BEFORE INSERT ON public.conversation_members
  FOR EACH ROW EXECUTE FUNCTION public.tg_block_conversation_member();

-- RESTRICTIVE: mevcut policy'lere dokunmadan üstlerine AND'lenir. Yalnız
-- authenticated; anon'un engel listesi olmaz.
DROP POLICY IF EXISTS "blocked hidden" ON public.posts;
CREATE POLICY "blocked hidden" ON public.posts AS RESTRICTIVE
  FOR SELECT TO authenticated
  USING (NOT (author_id = ANY ((SELECT public.my_blocked_ids())::uuid[])));

DROP POLICY IF EXISTS "blocked hidden" ON public.marketplace_listings;
CREATE POLICY "blocked hidden" ON public.marketplace_listings AS RESTRICTIVE
  FOR SELECT TO authenticated
  USING (NOT (owner_id = ANY ((SELECT public.my_blocked_ids())::uuid[])));

DROP POLICY IF EXISTS "blocked hidden" ON public.game_listings;
CREATE POLICY "blocked hidden" ON public.game_listings AS RESTRICTIVE
  FOR SELECT TO authenticated
  USING (NOT (owner_id = ANY ((SELECT public.my_blocked_ids())::uuid[])));

DROP POLICY IF EXISTS "blocked hidden" ON public.game_listing_applications;
CREATE POLICY "blocked hidden" ON public.game_listing_applications AS RESTRICTIVE
  FOR SELECT TO authenticated
  USING (NOT (applicant_id = ANY ((SELECT public.my_blocked_ids())::uuid[])));

DROP POLICY IF EXISTS "blocked hidden" ON public.messages;
CREATE POLICY "blocked hidden" ON public.messages AS RESTRICTIVE
  FOR SELECT TO authenticated
  USING (NOT (author_id = ANY ((SELECT public.my_blocked_ids())::uuid[])));

-- Birebir konuşmada engel varsa mesaj gitmez (grupta yalnız görünmez).
DROP POLICY IF EXISTS "blocked dm" ON public.messages;
CREATE POLICY "blocked dm" ON public.messages AS RESTRICTIVE
  FOR INSERT TO authenticated
  WITH CHECK (NOT EXISTS (
    SELECT 1 FROM public.conversations c
      JOIN public.conversation_members m ON m.conversation_id = c.id
     WHERE c.id = messages.conversation_id
       AND NOT c.is_group
       AND m.user_id <> (SELECT auth.uid())
       AND public.is_blocked_with(m.user_id)
  ));

DROP POLICY IF EXISTS "blocked follow" ON public.follows;
CREATE POLICY "blocked follow" ON public.follows AS RESTRICTIVE
  FOR INSERT TO authenticated
  WITH CHECK (NOT public.is_blocked_with(following_id));

DROP POLICY IF EXISTS "blocked apply" ON public.game_listing_applications;
CREATE POLICY "blocked apply" ON public.game_listing_applications AS RESTRICTIVE
  FOR INSERT TO authenticated
  WITH CHECK (NOT EXISTS (
    SELECT 1 FROM public.game_listings g
     WHERE g.id = listing_id AND public.is_blocked_with(g.owner_id)
  ));

-- SECURITY DEFINER okuma yolları RLS'i atlar; engel orada da uygulanır.
CREATE OR REPLACE FUNCTION public.get_total_unread_count()
RETURNS BIGINT
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COUNT(m.id)::BIGINT
    FROM public.conversation_members cm
    JOIN public.messages m
      ON m.conversation_id = cm.conversation_id
     AND m.created_at > cm.last_read_at
     AND m.author_id <> auth.uid()
     AND NOT (m.author_id = ANY (public.my_blocked_ids()))
   WHERE cm.user_id = auth.uid();
$$;

-- ── 2. Şikâyet ──────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.content_reports (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id    uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  target_type    text NOT NULL
                 CHECK (target_type IN ('listing','post','game_listing','message','profile')),
  target_id      uuid NOT NULL,
  target_user_id uuid REFERENCES public.profiles(user_id) ON DELETE SET NULL,
  reason         text NOT NULL
                 CHECK (reason IN ('sexual','hate','violence','spam','copyright','other')),
  details        text CHECK (length(details) <= 1000),
  -- `report-attachments` bucket'ındaki yollar ({reporter}/{dosya}).
  attachments    text[] NOT NULL DEFAULT '{}'
                 CHECK (cardinality(attachments) <= 3),
  -- Şikâyet anındaki metin: içerik sonradan silinse de incelenebilsin.
  snapshot       jsonb NOT NULL DEFAULT '{}'::jsonb,
  status         text NOT NULL DEFAULT 'open'
                 CHECK (status IN ('open','resolved','dismissed')),
  created_at     timestamptz NOT NULL DEFAULT now(),
  resolved_at    timestamptz,
  resolved_by    uuid
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_content_reports_open
  ON public.content_reports (reporter_id, target_type, target_id) WHERE status = 'open';
CREATE INDEX IF NOT EXISTS idx_content_reports_status
  ON public.content_reports (status, created_at DESC);
ALTER TABLE public.content_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.content_reports FROM PUBLIC, anon, authenticated;

-- Şikâyete eklenen ekran görüntüsü / fotoğraf. Özel bucket: yükleyen yalnız
-- kendi klasörüne yazar, görebilen yalnız kendisi ve admin.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('report-attachments', 'report-attachments', false, 5242880,
        ARRAY['image/png','image/jpeg','image/webp'])
ON CONFLICT (id) DO UPDATE
  SET public = EXCLUDED.public,
      file_size_limit = EXCLUDED.file_size_limit,
      allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Günlük yükleme tavanı (30 şikâyet × 3 dosya).
CREATE OR REPLACE FUNCTION public.report_uploads_left()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT count(*) < 90 FROM storage.objects
   WHERE bucket_id = 'report-attachments'
     AND (storage.foldername(name))[1] = auth.uid()::text
     AND created_at > now() - interval '24 hours';
$$;

DROP POLICY IF EXISTS "report-attachments own insert" ON storage.objects;
CREATE POLICY "report-attachments own insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'report-attachments'
              AND (storage.foldername(name))[1] = auth.uid()::text
              AND public.report_uploads_left());

DROP POLICY IF EXISTS "report-attachments read" ON storage.objects;
CREATE POLICY "report-attachments read"
  ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'report-attachments'
         AND ((storage.foldername(name))[1] = auth.uid()::text OR public.is_admin()));

-- Hesap silme kendi klasörünü boşaltır.
DROP POLICY IF EXISTS "report-attachments delete" ON storage.objects;
CREATE POLICY "report-attachments delete"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'report-attachments'
         AND ((storage.foldername(name))[1] = auth.uid()::text OR public.is_admin()));

-- p_owner / p_title yalnız mağazadan silinmiş bir listing için: indirilen
-- kopya sahibini hatırlıyor, şikâyet yine yapılabiliyor.
CREATE OR REPLACE FUNCTION public.report_content(
  p_type    text,
  p_target  uuid,
  p_reason  text,
  p_details text DEFAULT NULL,
  p_owner   uuid DEFAULT NULL,
  p_title   text DEFAULT NULL,
  p_attachments text[] DEFAULT '{}'
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid   uuid := auth.uid();
  v_owner uuid;
  v_snap  jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not authenticated' USING ERRCODE = '42501';
  END IF;
  IF (SELECT count(*) FROM content_reports
       WHERE reporter_id = v_uid AND created_at > now() - interval '24 hours') >= 30 THEN
    RAISE EXCEPTION 'report_rate_limit';
  END IF;

  IF p_type = 'listing' THEN
    SELECT owner_id, jsonb_build_object('title', title, 'body', description,
                                        'item_type', item_type)
      INTO v_owner, v_snap FROM marketplace_listings WHERE id = p_target;
    IF v_owner IS NULL THEN
      SELECT user_id, jsonb_build_object('title', left(p_title, 200), 'deleted', true)
        INTO v_owner, v_snap FROM profiles WHERE user_id = p_owner;
    END IF;
  ELSIF p_type = 'post' THEN
    SELECT author_id, jsonb_build_object('body', body, 'image_url', image_url)
      INTO v_owner, v_snap FROM posts WHERE id = p_target;
  ELSIF p_type = 'game_listing' THEN
    SELECT owner_id, jsonb_build_object('title', title, 'body', description)
      INTO v_owner, v_snap FROM game_listings WHERE id = p_target;
  ELSIF p_type = 'message' THEN
    SELECT m.author_id, jsonb_build_object('body', m.body)
      INTO v_owner, v_snap FROM messages m
     WHERE m.id = p_target
       AND EXISTS (SELECT 1 FROM conversation_members c
                    WHERE c.conversation_id = m.conversation_id AND c.user_id = v_uid);
  ELSIF p_type = 'profile' THEN
    SELECT user_id, jsonb_build_object('title', username, 'body', bio,
                                       'image_url', avatar_url)
      INTO v_owner, v_snap FROM profiles WHERE user_id = p_target;
  END IF;

  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'target not found';
  END IF;
  IF v_owner = v_uid THEN
    RAISE EXCEPTION 'cannot report own content';
  END IF;

  IF EXISTS (SELECT 1 FROM unnest(p_attachments) a
              WHERE a IS NULL OR split_part(a, '/', 1) <> v_uid::text) THEN
    RAISE EXCEPTION 'bad attachment';
  END IF;

  -- Aynı hedefe ikinci şikâyet açık kaydı tamamlar (sonradan eklenen SS).
  INSERT INTO content_reports AS r
    (reporter_id, target_type, target_id, target_user_id, reason, details,
     attachments, snapshot)
  VALUES
    (v_uid, p_type, p_target, v_owner, p_reason, left(NULLIF(trim(p_details), ''), 1000),
     COALESCE(p_attachments, '{}'), v_snap)
  ON CONFLICT (reporter_id, target_type, target_id) WHERE status = 'open'
  DO UPDATE SET
    reason = EXCLUDED.reason,
    details = COALESCE(EXCLUDED.details, r.details),
    attachments = CASE WHEN cardinality(EXCLUDED.attachments) > 0
                       THEN EXCLUDED.attachments ELSE r.attachments END;
END $$;

-- listing: "yalnız link" satırları policy'de admin'e kapalı, o yüzden satır
-- burada veriliyor (panel önizlemesi için).
CREATE OR REPLACE FUNCTION public.admin_list_reports(p_status text DEFAULT 'open')
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required' USING ERRCODE = '42501';
  END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(t.obj ORDER BY t.created_at DESC)
      FROM (
        SELECT r.created_at,
               to_jsonb(r) || jsonb_build_object(
                 'reporter_name', rp.username,
                 'target_name', tp.username,
                 'listing', (SELECT to_jsonb(l) || jsonb_build_object(
                                      'profiles', jsonb_build_object('username', tp.username))
                               FROM marketplace_listings l
                              WHERE r.target_type = 'listing' AND l.id = r.target_id)
               ) AS obj
          FROM content_reports r
          LEFT JOIN profiles rp ON rp.user_id = r.reporter_id
          LEFT JOIN profiles tp ON tp.user_id = r.target_user_id
         WHERE p_status IS NULL OR r.status = p_status
         ORDER BY r.created_at DESC
         LIMIT 200
      ) t
  ), '[]'::jsonb);
END $$;

-- Aynı hedefin bütün açık şikâyetlerini birlikte kapatır.
CREATE OR REPLACE FUNCTION public.admin_resolve_report(p_id uuid, p_status text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_row content_reports;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admin required' USING ERRCODE = '42501';
  END IF;
  IF p_status NOT IN ('resolved', 'dismissed') THEN
    RAISE EXCEPTION 'bad status';
  END IF;
  SELECT * INTO v_row FROM content_reports WHERE id = p_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  UPDATE content_reports
     SET status = p_status, resolved_at = now(), resolved_by = auth.uid()
   WHERE target_type = v_row.target_type AND target_id = v_row.target_id
     AND status = 'open';
  INSERT INTO admin_audit_log (admin_id, action, target_user_id, target_entity_id)
  VALUES (auth.uid(), 'report_' || p_status, v_row.target_user_id, v_row.target_id::text);
END $$;

REVOKE ALL ON FUNCTION public.report_content(text, uuid, text, text, uuid, text, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_list_reports(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_resolve_report(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.report_content(text, uuid, text, text, uuid, text, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_reports(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_resolve_report(uuid, text) TO authenticated;

-- ── 3. Uygunsuz içerik süzgeci ──────────────────────────────────────────────
-- Yalnız herkese açık metinler. Özel mesajlar süzülmez (şikâyet + engel var).
-- Terimler küçük harf ve şçöüğ'siz yazılır; 'ı' korunur (yoksa "sık" gibi
-- masum kelimeler takılır). prefix = Türkçe ekler de yakalansın.

CREATE TABLE IF NOT EXISTS public.moderation_terms (
  term   text    PRIMARY KEY,
  prefix boolean NOT NULL DEFAULT false
);
ALTER TABLE public.moderation_terms ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.moderation_terms FROM PUBLIC, anon, authenticated;

INSERT INTO public.moderation_terms (term, prefix) VALUES
  ('fuck', true), ('motherfuck', true), ('cunt', false), ('cunts', false),
  ('nigger', true), ('nigga', true), ('faggot', true), ('retard', false),
  ('retarded', false), ('whore', false), ('whores', false), ('slut', false),
  ('sluts', false), ('porn', false), ('porno', true), ('pornography', false),
  ('hentai', false), ('blowjob', true), ('handjob', true), ('cumshot', true),
  ('deepthroat', true), ('creampie', true), ('gangbang', true),
  ('pedophil', true), ('childporn', true), ('lolicon', true), ('shotacon', true),
  ('amk', false), ('aq', false), ('amcık', true), ('amcik', true),
  ('amına koy', true), ('orospu', true), ('orosbu', true), ('siktir', true),
  ('sikeyim', true), ('sikerim', true), ('sikis', true), ('yarrak', true),
  ('gotveren', true), ('ibne', true), ('kahpe', true), ('pezevenk', true),
  ('gavat', true), ('kaltak', true), ('surtuk', true)
ON CONFLICT (term) DO NOTHING;

CREATE OR REPLACE FUNCTION public.is_objectionable(p_text text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM moderation_terms m
     WHERE translate(lower(translate(p_text, 'İŞÇÖÜĞ', 'işçöüğ')), 'şçöüğ', 'scoug')
           ~ ('\m' || m.term || CASE WHEN m.prefix THEN '' ELSE '\M' END)
  );
$$;
REVOKE ALL ON FUNCTION public.is_objectionable(text) FROM PUBLIC, anon, authenticated;

-- TG_ARGV: süzülecek kolonlar. UPDATE'te yalnız değişen kolona bakılır, eski
-- satırlar başka bir alanı güncellenirken takılmaz.
CREATE OR REPLACE FUNCTION public.tg_reject_objectionable()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_new jsonb := to_jsonb(NEW);
  v_old jsonb := CASE WHEN TG_OP = 'UPDATE' THEN to_jsonb(OLD) ELSE '{}'::jsonb END;
  v_col text;
BEGIN
  FOREACH v_col IN ARRAY TG_ARGV LOOP
    IF (v_new ->> v_col) IS DISTINCT FROM (v_old ->> v_col)
       AND public.is_objectionable(v_new ->> v_col) THEN
      RAISE EXCEPTION 'objectionable_content' USING ERRCODE = 'P0001', DETAIL = v_col;
    END IF;
  END LOOP;
  RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_filter_posts
  BEFORE INSERT OR UPDATE ON public.posts
  FOR EACH ROW EXECUTE FUNCTION public.tg_reject_objectionable('body');
CREATE OR REPLACE TRIGGER trg_filter_listings
  BEFORE INSERT OR UPDATE ON public.marketplace_listings
  FOR EACH ROW EXECUTE FUNCTION public.tg_reject_objectionable('title', 'description', 'tags', 'changelog');
CREATE OR REPLACE TRIGGER trg_filter_game_listings
  BEFORE INSERT OR UPDATE ON public.game_listings
  FOR EACH ROW EXECUTE FUNCTION public.tg_reject_objectionable('title', 'description', 'system', 'schedule', 'tags');
CREATE OR REPLACE TRIGGER trg_filter_applications
  BEFORE INSERT OR UPDATE ON public.game_listing_applications
  FOR EACH ROW EXECUTE FUNCTION public.tg_reject_objectionable('message');
CREATE OR REPLACE TRIGGER trg_filter_profiles
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.tg_reject_objectionable('username', 'display_name', 'bio');

NOTIFY pgrst, 'reload schema';
