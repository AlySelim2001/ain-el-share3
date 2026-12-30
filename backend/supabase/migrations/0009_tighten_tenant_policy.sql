-- 0009_tighten_tenant_policy.sql
-- N6: Reject spoofed tenant_id slugs on anonymous/authenticated report INSERTs.
-- Note: enforced via RLS policy subquery (PostgreSQL CHECK constraints disallow subqueries).

BEGIN;

DROP POLICY IF EXISTS reports_public_insert ON public.reports;
CREATE POLICY reports_public_insert ON public.reports
FOR INSERT
TO anon, authenticated
WITH CHECK (
  tenant_id IS NOT NULL
  AND tenant_id IN (SELECT slug FROM public.tenants)
  AND COALESCE(current_setting('app.role', true), '') IN (
    '', 'citizen', 'artisan', 'anon', 'authenticated', 'service_role', 'admin', 'moderator'
  )
);

COMMIT;
