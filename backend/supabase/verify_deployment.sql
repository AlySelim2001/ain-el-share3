-- verify_deployment.sql
-- Non-destructive post-deploy verification for Ain El Share3 (Dar El Salam).
-- Run AFTER: 0001_initial_schema.sql -> 0002_h3_audit_crisis_sla.sql -> seed_authorities_dar_el_salam.sql
-- Safe to run multiple times. Does NOT modify data.

\echo '=== Ain El Share3: deployment verification ==='

-- 1a) boundary_geom is populated for Dar El Salam district
SELECT
  d.slug,
  d.boundary_geom IS NOT NULL AS boundary_geom_populated
FROM public.districts d
WHERE d.slug = 'dar_el_salam';

-- 1b) sector_code exists in v_street_service_summary view
SELECT
  'sector_code' AS column_name,
  CASE WHEN 'sector_code' = ANY (SELECT column_name FROM information_schema.columns
                                   WHERE table_name = 'v_street_service_summary')
       THEN 'YES' ELSE 'NO' END AS present;

-- 1c) New indexes exist in pg_indexes
SELECT
  indexname,
  tablename,
  CASE WHEN indexdef LIKE '%(boundary_geom::geography)%' THEN 'districts boundary geog' END AS description
FROM pg_indexes
WHERE schemaname = 'public'
  AND indexname LIKE 'idx_districts_boundary_geog'
   OR indexname LIKE 'idx_reports_boundary_review'
   OR indexname LIKE 'idx_reports_geom_geog';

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
    'administrative_zones','streets','authorities','authority_directory',
    'reports','report_audit_log','reporter_contacts',
    'tenants','districts','sectors','services',
    'crisis_events','crisis_affected_confirmations','street_profiles'
  )
ORDER BY table_name;

DO $$
DECLARE missing text;
BEGIN
  SELECT string_agg(req, ', ') INTO missing
  FROM (VALUES
    ('administrative_zones'),('streets'),('authorities'),('authority_directory'),
    ('reports'),('report_audit_log'),('reporter_contacts'),
    ('tenants'),('districts'),('sectors'),('services'),
    ('crisis_events'),('crisis_affected_confirmations'),('street_profiles')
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

DO $$
DECLARE missing text;
BEGIN
  SELECT string_agg(req, ', ') INTO missing
  FROM (VALUES
    ('v_street_service_summary'),('v_street_stress_index'),('v_report_priority_sla'),
    ('v_h3_crisis_aggregation'),('v_crisis_candidates'),('v_public_crisis_cards'),('v_reports_public_safe')
  ) AS r(req)
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.views v
    WHERE v.table_schema='public' AND v.table_name=r.req
  );
  IF missing IS NOT NULL THEN
    RAISE EXCEPTION 'Missing required views: %', missing;
  END IF;
END $$;

-- 4) RLS enabled on sensitive tables
SELECT relname AS table_name, relrowsecurity AS rls_enabled, relforcerowsecurity AS rls_forced
FROM pg_class
WHERE relname IN ('reports','reporter_contacts','report_audit_log','administrative_zones','streets','authorities','crisis_events','crisis_affected_confirmations','tenants','districts','sectors','services','street_profiles')
ORDER BY relname;

DO $$
DECLARE bad text;
BEGIN
  SELECT string_agg(relname, ', ') INTO bad
  FROM pg_class
  WHERE relname IN ('reports','reporter_contacts','report_audit_log','administrative_zones','streets','authorities','crisis_events','crisis_affected_confirmations','tenants','districts','sectors','services','street_profiles')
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
  AND table_name IN ('reports','reporter_contacts','report_audit_log','crisis_affected_confirmations')
ORDER BY table_name, grantee, privilege_type;

SELECT has_table_privilege('anon', 'public.reports', 'SELECT') AS anon_can_select_reports,
       has_table_privilege('anon', 'public.reporter_contacts', 'SELECT') AS anon_can_select_reporter_contacts,
       has_table_privilege('anon', 'public.report_audit_log', 'SELECT') AS anon_can_select_audit_log,
       has_table_privilege('anon', 'public.v_reports_public_safe', 'SELECT') AS anon_can_select_public_safe_view,
       has_table_privilege('anon', 'public.v_street_service_summary', 'SELECT') AS anon_can_select_street_summary;

DO $$
BEGIN
  IF has_table_privilege('anon', 'public.reporter_contacts', 'SELECT')
     OR has_table_privilege('anon', 'public.report_audit_log', 'SELECT')
     OR has_table_privilege('anon', 'public.reports', 'SELECT')
     OR has_table_privilege('anon', 'public.v_reports_public_safe', 'SELECT')
     OR has_table_privilege('anon', 'public.crisis_events', 'SELECT')
     OR has_table_privilege('anon', 'public.crisis_affected_confirmations', 'SELECT')
     OR has_table_privilege('anon', 'public.street_profiles', 'SELECT') THEN
    RAISE EXCEPTION 'RLS/GRANT failure: anon has direct SELECT on sensitive tables';
  END IF;
END $$;

-- 6) Audit chain integrity function exists and runs
SELECT proname FROM pg_proc WHERE proname IN ('verify_audit_chain','verify_audit_chain_tenant') ORDER BY proname;
SELECT * FROM verify_audit_chain() LIMIT 1;

-- 7) Seeded authorities / hotlines exist (Dar El Salam)
SELECT service_code, name_ar, phone_primary, phones_extra, is_emergency
FROM authority_directory
WHERE phone_primary IN ('121','125','175','129','16528','17169','19220','19129','0225272350')
   OR '23912136' = ANY(phones_extra)
ORDER BY phone_primary;

DO $$
DECLARE cnt int;
BEGIN
  SELECT COUNT(DISTINCT phone_primary) INTO cnt
  FROM authority_directory
  WHERE phone_primary IN ('121','125','175','129','16528','17169','19220','19129','0225272350','23912136');
  IF cnt < 10 THEN
    RAISE EXCEPTION 'Expected seeded authorities/hotlines missing (found % distinct).', cnt;
  END IF;
END $$;

-- 8) Dar El Salam sectors count
SELECT d.slug AS district, COUNT(s.sector_id) AS sectors
FROM districts d LEFT JOIN sectors s ON s.district_id = d.district_id
WHERE d.slug = 'dar_el_salam'
GROUP BY d.slug;

-- 9) Crisis promotion pipeline (0003) exists and is NOT exposed to public clients
SELECT proname FROM pg_proc WHERE proname = 'promote_crisis_candidates';

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'promote_crisis_candidates') THEN
    RAISE EXCEPTION 'promote_crisis_candidates() missing: apply 0003_crisis_promotion.sql (crisis cards would stay empty forever).';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon')
     AND has_function_privilege('anon', 'promote_crisis_candidates()', 'EXECUTE') THEN
    RAISE EXCEPTION 'SECURITY: anon can execute promote_crisis_candidates(); REVOKE it.';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_reports_fill_h3_cell') THEN
    RAISE NOTICE 'OK: reports_fill_h3_cell trigger active (h3_r9_cell auto-filled server-side).';
  ELSE
    RAISE NOTICE 'NOTE: reports_fill_h3_cell trigger absent (PostGIS not installed?) — crisis aggregation requires h3_r9_cell.';
  END IF;
END $$;

-- 10) Crisis card feed sanity: only k-anonymity-safe, non-resolved cards are public
SELECT status, k_anonymity_ok, COUNT(*) AS cards
FROM crisis_events
GROUP BY status, k_anonymity_ok
ORDER BY status;

\echo '=== Verification complete ==='

-- V3 generic RLS scan: fail if any future public table forgets RLS (exclude PostGIS spatial_ref_sys)
DO $$
DECLARE bad text;
BEGIN
  SELECT string_agg(n.nspname || '.' || c.relname, ', ') INTO bad
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND c.relname NOT IN ('spatial_ref_sys')
    AND c.relrowsecurity = false;
  IF bad IS NOT NULL THEN
    RAISE EXCEPTION 'RLS missing on public tables: %', bad;
  END IF;
END $$;
