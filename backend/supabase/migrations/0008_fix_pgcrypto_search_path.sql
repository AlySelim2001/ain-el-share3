-- 0008_fix_pgcrypto_search_path.sql
-- Supabase installs pgcrypto in schema "extensions", not "public".
-- Ensure audit/hash trigger functions include extensions in search_path.

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

ALTER FUNCTION public.audit_report_insert() SECURITY DEFINER SET search_path = public, extensions;
ALTER FUNCTION public.audit_report_status_change() SECURITY DEFINER SET search_path = public, extensions;
ALTER FUNCTION public.reports_enforce_boundary() SECURITY DEFINER SET search_path = public, extensions;

DO $$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('report_audit_set_hash', 'compute_report_audit_hash')
  LOOP
    EXECUTE format('ALTER FUNCTION %s SET search_path = public, extensions', r.sig);
  END LOOP;
END $$;

COMMIT;
