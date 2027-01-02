-- 0016_moderator_rls.sql
-- Moderator-only RLS for community moderation queue.
-- Adds moderators registry + is_moderator() helper, then allows authenticated
-- moderators to SELECT pending rows and UPDATE status on moderated tables.
-- Default deny remains for anon/authenticated non-moderators on base tables.
-- No service_role key in client. No PII. Idempotent.

BEGIN;

-- ---------------------------------------------------------------------------
-- A) Moderator registry (auth.users-linked). No public access.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.moderators (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'moderator' CHECK (role IN ('moderator', 'admin')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.moderators ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.moderators FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.moderators TO authenticated;

-- A moderator may read only their own moderator row (used by is_moderator()).
DROP POLICY IF EXISTS moderators_self_select ON public.moderators;
CREATE POLICY moderators_self_select ON public.moderators
FOR SELECT TO authenticated
USING (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- B) Helper: is_moderator() (SECURITY DEFINER, locked search_path).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_moderator()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.moderators m
    WHERE m.user_id = auth.uid()
  );
$$;

REVOKE EXECUTE ON FUNCTION public.is_moderator() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_moderator() TO authenticated;

-- ---------------------------------------------------------------------------
-- C) Moderator status-only guard (defense-in-depth; RLS gates who can update).
--    Allows status transitions needed by moderation queue; blocks other column edits.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enforce_moderator_status_only_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF public.is_moderator() THEN
    IF NEW.status NOT IN ('pending_review', 'approved', 'rejected', 'hidden') THEN
      RAISE EXCEPTION 'invalid moderation status: %', NEW.status;
    END IF;

    -- Prevent moderators from mutating non-moderation columns.
    IF to_jsonb(NEW) - ARRAY['status', 'updated_at']
       IS DISTINCT FROM to_jsonb(OLD) - ARRAY['status', 'updated_at'] THEN
      RAISE EXCEPTION 'moderators may only update status';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

-- directory_entries
DROP TRIGGER IF EXISTS trg_directory_entries_moderator_status_only ON public.directory_entries;
CREATE TRIGGER trg_directory_entries_moderator_status_only
  BEFORE UPDATE ON public.directory_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_moderator_status_only_update();

-- neighborhood_listings
DROP TRIGGER IF EXISTS trg_neighborhood_listings_moderator_status_only ON public.neighborhood_listings;
CREATE TRIGGER trg_neighborhood_listings_moderator_status_only
  BEFORE UPDATE ON public.neighborhood_listings
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_moderator_status_only_update();

-- community_campaigns
DROP TRIGGER IF EXISTS trg_community_campaigns_moderator_status_only ON public.community_campaigns;
CREATE TRIGGER trg_community_campaigns_moderator_status_only
  BEFORE UPDATE ON public.community_campaigns
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_moderator_status_only_update();

-- neighborhood_notices (also allows 'expired' via table check; moderator guard allows common moderation states)
DROP TRIGGER IF EXISTS trg_neighborhood_notices_moderator_status_only ON public.neighborhood_notices;
CREATE TRIGGER trg_neighborhood_notices_moderator_status_only
  BEFORE UPDATE ON public.neighborhood_notices
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_moderator_status_only_update();

-- ---------------------------------------------------------------------------
-- D) Grants + RLS policies for authenticated moderators.
--    Base-table reads remain denied to anon; anon keeps INSERT only (existing).
-- ---------------------------------------------------------------------------

-- directory_entries
GRANT SELECT, UPDATE (status) ON TABLE public.directory_entries TO authenticated;
DROP POLICY IF EXISTS directory_entries_moderator_select ON public.directory_entries;
CREATE POLICY directory_entries_moderator_select ON public.directory_entries
FOR SELECT TO authenticated
USING (public.is_moderator());

DROP POLICY IF EXISTS directory_entries_moderator_update_status ON public.directory_entries;
CREATE POLICY directory_entries_moderator_update_status ON public.directory_entries
FOR UPDATE TO authenticated
USING (public.is_moderator())
WITH CHECK (public.is_moderator() AND status IN ('pending_review', 'approved', 'rejected', 'hidden'));

-- neighborhood_listings
GRANT SELECT, UPDATE (status) ON TABLE public.neighborhood_listings TO authenticated;
DROP POLICY IF EXISTS neighborhood_listings_moderator_select ON public.neighborhood_listings;
CREATE POLICY neighborhood_listings_moderator_select ON public.neighborhood_listings
FOR SELECT TO authenticated
USING (public.is_moderator());

DROP POLICY IF EXISTS neighborhood_listings_moderator_update_status ON public.neighborhood_listings;
CREATE POLICY neighborhood_listings_moderator_update_status ON public.neighborhood_listings
FOR UPDATE TO authenticated
USING (public.is_moderator())
WITH CHECK (public.is_moderator() AND status IN ('pending_review', 'approved', 'rejected', 'hidden', 'fulfilled'));

-- community_campaigns
GRANT SELECT, UPDATE (status) ON TABLE public.community_campaigns TO authenticated;
DROP POLICY IF EXISTS community_campaigns_moderator_select ON public.community_campaigns;
CREATE POLICY community_campaigns_moderator_select ON public.community_campaigns
FOR SELECT TO authenticated
USING (public.is_moderator());

DROP POLICY IF EXISTS community_campaigns_moderator_update_status ON public.community_campaigns;
CREATE POLICY community_campaigns_moderator_update_status ON public.community_campaigns
FOR UPDATE TO authenticated
USING (public.is_moderator())
WITH CHECK (public.is_moderator() AND status IN ('pending_review', 'approved', 'rejected', 'hidden', 'completed'));

-- neighborhood_notices
GRANT SELECT, UPDATE (status) ON TABLE public.neighborhood_notices TO authenticated;
DROP POLICY IF EXISTS neighborhood_notices_moderator_select ON public.neighborhood_notices;
CREATE POLICY neighborhood_notices_moderator_select ON public.neighborhood_notices
FOR SELECT TO authenticated
USING (public.is_moderator());

DROP POLICY IF EXISTS neighborhood_notices_moderator_update_status ON public.neighborhood_notices;
CREATE POLICY neighborhood_notices_moderator_update_status ON public.neighborhood_notices
FOR UPDATE TO authenticated
USING (public.is_moderator())
WITH CHECK (public.is_moderator() AND status IN ('pending_review', 'approved', 'rejected', 'hidden', 'expired'));

COMMIT;
