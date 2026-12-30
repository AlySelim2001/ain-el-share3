-- 0004_harden_public_views.sql
-- P0 privacy hardening: enforce public read via aggregated views ONLY (k >= 3).
-- Revokes anonymous SELECT on row-level v_reports_public_safe while keeping
-- authenticated operator access intact.

BEGIN;

REVOKE ALL ON TABLE public.v_reports_public_safe FROM anon, PUBLIC;
GRANT SELECT ON TABLE public.v_reports_public_safe TO authenticated;

-- Defense in depth on base sensitive tables
REVOKE ALL ON TABLE public.reports FROM PUBLIC;
REVOKE ALL ON TABLE public.reporter_contacts FROM PUBLIC;
REVOKE ALL ON TABLE public.report_audit_log FROM PUBLIC;
REVOKE ALL ON TABLE public.crisis_affected_confirmations FROM PUBLIC;

COMMIT;
