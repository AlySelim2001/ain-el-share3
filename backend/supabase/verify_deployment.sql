-- verify_deployment.sql
-- Non-destructive post-deploy verification for Ain El Share3 (Dar El Salam).
-- Run AFTER: 0001_initial_schema.sql -> 0002_h3_audit_crisis_sla.sql -> seed_authorities_dar_el_salam.sql
-- Safe to run multiple times. Does NOT modify data.

\echo '=== Ain El Share3: deployment verification ==='

-- 1) Required extensions
SELECT extname, extversion
FROM pg_extension
WHERE extname IN ('postgis', 'pgcrypto')
ORDER BY extname;

DO $$
DECLARE missing text;
BEGIN
  SELECT string_agg(req, ', ') INTO missing
  FROM (VALUES ('postgis'), ('pgcrypto')) AS r(req)
  WHERE NOT EXISTS (SELECT 1 FROM pg_extension e WHERE e.extname = r.req);
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'Missing required extensions: %', missing;
  END IF;
END $$;

-- 2) Core tables exist
SELECT table_schema, table_name
FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN (
    'tenants','districts','sectors','authorities','service_catalog',
    'reports','report_audit_log','street_daily_metrics',
    'crisis_events','crisis_confirmations','crisis_event_metrics','crisis_status_log',
    'reporter_contacts'
  )
ORDER BY table_name;

DO $$
DECLARE missing text;
BEGIN
  SELECT string_agg(req, ', ') INTO missing
  FROM (VALUES
    ('tenants'),('districts'),('sectors'),('authorities'),('service_catalog'),
    ('reports'),('report_audit_log'),('street_daily_metrics'),
    ('crisis_events'),('crisis_confirmations'),('crisis_event_metrics'),('crisis_status_log'),
    ('reporter_contacts')
  ) AS r(req)
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.tables t
    WHERE t.table_schema='public' AND t.table_name=r.req
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'Missing required tables: %', missing;
  END IF;
END $$;

-- 3) Required aggregated/public views exist
SELECT table_name
FROM information_schema.views
WHERE table_schema = 'public'
  AND table_name IN (
    'v_street_service_summary', 'v_street_stress_index', 'v_report_priority_sla',
    'v_h3_crisis_aggregation', 'v_crisis_candidates', 'v_public_crisis_cards', 'v_reports_public_safe'
  )
ORDER BY table_name;

-- 4) RLS enabled on sensitive tables
SELECT relname AS table_name, relrowsecurity AS rls_enabled, relforcerowsecurity AS rls_forced
FROM pg_class
WHERE relname IN ('reports','reporter_contacts','report_audit_log','street_daily_metrics','crisis_confirmations','authorities')
ORDER BY relname;

DO $$
DECLARE bad text;
BEGIN
  SELECT string_agg(relname, ', ') INTO bad
  FROM pg_class
  WHERE relname IN ('reports','reporter_contacts','report_audit_log','street_daily_metrics','crisis_confirmations')
    AND relrowsecurity = false;
  IF bad IS NOT NULL THEN
    RAISE EXCEPTION 'RLS is NOT enabled on sensitive tables: %', bad;
  END IF;
END $$;

-- 5) Public must NOT have direct access to sensitive reporter fields/tables
SELECT table_name, privilege_type, grantee
FROM information_schema.role_table_grants
WHERE table_schema='public'
  AND grantee IN ('anon','public')
  AND table_name IN ('reports','reporter_contacts','report_audit_log','crisis_confirmations')
ORDER BY table_name, grantee, privilege_type;

-- reporter_hash column should not be selectable by anon via direct reports table (RLS + no grant expected)
SELECT has_table_privilege('anon', 'public.reports', 'SELECT') AS anon_can_select_reports,
       has_table_privilege('anon', 'public.reporter_contacts', 'SELECT') AS anon_can_select_reporter_contacts,
       has_table_privilege('anon', 'public.report_audit_log', 'SELECT') AS anon_can_select_audit_log,
       has_table_privilege('anon', 'public.v_reports_public_safe', 'SELECT') AS anon_can_select_public_safe_view;

-- 6) Audit chain integrity function exists and runs
SELECT proname FROM pg_proc WHERE proname IN ('verify_audit_chain','verify_audit_chain_tenant') ORDER BY proname;
SELECT * FROM verify_audit_chain() LIMIT 1;

-- 7) Seeded authorities / hotlines exist (Dar El Salam)
SELECT code, name_ar, emergency_phone, escalation_phone, is_active
FROM authorities
WHERE code IN ('electricity','water','sewage','gas_emergency','gas_complaints_billing','unified_gov_complaints','cairo_operations','dar_el_salam_district')
ORDER BY code;

DO $$
DECLARE cnt int;
BEGIN
  SELECT COUNT(*) INTO cnt
  FROM authorities
  WHERE emergency_phone IN ('121','125','175','129','16528','17169')
     OR escalation_phone IN ('0225272350','23912136');
  IF cnt < 6 THEN
    RAISE EXCEPTION 'Expected seeded authorities/hotlines missing (found % matching rows).', cnt;
  END IF;
END $$;

-- 8) Dar El Salam sectors count
SELECT d.code AS district, COUNT(s.id) AS sectors
FROM districts d LEFT JOIN sectors s ON s.district_id = d.id
WHERE d.code = 'dar_el_salam'
GROUP BY d.code;

\echo '=== Verification complete ==='
