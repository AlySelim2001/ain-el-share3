-- 0002_h3_audit_crisis_sla.sql
-- Ain El Share3 (Dar El Salam) — H3 aggregation, hash-chained audit, crisis mode, SLA/stress engine
-- Depends conceptually on 0001 baseline; written defensively with IF NOT EXISTS / ADD COLUMN IF NOT EXISTS.
-- Privacy: no PII in public views; k-anonymity >= 3; reporter identifiers stored as hashes only.

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS postgis;
-- CREATE EXTENSION IF NOT EXISTS h3; -- enable when h3-pg is available

-- -----------------------------------------------------------------------------
-- Minimal baseline tables (safe if 0001 exists later/different). 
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
  service_code TEXT PRIMARY KEY CHECK (service_code IN ('electricity','water','sewage','gas','roads','lighting','waste','other')),
  name_ar TEXT NOT NULL,
  default_sla_hours INTEGER NOT NULL DEFAULT 72
);

INSERT INTO services (service_code, name_ar, default_sla_hours) VALUES
  ('electricity','كهرباء',24),
  ('water','مياه',24),
  ('sewage','صرف صحي',24),
  ('gas','غاز',4),
  ('roads','طرق',168),
  ('lighting','إنارة',72),
  ('waste','نظافة',48),
  ('other','أخرى',72)
ON CONFLICT (service_code) DO NOTHING;

CREATE TABLE IF NOT EXISTS reports (
  report_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID REFERENCES tenants(tenant_id),
  district_id UUID REFERENCES districts(district_id),
  sector_id UUID REFERENCES sectors(sector_id),
  client_generated_id UUID,
  reporter_hash TEXT, -- SHA-256/salted hash only; NEVER raw PII
  service_code TEXT REFERENCES services(service_code),
  status TEXT NOT NULL DEFAULT 'received' CHECK (status IN ('draft','received','under_review','referred','in_progress','resolved','closed','rejected','duplicate')),
  severity SMALLINT NOT NULL DEFAULT 2 CHECK (severity BETWEEN 1 AND 4),
  affected_households INTEGER CHECK (affected_households IS NULL OR affected_households BETWEEN 0 AND 5000),
  description_sanitized TEXT,
  location_point geometry(Point,4326), -- restricted by RLS; public must not see
  location_source TEXT NOT NULL DEFAULT 'manual' CHECK (location_source IN ('gps','manual','landmark')),
  h3_r8 TEXT,
  h3_r9 TEXT,
  h3_r10 TEXT,
  needs_boundary_review BOOLEAN NOT NULL DEFAULT false,
  sector_resolved BOOLEAN NOT NULL DEFAULT true,
  cross_district BOOLEAN NOT NULL DEFAULT false,
  duplicate_of_report_id UUID REFERENCES reports(report_id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  first_observed_at TIMESTAMPTZ,
  resolved_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (tenant_id, client_generated_id)
);

-- Ensure requested columns exist when reports pre-existed.
ALTER TABLE reports ADD COLUMN IF NOT EXISTS reporter_hash TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r9 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS h3_r8 TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS needs_boundary_review BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS sector_resolved BOOLEAN NOT NULL DEFAULT true;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS cross_district BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS affected_households INTEGER;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS severity SMALLINT NOT NULL DEFAULT 2;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS service_code TEXT;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS tenant_id UUID;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS district_id UUID;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS sector_id UUID;
ALTER TABLE reports ADD COLUMN IF NOT EXISTS resolved_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_reports_tenant_time ON reports (tenant_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_reports_h3r9 ON reports (tenant_id, district_id, service_code, h3_r9, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_reports_status ON reports (tenant_id, status, created_at DESC);

-- Personal contact data isolated (never exposed to public/moderator/expert)
CREATE TABLE IF NOT EXISTS reporter_contacts (
  reporter_contact_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  report_id UUID NOT NULL UNIQUE REFERENCES reports(report_id) ON DELETE CASCADE,
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  phone_encrypted BYTEA,            -- encrypted at rest/app layer
  contact_channel TEXT CHECK (contact_channel IN ('sms','whatsapp','voice','none')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- Hash-chained audit log (append-only) for reports + sensitive events
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS report_audit_log (
  audit_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL,
  district_id UUID,
  report_id UUID REFERENCES reports(report_id) ON DELETE RESTRICT,
  stream_key TEXT NOT NULL, -- e.g. report:<uuid>
  seq_no BIGINT NOT NULL,
  event_type TEXT NOT NULL CHECK (event_type IN (
    'report_created','report_updated','report_merged','status_changed','expert_decision',
    'crisis_activated','crisis_resolved','role_changed','export_generated','contact_accessed'
  )),
  actor_role TEXT NOT NULL CHECK (actor_role IN ('citizen','artisan','expert','moderator','authority','admin','auditor','system')),
  actor_subject_hash TEXT, -- hash only
  payload_json JSONB NOT NULL DEFAULT '{}'::jsonb, -- sanitized, no PII
  prev_event_hash CHAR(64),
  event_hash CHAR(64) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_report_audit_stream_seq UNIQUE (tenant_id, stream_key, seq_no),
  CONSTRAINT uq_report_audit_hash UNIQUE (tenant_id, stream_key, event_hash)
);

CREATE INDEX IF NOT EXISTS idx_report_audit_report ON report_audit_log (tenant_id, report_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_report_audit_stream ON report_audit_log (tenant_id, stream_key, seq_no);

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
  p_tenant_id UUID,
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
        p_tenant_id::text,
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

  -- Serialize per stream
  PERFORM pg_advisory_xact_lock(hashtext(NEW.tenant_id::text || ':' || NEW.stream_key));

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
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_report_audit_set_hash ON report_audit_log;
CREATE TRIGGER trg_report_audit_set_hash
BEFORE INSERT ON report_audit_log
FOR EACH ROW EXECUTE FUNCTION report_audit_set_hash();

-- Verification function
CREATE OR REPLACE FUNCTION verify_audit_chain(p_tenant_id UUID, p_stream_key TEXT)
RETURNS TABLE(seq_no BIGINT, ok BOOLEAN, expected_hash CHAR(64), stored_hash CHAR(64), prev_hash CHAR(64))
LANGUAGE sql
AS $$
  WITH ordered AS (
    SELECT e.*, LAG(e.event_hash) OVER (ORDER BY e.seq_no) AS calc_prev
    FROM report_audit_log e
    WHERE e.tenant_id = p_tenant_id AND e.stream_key = p_stream_key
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

-- Convenience: verify whole tenant (summary)
CREATE OR REPLACE FUNCTION verify_audit_chain_tenant(p_tenant_id UUID)
RETURNS TABLE(stream_key TEXT, total_events BIGINT, invalid_events BIGINT)
LANGUAGE sql AS $$
  SELECT s.stream_key,
         COUNT(*)::bigint AS total_events,
         COUNT(*) FILTER (WHERE NOT v.ok)::bigint AS invalid_events
  FROM (SELECT DISTINCT stream_key FROM report_audit_log WHERE tenant_id = p_tenant_id) s
  JOIN LATERAL verify_audit_chain(p_tenant_id, s.stream_key) v ON true
  GROUP BY s.stream_key
  ORDER BY invalid_events DESC, s.stream_key;
$$;

-- -----------------------------------------------------------------------------
-- Auto-audit on report inserts / status changes
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION audit_report_insert() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO report_audit_log (
    tenant_id, district_id, report_id, stream_key, event_type, actor_role, actor_subject_hash, payload_json
  ) VALUES (
    NEW.tenant_id,
    NEW.district_id,
    NEW.report_id,
    'report:' || NEW.report_id::text,
    'report_created',
    'citizen',
    NEW.reporter_hash,
    jsonb_build_object(
      'service_code', NEW.service_code,
      'status', NEW.status,
      'severity', NEW.severity,
      'h3_r9', NEW.h3_r9,
      'needs_boundary_review', NEW.needs_boundary_review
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
      NEW.report_id,
      'report:' || NEW.report_id::text,
      'status_changed',
      COALESCE(current_setting('app.role', true), 'system'),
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
-- Crisis events (major incidents) + H3 aggregation + k-anonymity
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
  device_pseudonym_hash CHAR(64) NOT NULL, -- H(crisis_id + device_pseudonym + day_salt) or hashed device pseudonym
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (crisis_id, device_pseudonym_hash, day_bucket) -- idempotent per device/day
);

CREATE TABLE IF NOT EXISTS street_profiles (
  street_id UUID PRIMARY KEY, -- references streets.street_id when available
  tenant_id UUID NOT NULL REFERENCES tenants(tenant_id),
  district_id UUID NOT NULL REFERENCES districts(district_id),
  street_name_ar TEXT,
  population_weight NUMERIC(4,3) NOT NULL DEFAULT 0.500 CHECK (population_weight BETWEEN 0 AND 1),
  sensitivity_weight NUMERIC(4,3) NOT NULL DEFAULT 0.300 CHECK (sensitivity_weight BETWEEN 0 AND 1),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Increment aggregate counter when a unique confirmation arrives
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
  r.h3_r9,
  r.service_code,
  COUNT(*)::int AS reports_2h,
  COUNT(DISTINCT r.reporter_hash)::int AS distinct_reporters_2h,
  AVG(CASE WHEN r.status NOT IN ('rejected','duplicate') THEN 1 ELSE 0 END)::numeric(4,3) AS trusted_signal_ratio,
  (COUNT(DISTINCT r.reporter_hash) >= 3 AND COUNT(*) >= 3) AS k_anonymity_ok
FROM reports r
WHERE r.created_at >= now() - interval '2 hours'
  AND r.duplicate_of_report_id IS NULL
  AND r.h3_r9 IS NOT NULL
  AND r.needs_boundary_review = false
GROUP BY r.tenant_id, r.district_id, r.h3_r9, r.service_code;

-- Candidate detection (does not expose raw rows; to be used by service role)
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

-- Public-safe crisis card view (no PII, only aggregated scope)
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
-- SLA / dynamic priority engine
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION calculate_dynamic_priority(
  p_affected_households INTEGER,
  p_safety_risk SMALLINT,
  p_created_at TIMESTAMPTZ,
  p_sla_hours INTEGER,
  p_repeat_ratio NUMERIC DEFAULT 0, -- 0..1
  p_proximity NUMERIC DEFAULT 0,   -- 0..1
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
  r.report_id,
  r.tenant_id,
  r.district_id,
  r.sector_id,
  r.service_code,
  r.status,
  r.severity,
  r.affected_households,
  r.h3_r9,
  r.created_at,
  COALESCE(s.default_sla_hours, 72) AS sla_hours,
  ROUND((EXTRACT(EPOCH FROM (now() - r.created_at))/3600.0)::numeric, 2) AS open_hours,
  GREATEST(0, ROUND(((EXTRACT(EPOCH FROM (now() - r.created_at))/3600.0) - COALESCE(s.default_sla_hours,72))::numeric, 2)) AS sla_breach_hours,
  p.priority_score,
  p.priority_level
FROM reports r
LEFT JOIN services s ON s.service_code = r.service_code
LEFT JOIN LATERAL calculate_dynamic_priority(
  r.affected_households,
  r.severity,
  r.created_at,
  COALESCE(s.default_sla_hours, 72),
  0::numeric,
  0::numeric,
  1
) p ON true
WHERE r.duplicate_of_report_id IS NULL;

-- -----------------------------------------------------------------------------
-- Composite Street Stress Index (CSSI) - aggregated, k-anonymity guarded
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_street_stress_index AS
WITH base AS (
  SELECT
    r.tenant_id,
    r.district_id,
    COALESCE(r.sector_id::text, 'unknown') AS street_group_id, -- replace with street_id when available
    date_trunc('month', r.created_at) AS month_bucket,
    COUNT(*) FILTER (WHERE r.service_code = 'sewage')::float AS sewage_cnt,
    COUNT(*) FILTER (WHERE r.service_code = 'water')::float AS water_cnt,
    COUNT(*) FILTER (WHERE r.service_code = 'electricity')::float AS electric_cnt,
    COUNT(*) FILTER (WHERE r.service_code = 'gas')::float AS gas_cnt,
    COUNT(*) FILTER (WHERE r.service_code IN ('roads','lighting'))::float AS mobility_cnt,
    AVG(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.resolved_at, now()) - r.created_at))/3600.0 - COALESCE(s.default_sla_hours,72)))::float AS avg_breach_hours,
    COUNT(DISTINCT r.reporter_hash)::int AS reporters
  FROM reports r
  LEFT JOIN services s ON s.service_code = r.service_code
  WHERE r.duplicate_of_report_id IS NULL
    AND r.needs_boundary_review = false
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
-- RLS: prevent leakage of reporter_hash / personal contacts
-- -----------------------------------------------------------------------------
ALTER TABLE reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE reporter_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE report_audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE crisis_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE crisis_affected_confirmations ENABLE ROW LEVEL SECURITY;

-- drop old permissive policies if names collide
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

-- Reports: citizens can insert; select only own rows by subject hash; ops can select sanitized via role (service layer should prefer views)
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
  AND (current_setting('app.tenant_id', true) = '' OR tenant_id = current_setting('app.tenant_id', true)::uuid)
);

CREATE POLICY reports_ops_update ON reports
FOR UPDATE
USING (
  current_setting('app.role', true) IN ('moderator','authority','admin','service_role')
  AND (current_setting('app.tenant_id', true) = '' OR tenant_id = current_setting('app.tenant_id', true)::uuid)
)
WITH CHECK (
  (current_setting('app.tenant_id', true) = '' OR tenant_id = current_setting('app.tenant_id', true)::uuid)
);

-- Reporter contacts: admin only (and service role)
CREATE POLICY reporter_contacts_admin_only ON reporter_contacts
FOR SELECT
USING (current_setting('app.role', true) IN ('admin','service_role'));

CREATE POLICY reporter_contacts_admin_insert ON reporter_contacts
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin','service_role','citizen','anon','authenticated',''));

-- Audit log: admin/auditor read; service role insert
CREATE POLICY audit_admin_read ON report_audit_log
FOR SELECT
USING (current_setting('app.role', true) IN ('admin','auditor','service_role'));

CREATE POLICY audit_system_insert ON report_audit_log
FOR INSERT
WITH CHECK (current_setting('app.role', true) IN ('admin','moderator','authority','system','service_role','citizen','anon','authenticated',''));

-- Crisis: public can read active/contained via view (RLS on base allows active rows), ops can manage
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
  report_id,
  tenant_id,
  district_id,
  sector_id,
  service_code,
  status,
  severity,
  affected_households,
  h3_r9,
  date_trunc('hour', created_at) AS created_hour,
  COALESCE(resolved_at, NULL) AS resolved_at,
  needs_boundary_review
FROM reports
WHERE duplicate_of_report_id IS NULL;

REVOKE ALL ON TABLE reports FROM anon, authenticated;
REVOKE ALL ON TABLE reporter_contacts FROM anon, authenticated;
REVOKE ALL ON TABLE report_audit_log FROM anon, authenticated;
GRANT SELECT ON v_reports_public_safe TO anon, authenticated;
GRANT SELECT ON v_public_crisis_cards TO anon, authenticated;
GRANT SELECT ON v_street_stress_index TO anon, authenticated;
GRANT INSERT ON reports TO anon, authenticated;
GRANT INSERT ON crisis_affected_confirmations TO anon, authenticated;

COMMIT;
