-- 0005_harden_further.sql
-- Forward-only security & integrity hardening (H1, H2, M1, M2, M3).
-- Never rewrites historical migrations 0001 or 0002.

BEGIN;

-- H1: Enable RLS and lock down reference tables explicitly (no blanket ALL TABLES wipe)
ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.districts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sectors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.street_profiles ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.tenants FROM anon, authenticated, PUBLIC;
REVOKE ALL ON TABLE public.districts FROM anon, authenticated, PUBLIC;
REVOKE ALL ON TABLE public.sectors FROM anon, authenticated, PUBLIC;
REVOKE ALL ON TABLE public.services FROM anon, authenticated, PUBLIC;
REVOKE ALL ON TABLE public.street_profiles FROM anon, authenticated, PUBLIC;

GRANT SELECT ON TABLE public.tenants TO anon, authenticated;
GRANT SELECT ON TABLE public.districts TO anon, authenticated;
GRANT SELECT ON TABLE public.sectors TO anon, authenticated;
GRANT SELECT ON TABLE public.services TO anon, authenticated;

DROP POLICY IF EXISTS tenants_public_read ON public.tenants;
CREATE POLICY tenants_public_read ON public.tenants FOR SELECT USING (true);
DROP POLICY IF EXISTS districts_public_read ON public.districts;
CREATE POLICY districts_public_read ON public.districts FOR SELECT USING (true);
DROP POLICY IF EXISTS sectors_public_read ON public.sectors;
CREATE POLICY sectors_public_read ON public.sectors FOR SELECT USING (true);
DROP POLICY IF EXISTS services_public_read ON public.services;
CREATE POLICY services_public_read ON public.services FOR SELECT USING (true);
-- street_profiles stays service_role-only (no anon/authenticated policy)

-- H2: Server-side Dar El-Salam boundary validation trigger (+/-25m tolerance)
CREATE OR REPLACE FUNCTION public.reports_enforce_boundary()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_boundary geometry(MultiPolygon, 4326);
BEGIN
  IF NEW.geom IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT d.boundary_geom INTO v_boundary
  FROM public.districts d
  WHERE d.tenant_id = NEW.tenant_id
    AND d.boundary_geom IS NOT NULL
  LIMIT 1;

  -- If reference geometry is not yet loaded, leave row untouched.
  IF v_boundary IS NULL THEN
    RETURN NEW;
  END IF;

  -- Within 25m tolerance band: accept normally; outside: flag for boundary review.
  IF NOT ST_DWithin(NEW.geom::geography, v_boundary::geography, 25) THEN
    NEW.needs_boundary_review := true;
    NEW.status := 'needs_boundary_review';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.reports_enforce_boundary() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_reports_enforce_boundary ON public.reports;
CREATE TRIGGER trg_reports_enforce_boundary
BEFORE INSERT ON public.reports
FOR EACH ROW
EXECUTE FUNCTION public.reports_enforce_boundary();

-- M1: Public reads crisis data via v_public_crisis_cards only, not raw crisis_events
REVOKE ALL ON TABLE public.crisis_events FROM anon, PUBLIC;

-- M2: Tighten overly permissive INSERT policies (defense in depth alongside REVOKE)
DROP POLICY IF EXISTS reporter_contacts_admin_insert ON public.reporter_contacts;
CREATE POLICY reporter_contacts_admin_insert ON public.reporter_contacts
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin', 'service_role'));

DROP POLICY IF EXISTS audit_system_insert ON public.report_audit_log;
CREATE POLICY audit_system_insert ON public.report_audit_log
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin', 'moderator', 'authority', 'system', 'service_role'));

DROP POLICY IF EXISTS crisis_confirm_insert ON public.crisis_affected_confirmations;
CREATE POLICY crisis_confirm_insert ON public.crisis_affected_confirmations
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin', 'service_role'));

-- M3: Server-side storage/payload size limits on reports (NOT VALID avoids blocking legacy rows)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_reports_desc_len') THEN
    ALTER TABLE public.reports
      ADD CONSTRAINT chk_reports_desc_len
      CHECK (description_clean IS NULL OR length(description_clean) <= 500) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_reports_consequences_size') THEN
    ALTER TABLE public.reports
      ADD CONSTRAINT chk_reports_consequences_size
      CHECK (pg_column_size(consequences) <= 4096) NOT VALID;
  END IF;
END $$;

COMMIT;
