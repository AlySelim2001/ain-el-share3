--!/usr/bin/env psql
-- Standalone integration test for 0003_crisis_promotion.sql.
-- Runs on ANY fresh PostgreSQL 15+ database (no PostGIS/pg_cron needed: the
-- trigger block is PostGIS-guarded). Mirrors the REAL production column types.
-- Usage: createdb scratch && psql -d scratch -f backend/supabase/tests/crisis_promotion_test.sql
-- NOTE: apply migrations/0003_crisis_promotion.sql AFTER the stub schema in
-- this file (this test applies it automatically in the middle section).
-- Reset hook: DROP DATABASE scratch; when finished.
-- Scratch test for 0003_crisis_promotion.sql (no PostGIS needed here:
-- the trigger DO-block is PostGIS-guarded and skips cleanly).
\set ON_ERROR_STOP on

DO $do$
BEGIN
  -- Roles are cluster-wide: make this test idempotent on shared clusters.
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END
$do$;

-- ---- Stub schema matching the REAL production types ----
CREATE TABLE tenants (
  tenant_id UUID PRIMARY KEY,
  slug TEXT NOT NULL UNIQUE,
  name_ar TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE districts (
  district_id UUID PRIMARY KEY,
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  slug TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  UNIQUE (tenant_id, slug)
);
CREATE TABLE services (
  service_code TEXT PRIMARY KEY,
  name_ar TEXT NOT NULL,
  default_sla_hours INTEGER NOT NULL DEFAULT 72
);
CREATE TABLE crisis_events (
  crisis_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  district_id UUID NOT NULL REFERENCES districts(district_id),
  sector_id UUID,
  h3_r9 TEXT,
  service_code TEXT NOT NULL REFERENCES services(service_code),
  status TEXT NOT NULL DEFAULT 'monitoring' CHECK (status IN ('monitoring','candidate','active','escalated','contained','resolved')),
  title_ar TEXT NOT NULL,
  summary_ar TEXT,
  safety_guidance_ar TEXT,
  affected_count_agg INTEGER NOT NULL DEFAULT 0 CHECK (affected_count_agg >= 0),
  distinct_reporters_2h INTEGER NOT NULL DEFAULT 0,
  reports_2h INTEGER NOT NULL DEFAULT 0,
  trusted_signal_ratio NUMERIC(4,3) NOT NULL DEFAULT 0,
  k_anonymity_ok BOOLEAN NOT NULL DEFAULT false,
  activated_at TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ,
  last_update_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb
);

-- Stub candidates view with the SAME column types v_h3_crisis_aggregation emits
-- (tenant_id TEXT slug from reports, district_id UUID, counts int, ratio numeric(4,3)).
CREATE TABLE test_candidates (
  tenant_id TEXT,
  district_id UUID,
  h3_r9 TEXT,
  service_code TEXT,
  reports_2h INTEGER,
  distinct_reporters_2h INTEGER,
  trusted_signal_ratio NUMERIC(4,3),
  k_anonymity_ok BOOLEAN
);
CREATE VIEW v_crisis_candidates AS
  SELECT tenant_id, district_id, h3_r9, service_code,
         reports_2h, distinct_reporters_2h, trusted_signal_ratio, k_anonymity_ok
  FROM test_candidates;

-- Seed (mirrors seed_authorities_dar_el_salam.sql)
INSERT INTO tenants VALUES ('11111111-1111-4111-8111-111111111111', 'cairo_dar_el_salam', 'دار السلام — القاهرة');
INSERT INTO districts VALUES ('22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', 'dar_el_salam', 'حي دار السلام');
INSERT INTO districts VALUES ('44444444-4444-4444-8444-444444444444', '11111111-1111-4111-8111-111111111111', 'explicit_district', 'قطاع صريح للاختبار');
INSERT INTO services VALUES ('electricity','كهرباء',24),('water','مياه',24),('sewage','صرف صحي',24),('gas','غاز',4),('infra','بنية تحتية',168);

-- Apply the migration under test (function is created against the stub schema).
\echo '=== Applying 0003_crisis_promotion.sql against stub schema ==='
\ir ../migrations/0003_crisis_promotion.sql

\set ON_ERROR_STOP on
\echo '=== T1: promote 2 qualifying candidates -> 2 active crises ==='
INSERT INTO test_candidates VALUES
  ('cairo_dar_el_salam', NULL, 'grid9_29990_31257', 'electricity', 18, 14, 0.900, true),
  ('cairo_dar_el_salam', NULL, 'grid9_29980_31260', 'gas', 6, 11, 0.700, true);
DO $$
DECLARE n INTEGER;
BEGIN
  SELECT promote_crisis_candidates() INTO n;
  IF n <> 2 THEN RAISE EXCEPTION 'T1 FAIL: promote returned % (expected 2)', n; END IF;
  SELECT count(*) INTO n FROM crisis_events WHERE status = 'active';
  IF n <> 2 THEN RAISE EXCEPTION 'T1 FAIL: active rows = % (expected 2)', n; END IF;
  IF NOT EXISTS (SELECT 1 FROM crisis_events WHERE service_code='electricity' AND title_ar LIKE '%كهرباء%') THEN
    RAISE EXCEPTION 'T1 FAIL: Arabic title missing for electricity crisis';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM crisis_events WHERE service_code='gas' AND safety_guidance_ar LIKE '%129%') THEN
    RAISE EXCEPTION 'T1 FAIL: gas safety guidance missing hotline 129';
  END IF;
  IF EXISTS (SELECT 1 FROM crisis_events WHERE tenant_id::text <> '11111111-1111-4111-8111-111111111111') THEN
    RAISE EXCEPTION 'T1 FAIL: tenant slug was not resolved to the canonical UUID';
  END IF;
END $$;
SELECT 'T1 PASS: promote returned 2, both active, slug->UUID resolved, Arabic content correct' AS result;

\echo '=== T2: idempotent re-run -> 0 new, no duplicates ==='
DO $$
DECLARE n INTEGER;
BEGIN
  SELECT promote_crisis_candidates() INTO n;
  IF n <> 0 THEN RAISE EXCEPTION 'T2 FAIL: re-run returned % (expected 0)', n; END IF;
  SELECT count(*) INTO n FROM crisis_events;
  IF n <> 2 THEN RAISE EXCEPTION 'T2 FAIL: total rows = % (expected 2, duplicates created)', n; END IF;
END $$;
SELECT 'T2 PASS: no duplicate crises on re-run' AS result;

\echo '=== T3: live counters refreshed on still-open crisis ==='
UPDATE test_candidates SET reports_2h = 25 WHERE h3_r9 = 'grid9_29990_31257';
DO $$
DECLARE n INTEGER;
BEGIN
  SELECT promote_crisis_candidates() INTO n;
  SELECT reports_2h INTO n FROM crisis_events WHERE h3_r9 = 'grid9_29990_31257';
  IF n <> 25 THEN RAISE EXCEPTION 'T3 FAIL: reports_2h = % (expected 25)', n; END IF;
END $$;
SELECT 'T3 PASS: open crisis counters refreshed (18 -> 25)' AS result;

\echo '=== T4: explicit district_id preferred over fallback ==='
INSERT INTO test_candidates VALUES
  ('cairo_dar_el_salam', '44444444-4444-4444-8444-444444444444', 'grid9_29975_31252', 'sewage', 20, 12, 0.800, true);
DO $$
DECLARE n INTEGER;
BEGIN
  SELECT promote_crisis_candidates() INTO n;
  IF n <> 1 THEN RAISE EXCEPTION 'T4 FAIL: promote returned % (expected 1)', n; END IF;
  SELECT count(*) INTO n FROM crisis_events
  WHERE district_id = '44444444-4444-4444-8444-444444444444' AND status = 'active';
  IF n <> 1 THEN RAISE EXCEPTION 'T4 FAIL: explicit district not respected (% rows)', n; END IF;
END $$;
SELECT 'T4 PASS: explicit district_id preferred; fallback only used when NULL' AS result;

\echo '=== T5: unknown tenant slug skipped without crash ==='
INSERT INTO test_candidates VALUES
  ('unknown_tenant_slug', NULL, 'grid9_29990_31257', 'electricity', 18, 14, 0.900, true);
DO $$
DECLARE n INTEGER; DECLARE total INTEGER;
BEGIN
  SELECT promote_crisis_candidates() INTO n;
  SELECT count(*) INTO total FROM crisis_events;
  IF total <> 3 THEN RAISE EXCEPTION 'T5 FAIL: total rows = % (expected 3)', total; END IF;
END $$;
SELECT 'T5 PASS: unknown tenant slug silently skipped (no row, no crash)' AS result;

\echo '=== T6: stale crises auto-contained after 6h without candidates ==='
DELETE FROM test_candidates;
UPDATE crisis_events SET last_update_at = now() - interval '7 hours';
DO $$
DECLARE n INTEGER;
BEGIN
  SELECT promote_crisis_candidates() INTO n;
  SELECT count(*) INTO n FROM crisis_events WHERE status = 'contained';
  IF n <> 3 THEN RAISE EXCEPTION 'T6 FAIL: contained rows = % (expected 3)', n; END IF;
  IF NOT EXISTS (SELECT 1 FROM crisis_events WHERE resolved_at IS NOT NULL) THEN
    RAISE EXCEPTION 'T6 FAIL: resolved_at not set on contained crises';
  END IF;
END $$;
SELECT 'T6 PASS: stale open crises auto-contained with resolved_at' AS result;

\echo '=== T7: EXECUTE revoked from PUBLIC/anon/authenticated ==='
DO $$
BEGIN
  IF has_function_privilege('public', 'promote_crisis_candidates()', 'EXECUTE') THEN
    RAISE EXCEPTION 'T7 FAIL: PUBLIC can still execute';
  END IF;
  IF has_function_privilege('anon', 'promote_crisis_candidates()', 'EXECUTE') THEN
    RAISE EXCEPTION 'T7 FAIL: anon can still execute';
  END IF;
  IF has_function_privilege('authenticated', 'promote_crisis_candidates()', 'EXECUTE') THEN
    RAISE EXCEPTION 'T7 FAIL: authenticated can still execute';
  END IF;
END $$;
SELECT 'T7 PASS: EXECUTE revoked from PUBLIC/anon/authenticated' AS result;
