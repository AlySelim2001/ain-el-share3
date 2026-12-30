-- 0007_fix_anon_insert_policy.sql
-- Fixes NULL vs '' bug in reports_public_insert RLS policy:
-- PostgREST does not set app.role, so current_setting('app.role', true) returns NULL.

BEGIN;

DROP POLICY IF EXISTS reports_public_insert ON public.reports;
CREATE POLICY reports_public_insert ON public.reports
FOR INSERT
TO anon, authenticated
WITH CHECK (
  tenant_id IS NOT NULL
  AND COALESCE(current_setting('app.role', true), '') IN (
    '', 'citizen', 'artisan', 'anon', 'authenticated', 'service_role', 'admin', 'moderator'
  )
);

COMMIT;
