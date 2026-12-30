-- 0006_fix_insert_triggers.sql
-- Fixes C1 (uuid = text in boundary trigger), C2 (audit trigger functions missing
-- SECURITY DEFINER), and N4 (lock down default privileges for future public tables).

BEGIN;

-- C1: Fix reports_enforce_boundary() to join tenants.slug (TEXT) -> districts.tenant_id (UUID)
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
  JOIN public.tenants t ON t.tenant_id = d.tenant_id
  WHERE t.slug = NEW.tenant_id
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

-- C2: Audit trigger functions must run as SECURITY DEFINER so anon INSERT works
-- without granting anon direct INSERT on report_audit_log.
ALTER FUNCTION public.audit_report_insert() SECURITY DEFINER SET search_path = public;
ALTER FUNCTION public.audit_report_status_change() SECURITY DEFINER SET search_path = public;

REVOKE EXECUTE ON FUNCTION public.audit_report_insert() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.audit_report_status_change() FROM PUBLIC, anon, authenticated;

-- N4: Prevent future public tables from inheriting Supabase default CRUD grants
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM anon, authenticated;

COMMIT;
