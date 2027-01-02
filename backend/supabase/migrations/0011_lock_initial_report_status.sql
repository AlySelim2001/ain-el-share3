-- 0011_lock_initial_report_status.sql
-- Ain El Share3 (Dar El Salam) -- enforce server-side initial status on INSERT.
-- Prevents anon/authenticated clients from spoofing status, resolved_at,
-- duplicate_of_report_id, or needs_boundary_review.
-- Runs BEFORE trg_reports_enforce_boundary (alphabetical trigger order),
-- so out-of-bounds (>25m) reports are still promoted to 'needs_boundary_review'
-- by the authoritative PostGIS boundary trigger.

BEGIN;

CREATE OR REPLACE FUNCTION public.reports_force_initial_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, extensions
AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated')
     OR COALESCE(current_setting('request.jwt.claim.role', true), '') IN ('anon', 'authenticated') THEN
    NEW.status := 'submitted';
    NEW.needs_boundary_review := false;
    NEW.resolved_at := NULL;
    NEW.duplicate_of_report_id := NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_reports_01_force_initial_status ON public.reports;

CREATE TRIGGER trg_reports_01_force_initial_status
  BEFORE INSERT ON public.reports
  FOR EACH ROW
  EXECUTE FUNCTION public.reports_force_initial_status();

COMMIT;
