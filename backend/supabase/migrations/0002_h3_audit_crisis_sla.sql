-- 0002_h3_audit_crisis_sla.sql
-- Ain El Share3 (Dar El Salam) — additive layer on 0001_initial_schema.sql:
-- H3 aggregation, SHA-256 hash-chained append-only audit, crisis mode,
-- dynamic SLA/time-decay priority engine, CSSI stress index, strict RLS.
-- Privacy: no PII in public views; k-anonymity >= 3; reporter identifiers are hashes only.
-- Idempotent: safe to re-run.

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;
-- CREATE EXTENSION IF NOT EXISTS h3; -- enable when h3-pg is available

-- -----------------------------------------------------------------------------
-- 1) Tenant / administrative reference tables (0002 domain)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tenants (
  tenant_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug TEXT NOT NULL UNIQUE,
  name_ar TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS districts (
  district_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id) ON DELETE RESTRICT,
  slug TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  governorate TEXT NOT NULL DEFAULT 'القاهرة',
  boundary_geom geometry(MultiPolygon,4326),
  timezone TEXT NOT NULL DEFAULT 'Africa/Cairo',
  k_anonymity SMALLINT NOT NULL DEFAULT 3 CHECK (k_anonymity >= 3),
  h3_public_res SMALLINT NOT NULL DEFAULT 9 CHECK (h3_public_res BETWEEN 8 AND 10),
  UNIQUE (tenant_id, slug)
);

CREATE TABLE IF NOT EXISTS sectors (
  sector_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  district_id UUID NOT NULL REFERENCES districts(district_id) ON DELETE RESTRICT,
  code TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  geom geometry(Polygon,4326),
  UNIQUE (district_id, code)
);

CREATE TABLE IF NOT EXISTS services (
  service_code TEXT PRIMARY KEY CHECK (service_code IN ('electricity','water','sewage','gas','roads','infra','lighting','waste','other')),
  name_ar TEXT NOT NULL,
  default_sla_hours INTEGER NOT NULL DEFAULT 72
);

INSERT INTO services (service_code, name_ar, default_sla_hours) VALUES
  ('electricity','كهرباء',24),
  ('water','مياه',24),
  ('sewage','صرف صحي',24),
  ('gas','غاز',4),
  ('roads','طرق',168),
  ('infra','بنية تحتية',168),
  ('lighting','إنارة',72),
  ('waste','نظافة',48),
  ('other','أخرى',72)
ON CONFLICT (service_code) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 2) Extend 0001.reports with 0002 operational columns (no rewrite of 0001)
-- -----------------------------------------------------------------------------
ALTER TABLE reports ADD COLUMN IF NOT EXISTS district_id UUID REFERENCES districts(district_id);
ALTER TABLE reports ADD COLUMN IF NOT EXISTS sector_id UUID REFERENCES sectors(sector_id);
ALTER TABLE reports ADD COLUMN IF NOT EXISTS service_code TEXT REFERENCES services(service_code);
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r9 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r8 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r10 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS client_generated_id UUID;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS duplicate_of_report_id UUID REFERENCES reports(id);
ALTER TABLE reports ADD COLUMN IF NOT EXISTS needs_boundary_review BOOLEAN;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS sector_resolved BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS cross_district BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS affected_households INTEGER;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS severity SMALLINT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS description_sanitized TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS location_source TEXT NOT NULL DEFAULT 'manual'
  CHECK (location_source IN ('gps','manual','landmark'));
ALTER TABLE reports ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS received_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE reports ADD COLUMN IF NOT EXISTS first_observed_at TIMESTAMPTZ;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

-- Backfill aliases from 0001 columns for existing rows
UPDATE reports SET created_at = created_at_device WHERE created_at IS NULL;
UPDATE reports SET client_generated_id = id WHERE client_generated_id IS NULL;
UPDATE reports SET h3_r9 = h3_r9_cell WHERE h3_r9 IS NULL AND h3_r9_cell IS NOT NULL;
UPDATE reports SET affected_households = households_affected WHERE affected_households IS NULL;
UPDATE reports SET needs_boundary_review = (status = 'needs_boundary_review') WHERE needs_boundary_review IS NULL;
UPDATE reports SET severity = CASE severity_level WHEN 'urgent' THEN 4 WHEN 'medium' THEN 2 ELSE 1 END
WHERE severity IS NULL;
UPDATE reports SET service_code = CASE category WHEN 'infra' THEN 'roads' ELSE category END
WHERE service_code IS NULL;

CREATE INDEX IF NOT EXISTS idx_reports_tenant_time_2 ON reports (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_reports_h3r9_2 ON reports (tenant_id, district_id, service_code, h3_r9, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_reports_status_2 ON reports (tenant_id, status, created_at DESC);

-- Personal contact data isolated (never exposed to public/moderator/expert)
CREATE TABLE IF NOT EXISTS reporter_contacts (
  reporter_contact_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id UUID NOT NULL UNIQUE REFERENCES reports(id) ON DELETE CASCADE,
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  phone_encrypted BYTEA,            -- encrypted at rest/app layer
  contact_channel TEXT CHECK (contact_channel IN ('sms','whatsapp','voice','none')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- 3) Hash-chained append-only audit log (extends 0001.report_audit_log)
-- -----------------------------------------------------------------------------
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam';
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS district_id UUID;
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS stream_key TEXT;
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS seq_no BIGINT;
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS event_type TEXT;
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS actor_subject_hash TEXT;
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS payload_json JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS prev_event_hash CHAR(64);
ALTER TABLE report_audit_log ADD COLUMN IF NOT EXISTS event_hash CHAR(64);

UPDATE report_audit_log SET stream_key = 'report:' || report_id::text WHERE stream_key IS NULL OR stream_key = '';
UPDATE report_audit_log SET seq_no = seq WHERE seq_no IS NULL;
UPDATE report_audit_log SET event_type = action WHERE event_type IS NULL;
UPDATE report_audit_log SET payload_json = payload WHERE payload_json = '{}'::jsonb AND payload IS NOT NULL;
UPDATE report_audit_log SET prev_event_hash = LEFT(prev_hash, 64)::char(64) WHERE prev_event_hash IS NULL;
UPDATE report_audit_log SET event_hash = LEFT(entry_hash, 64)::char(64) WHERE event_hash IS NULL;

ALTER TABLE report_audit_log ALTER COLUMN stream_key SET NOT NULL;
ALTER TABLE report_audit_log ALTER COLUMN event_type SET NOT NULL;
ALTER TABLE report_audit_log ALTER COLUMN event_hash SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_report_audit_stream_seq ON report_audit_log (tenant_id, stream_key, seq_no);
CREATE INDEX IF NOT EXISTS idx_report_audit_report_2 ON report_audit_log (tenant_id, report_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_report_audit_stream_2 ON report_audit_log (tenant_id, stream_key, seq_no);

-- Append-only guard
CREATE OR REPLACE FUNCTION prevent_report_audit_mutation() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'report_audit_log is append-only';
END;
$$;

DROP TRIGGER IF EXISTS trg_report_audit_no_update ON report_audit_log;
CREATE TRIGGER trg_report_audit_no_update
BEFORE UPDATE OR DELETE ON report_audit_log
FOR EACH ROW EXECUTE FUNCTION prevent_report_audit_mutation();

-- SHA-256 hash computation
CREATE OR REPLACE FUNCTION compute_report_audit_hash(
  p_tenant_id TEXT,
  p_stream_key TEXT,
  p_seq_no BIGINT,
  p_event_type TEXT,
  p_actor_role TEXT,
  p_actor_subject_hash TEXT,
  p_report_id UUID,
  p_payload_json JSONB,
  p_prev_event_hash TEXT,
  p_created_at TIMESTAMPTZ
) RETURNS CHAR(64)
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT encode(
    digest(
      concat_ws('|',
        COALESCE(p_tenant_id,''),
        p_stream_key,
        p_seq_no::text,
        p_event_type,
        p_actor_role,
        COALESCE(p_actor_subject_hash,''),
        COALESCE(p_report_id::text,''),
        COALESCE(p_payload_json::text,'{}'),
        COALESCE(p_prev_event_hash,''),
        to_char(p_created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
      ),
      'sha256'
    ),
    'hex'
  )::char(64);
$$;

-- Automatic trigger: assigns seq/hash/prev hash when inserting audit row
CREATE OR REPLACE FUNCTION report_audit_set_hash() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  v_prev_hash CHAR(64);
  v_seq BIGINT;
BEGIN
  IF NEW.stream_key IS NULL OR NEW.stream_key = '' THEN
    NEW.stream_key := 'report:' || COALESCE(NEW.report_id::text, 'system');
  END IF;
  IF NEW.created_at IS NULL THEN
    NEW.created_at := now();
  END IF;
  IF NEW.tenant_id IS NULL OR NEW.tenant_id = '' THEN
    NEW.tenant_id := 'cairo_dar_el_salam';
  END IF;
  IF NEW.event_type IS NULL OR NEW.event_type = '' THEN
    NEW.event_type := COALESCE(NEW.action, 'report_created');
  END IF;

  -- Serialize per stream
  PERFORM pg_advisory_xact_lock(hashtext(NEW.tenant_id || ':' || NEW.stream_key));

  SELECT a.event_hash, a.seq_no INTO v_prev_hash, v_seq
  FROM report_audit_log a
  WHERE a.tenant_id = NEW.tenant_id AND a.stream_key = NEW.stream_key
  ORDER BY a.seq_no DESC
  LIMIT 1;

  NEW.prev_event_hash := v_prev_hash;
  NEW.seq_no := COALESCE(v_seq, 0) + 1;
  NEW.event_hash := compute_report_audit_hash(
    NEW.tenant_id, NEW.stream_key, NEW.seq_no, NEW.event_type, NEW.actor_role,
    NEW.actor_subject_hash, NEW.report_id, NEW.payload_json, NEW.prev_event_hash, NEW.created_at
  );

  -- Keep 0001 legacy audit columns consistent
  NEW.action := NEW.event_type;
  NEW.payload := NEW.payload_json;
  NEW.prev_hash := COALESCE(NEW.prev_event_hash::text, '');
  NEW.entry_hash := NEW.event_hash::text;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_report_audit_set_hash ON report_audit_log;
CREATE TRIGGER trg_report_audit_set_hash
BEFORE INSERT ON report_audit_log
FOR EACH ROW EXECUTE FUNCTION report_audit_set_hash();

-- Verification functions (default args allow verify_audit_chain())
CREATE OR REPLACE FUNCTION verify_audit_chain(p_tenant_id TEXT DEFAULT NULL, p_stream_key TEXT DEFAULT NULL)
RETURNS TABLE(seq_no BIGINT, ok BOOLEAN, expected_hash CHAR(64), stored_hash CHAR(64), prev_hash CHAR(64))
LANGUAGE sql
AS $$
  WITH ordered AS (
    SELECT e.*, LAG(e.event_hash) OVER (ORDER BY e.seq_no) AS calc_prev
    FROM report_audit_log e
    WHERE (p_tenant_id IS NULL OR e.tenant_id = p_tenant_id)
      AND (p_stream_key IS NULL OR e.stream_key = p_stream_key)
  )
  SELECT
    o.seq_no,
    (
      o.event_hash = compute_report_audit_hash(
        o.tenant_id, o.stream_key, o.seq_no, o.event_type, o.actor_role,
        o.actor_subject_hash, o.report_id, o.payload_json, o.prev_event_hash, o.created_at
      )
      AND COALESCE(o.prev_event_hash,'') = COALESCE(o.calc_prev,'')
    ) AS ok,
    compute_report_audit_hash(
      o.tenant_id, o.stream_key, o.seq_no, o.event_type, o.actor_role,
      o.actor_subject_hash, o.report_id, o.payload_json, o.prev_event_hash, o.created_at
    ) AS expected_hash,
    o.event_hash AS stored_hash,
    o.prev_event_hash
  FROM ordered o
  ORDER BY o.seq_no;
$$;

CREATE OR REPLACE FUNCTION verify_audit_chain_tenant(p_tenant_id TEXT DEFAULT NULL)
RETURNS TABLE(stream_key TEXT, total_events BIGINT, invalid_events BIGINT)
LANGUAGE sql AS $$
  SELECT s.stream_key,
         COUNT(*)::bigint AS total_events,
         COUNT(*) FILTER (WHERE NOT v.ok)::bigint AS invalid_events
  FROM (SELECT DISTINCT e.stream_key FROM report_audit_log e WHERE p_tenant_id IS NULL OR e.tenant_id = p_tenant_id) s
  JOIN LATERAL verify_audit_chain(p_tenant_id, s.stream_key) v ON true
  GROUP BY s.stream_key
  ORDER BY invalid_events DESC, s.stream_key;
$$;

-- -----------------------------------------------------------------------------
-- 4) Auto-audit on report inserts / status changes
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION audit_report_insert() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO report_audit_log (
    tenant_id, district_id, report_id, stream_key, event_type, actor_role, actor_subject_hash, payload_json
  ) VALUES (
    NEW.tenant_id,
    NEW.district_id,
    NEW.id,
    'report:' || NEW.id::text,
    'report_created',
    'citizen',
    NEW.reporter_hash,
    jsonb_build_object(
      'service_code', COALESCE(NEW.service_code, NEW.category),
      'status', NEW.status,
      'severity', COALESCE(NEW.severity, 2),
      'h3_r9', COALESCE(NEW.h3_r9, NEW.h3_r9_cell),
      'needs_boundary_review', COALESCE(NEW.needs_boundary_review, false)
    )
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_report_insert ON reports;
CREATE TRIGGER trg_audit_report_insert
AFTER INSERT ON reports
FOR EACH ROW EXECUTE FUNCTION audit_report_insert();

CREATE OR REPLACE FUNCTION audit_report_status_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    INSERT INTO report_audit_log (
      tenant_id, district_id, report_id, stream_key, event_type, actor_role, actor_subject_hash, payload_json
    ) VALUES (
      NEW.tenant_id,
      NEW.district_id,
      NEW.id,
      'report:' || NEW.id::text,
      'status_changed',
      COALESCE(NULLIF(current_setting('app.role', true), ''), 'system'),
      COALESCE(current_setting('app.subject_hash', true), NULL),
      jsonb_build_object('from', OLD.status, 'to', NEW.status)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_report_status_change ON reports;
CREATE TRIGGER trg_audit_report_status_change
AFTER UPDATE ON reports
FOR EACH ROW EXECUTE FUNCTION audit_report_status_change();

-- -----------------------------------------------------------------------------
-- 5) Crisis events (major incidents) + H3 aggregation + k-anonymity
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS crisis_events (
  crisis_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  district_id UUID NOT NULL REFERENCES districts(district_id),
  sector_id UUID REFERENCES sectors(sector_id),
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

CREATE INDEX IF NOT EXISTS idx_crisis_active ON crisis_events (tenant_id, district_id, status, service_code, last_update_at DESC);
CREATE INDEX IF NOT EXISTS idx_crisis_h3 ON crisis_events (tenant_id, h3_r9, service_code, status);

CREATE TABLE IF NOT EXISTS crisis_affected_confirmations (
  confirmation_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  crisis_id UUID NOT NULL REFERENCES crisis_events(crisis_id) ON DELETE CASCADE,
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  day_bucket DATE NOT NULL DEFAULT (CURRENT_DATE),
  device_pseudonym_hash CHAR(64) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (crisis_id, device_pseudonym_hash, day_bucket) -- idempotent per device/day
);

CREATE TABLE IF NOT EXISTS street_profiles (
  street_id UUID PRIMARY KEY,
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  district_id UUID NOT NULL REFERENCES districts(district_id),
  street_name_ar TEXT,
  population_weight NUMERIC(4,3) NOT NULL DEFAULT 0.500 CHECK (population_weight BETWEEN 0 AND 1),
  sensitivity_weight NUMERIC(4,3) NOT NULL DEFAULT 0.300 CHECK (sensitivity_weight BETWEEN 0 AND 1),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION crisis_confirmation_bump() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE crisis_events
  SET affected_count_agg = affected_count_agg + 1,
      last_update_at = now()
  WHERE crisis_id = NEW.crisis_id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_crisis_confirmation_bump ON crisis_affected_confirmations;
CREATE TRIGGER trg_crisis_confirmation_bump
AFTER INSERT ON crisis_affected_confirmations
FOR EACH ROW EXECUTE FUNCTION crisis_confirmation_bump();

-- H3 / sector aggregation for crisis detection (k-anonymity enforced)
CREATE OR REPLACE VIEW v_h3_crisis_aggregation AS
SELECT
  r.tenant_id,
  r.district_id,
  COALESCE(r.h3_r9, r.h3_r9_cell) AS h3_r9,
  COALESCE(r.service_code, r.category) AS service_code,
  COUNT(*)::int AS reports_2h,
  COUNT(DISTINCT r.reporter_hash)::int AS distinct_reporters_2h,
  AVG(CASE WHEN r.status NOT IN ('rejected','closed') THEN 1 ELSE 0 END)::numeric(4,3) AS trusted_signal_ratio,
  (COUNT(DISTINCT r.reporter_hash) >= 3 AND COUNT(*) >= 3) AS k_anonymity_ok
FROM reports r
WHERE r.created_at >= now() - interval '2 hours'
  AND r.duplicate_of_report_id IS NULL
  AND COALESCE(r.h3_r9, r.h3_r9_cell) IS NOT NULL
  AND COALESCE(r.needs_boundary_review, false) = false
GROUP BY r.tenant_id, r.district_id, COALESCE(r.h3_r9, r.h3_r9_cell), COALESCE(r.service_code, r.category);

CREATE OR REPLACE VIEW v_crisis_candidates AS
SELECT *
FROM v_h3_crisis_aggregation
WHERE k_anonymity_ok = true
  AND distinct_reporters_2h >= 10
  AND trusted_signal_ratio >= 0.600
  AND (
    reports_2h >= 15
    OR (service_code = 'gas' AND reports_2h >= 5)
  );

CREATE OR REPLACE VIEW v_public_crisis_cards AS
SELECT
  c.crisis_id,
  c.tenant_id,
  c.district_id,
  c.service_code,
  c.status,
  c.title_ar,
  c.summary_ar,
  c.safety_guidance_ar,
  c.affected_count_agg,
  c.last_update_at,
  CASE WHEN c.k_anonymity_ok THEN c.h3_r9 ELSE NULL END AS h3_r9_public
FROM crisis_events c
WHERE c.status IN ('active','escalated','contained')
  AND c.k_anonymity_ok = true;

-- -----------------------------------------------------------------------------
-- 6) SLA / dynamic priority engine
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION calculate_dynamic_priority(
  p_affected_households INTEGER,
  p_safety_risk INTEGER,
  p_created_at TIMESTAMPTZ,
  p_sla_hours INTEGER,
  p_repeat_ratio NUMERIC DEFAULT 0,
  p_proximity NUMERIC DEFAULT 0,
  p_volume INTEGER DEFAULT 1
) RETURNS TABLE(priority_score NUMERIC(6,2), priority_level TEXT)
LANGUAGE sql
STABLE
AS $$
  WITH inputs AS (
    SELECT
      GREATEST(0, COALESCE(p_affected_households, 1))::numeric AS h,
      LEAST(4, GREATEST(1, COALESCE(p_safety_risk, 2)))::int AS s,
      GREATEST(0, EXTRACT(EPOCH FROM (now() - COALESCE(p_created_at, now()))) / 3600.0)::numeric AS t_open,
      GREATEST(1, COALESCE(p_sla_hours, 72))::numeric AS sla_h,
      LEAST(1, GREATEST(0, COALESCE(p_repeat_ratio, 0)))::numeric AS r,
      LEAST(1, GREATEST(0, COALESCE(p_proximity, 0)))::numeric AS p,
      GREATEST(1, COALESCE(p_volume, 1))::numeric AS v
  ),
  calc AS (
    SELECT
      LEAST(1, LN(1+h)/LN(201)) AS impact_h,
      CASE s WHEN 1 THEN 0.15 WHEN 2 THEN 0.40 WHEN 3 THEN 0.70 ELSE 1.00 END::numeric AS safety,
      (1 - EXP(-0.35 * GREATEST(0, (t_open - sla_h) / sla_h)))::numeric AS time_decay,
      LEAST(1, LN(1+v)/LN(51)) AS volume,
      r, p, s
    FROM inputs
  )
  SELECT
    ROUND((100 * (0.28*impact_h + 0.30*safety + 0.18*time_decay + 0.10*p + 0.08*r + 0.06*volume))::numeric, 2) AS priority_score,
    CASE
      WHEN s = 4 THEN 'urgent'
      WHEN (100 * (0.28*impact_h + 0.30*safety + 0.18*time_decay + 0.10*p + 0.08*r + 0.06*volume)) >= 70 THEN 'urgent'
      WHEN (100 * (0.28*impact_h + 0.30*safety + 0.18*time_decay + 0.10*p + 0.08*r + 0.06*volume)) >= 40 THEN 'medium'
      ELSE 'low'
    END AS priority_level
  FROM calc;
$$;

CREATE OR REPLACE VIEW v_report_priority_sla AS
SELECT
  r.id AS report_id,
  r.tenant_id,
  r.district_id,
  r.sector_id,
  COALESCE(r.service_code, r.category) AS service_code,
  r.status,
  COALESCE(r.severity, 2) AS severity,
  COALESCE(r.affected_households, r.households_affected) AS affected_households,
  COALESCE(r.h3_r9, r.h3_r9_cell) AS h3_r9,
  r.created_at,
  COALESCE(s.default_sla_hours, 72) AS sla_hours,
  ROUND((EXTRACT(EPOCH FROM (now() - r.created_at))/3600.0)::numeric, 2) AS open_hours,
  GREATEST(0, ROUND(((EXTRACT(EPOCH FROM (now() - r.created_at))/3600.0) - COALESCE(s.default_sla_hours,72))::numeric, 2)) AS sla_breach_hours,
  p.priority_score,
  p.priority_level
FROM reports r
LEFT JOIN services s ON s.service_code = COALESCE(r.service_code, r.category)
LEFT JOIN LATERAL calculate_dynamic_priority(
  COALESCE(r.affected_households, r.households_affected),
  COALESCE(r.severity, 2),
  r.created_at,
  COALESCE(s.default_sla_hours, 72),
  0::numeric,
  0::numeric,
  1
) p ON true
WHERE r.duplicate_of_report_id IS NULL;

-- -----------------------------------------------------------------------------
-- 7) Composite Street Stress Index (CSSI) - aggregated, k-anonymity guarded
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_street_stress_index AS
WITH base AS (
  SELECT
    r.tenant_id,
    r.district_id,
    COALESCE(r.sector_id::text, COALESCE(r.h3_r9, r.h3_r9_cell), 'unknown') AS street_group_id,
    date_trunc('month', r.created_at) AS month_bucket,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'sewage')::float AS sewage_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'water')::float AS water_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) IN ('electricity'))::float AS electric_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'gas')::float AS gas_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) IN ('roads','infra','lighting','waste'))::float AS mobility_cnt,
    AVG(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.resolved_at, now()) - r.created_at))/3600.0 - COALESCE(s.default_sla_hours,72)))::float AS avg_breach_hours,
    COUNT(DISTINCT r.reporter_hash)::int AS reporters
  FROM reports r
  LEFT JOIN services s ON s.service_code = COALESCE(r.service_code, r.category)
  WHERE r.duplicate_of_report_id IS NULL
    AND COALESCE(r.needs_boundary_review, false) = false
  GROUP BY 1,2,3,4
),
norm AS (
  SELECT *,
    MAX(sewage_cnt) OVER (PARTITION BY tenant_id, district_id, month_bucket) AS max_sewage,
    MAX(water_cnt) OVER (PARTITION BY tenant_id, district_id, month_bucket) AS max_water,
    MAX(electric_cnt) OVER (PARTITION BY tenant_id, district_id, month_bucket) AS max_electric,
    MAX(gas_cnt) OVER (PARTITION BY tenant_id, district_id, month_bucket) AS max_gas,
    MAX(mobility_cnt) OVER (PARTITION BY tenant_id, district_id, month_bucket) AS max_mobility,
    MAX(avg_breach_hours) OVER (PARTITION BY tenant_id, district_id, month_bucket) AS max_breach
  FROM base
),
scored AS (
  SELECT
    n.*,
    COALESCE(sp.population_weight, 0.5) AS D,
    COALESCE(sp.sensitivity_weight, 0.3) AS V,
    (0.35*COALESCE(sewage_cnt/NULLIF(max_sewage,0),0)
    +0.25*COALESCE(water_cnt/NULLIF(max_water,0),0)
    +0.25*COALESCE(electric_cnt/NULLIF(max_electric,0),0)
    +0.15*COALESCE(gas_cnt/NULLIF(max_gas,0),0)) AS U,
    COALESCE(mobility_cnt/NULLIF(max_mobility,0),0) AS M,
    COALESCE(avg_breach_hours/NULLIF(max_breach,0),0) AS O
  FROM norm n
  LEFT JOIN street_profiles sp ON sp.street_id::text = n.street_group_id
)
SELECT
  tenant_id,
  district_id,
  street_group_id,
  month_bucket,
  ROUND((100*(0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V))::numeric, 2) AS cssi,
  CASE
    WHEN 100*(0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V) >= 70 THEN 'high'
    WHEN 100*(0.40*U + 0.20*M + 0.15*D + 0.15*O + 0.10*V) >= 40 THEN 'medium'
    ELSE 'low'
  END AS stress_level,
  reporters
FROM scored
WHERE reporters >= 3; -- k-anonymity guard

-- -----------------------------------------------------------------------------
-- 8) RLS: prevent leakage of reporter_hash / personal contacts
-- -----------------------------------------------------------------------------
ALTER TABLE reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE administrative_zones ENABLE ROW LEVEL SECURITY;
ALTER TABLE streets ENABLE ROW LEVEL SECURITY;
ALTER TABLE authorities ENABLE ROW LEVEL SECURITY;
ALTER TABLE reporter_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE report_audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE crisis_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE crisis_affected_confirmations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tenant_isolation ON reports;
DROP POLICY IF EXISTS reports_public_insert ON reports;
DROP POLICY IF EXISTS reports_citizen_select_own ON reports;
DROP POLICY IF EXISTS reports_ops_select ON reports;
DROP POLICY IF EXISTS reports_ops_update ON reports;
DROP POLICY IF EXISTS reporter_contacts_admin_only ON reporter_contacts;
DROP POLICY IF EXISTS reporter_contacts_admin_insert ON reporter_contacts;
DROP POLICY IF EXISTS audit_admin_read ON report_audit_log;
DROP POLICY IF EXISTS audit_system_insert ON report_audit_log;
DROP POLICY IF EXISTS crisis_public_read ON crisis_events;
DROP POLICY IF EXISTS crisis_ops_write ON crisis_events;
DROP POLICY IF EXISTS crisis_confirm_insert ON crisis_affected_confirmations;

CREATE POLICY reports_public_insert ON reports
FOR INSERT
WITH CHECK (
  tenant_id IS NOT NULL
  AND (current_setting('app.role', true) IN ('citizen','artisan','anon','authenticated','service_role','admin','moderator') OR current_setting('app.role', true) = '')
);

CREATE POLICY reports_citizen_select_own ON reports
FOR SELECT
USING (
  current_setting('app.role', true) IN ('citizen','artisan')
  AND reporter_hash IS NOT NULL
  AND reporter_hash = current_setting('app.subject_hash', true)
);

CREATE POLICY reports_ops_select ON reports
FOR SELECT
USING (
  current_setting('app.role', true) IN ('moderator','authority','expert','admin','auditor','service_role')
  AND (current_setting('app.tenant_id', true) = '' OR tenant_id = current_setting('app.tenant_id', true))
);

CREATE POLICY reports_ops_update ON reports
FOR UPDATE
USING (
  current_setting('app.role', true) IN ('moderator','authority','admin','service_role')
  AND (current_setting('app.tenant_id', true) = '' OR tenant_id = current_setting('app.tenant_id', true))
)
WITH CHECK (
  (current_setting('app.tenant_id', true) = '' OR tenant_id = current_setting('app.tenant_id', true))
);

CREATE POLICY reporter_contacts_admin_only ON reporter_contacts
FOR SELECT
USING (current_setting('app.role', true) IN ('admin','service_role'));

CREATE POLICY reporter_contacts_admin_insert ON reporter_contacts
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin','service_role','citizen','anon','authenticated',''));

CREATE POLICY audit_admin_read ON report_audit_log
FOR SELECT
USING (current_setting('app.role', true) IN ('admin','auditor','service_role'));

CREATE POLICY audit_system_insert ON report_audit_log
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin','moderator','authority','system','service_role','citizen','anon','authenticated',''));

CREATE POLICY crisis_public_read ON crisis_events
FOR SELECT
USING (status IN ('active','escalated','contained','resolved') AND k_anonymity_ok = true);

CREATE POLICY crisis_ops_write ON crisis_events
FOR ALL
USING (current_setting('app.role', true) IN ('moderator','admin','authority','service_role'))
WITH CHECK (current_setting('app.role', true) IN ('moderator','admin','authority','service_role'));

CREATE POLICY crisis_confirm_insert ON crisis_affected_confirmations
FOR INSERT
WITH CHECK (true);

-- Safe public projections (exclude reporter_hash and exact personal location)
CREATE OR REPLACE VIEW v_reports_public_safe AS
SELECT
  r.id AS report_id,
  r.tenant_id,
  r.district_id,
  r.sector_id,
  COALESCE(r.service_code, r.category) AS service_code,
  r.status,
  COALESCE(r.severity, 2) AS severity,
  COALESCE(r.affected_households, r.households_affected) AS affected_households,
  COALESCE(r.h3_r9, r.h3_r9_cell) AS h3_r9,
  date_trunc('hour', r.created_at) AS created_hour,
  r.resolved_at,
  COALESCE(r.needs_boundary_review, false) AS needs_boundary_review
FROM reports r
WHERE r.duplicate_of_report_id IS NULL;

REVOKE ALL ON TABLE reports FROM anon, authenticated;
REVOKE ALL ON TABLE reporter_contacts FROM anon, authenticated;
REVOKE ALL ON TABLE report_audit_log FROM anon, authenticated;
REVOKE ALL ON TABLE crisis_affected_confirmations FROM anon, authenticated;
GRANT SELECT ON v_reports_public_safe TO anon, authenticated;
GRANT SELECT ON v_public_crisis_cards TO anon, authenticated;
GRANT SELECT ON v_street_stress_index TO anon, authenticated;
GRANT SELECT ON v_street_service_summary TO anon, authenticated;
GRANT INSERT ON reports TO anon, authenticated;

COMMIT;
