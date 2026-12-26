-- Migration 0001: Ain El-Share3 (Dar El-Salam, Cairo) — 2027 Free/OSS Schema
-- Requires: PostgreSQL 16+, PostGIS 3.4+, pgcrypto
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1) Administrative Zones & Strict Boundary Buffers
CREATE TABLE IF NOT EXISTS administrative_zones (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  sector_code TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  authority_district TEXT NOT NULL CHECK (authority_district IN ('dar_el_salam', 'maadi', 'basatin', 'old_cairo')),
  is_border_buffer BOOLEAN NOT NULL DEFAULT FALSE,
  priority_order INTEGER NOT NULL DEFAULT 10,
  geom GEOMETRY(MultiPolygon, 4326) NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (tenant_id, sector_code)
);
CREATE INDEX IF NOT EXISTS idx_admin_zones_geom ON administrative_zones USING GIST (geom);

-- 2) Streets & Emergency Vehicle Access Width
CREATE TABLE IF NOT EXISTS streets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  zone_id UUID REFERENCES administrative_zones(id) ON DELETE RESTRICT,
  name_ar TEXT NOT NULL,
  width_class TEXT NOT NULL CHECK (width_class IN ('fire_truck', 'medium', 'tuk_tuk_only')),
  tuk_tuk_banned BOOLEAN NOT NULL DEFAULT FALSE,
  geom GEOMETRY(LineString, 4326)
);
CREATE INDEX IF NOT EXISTS idx_streets_zone ON streets (zone_id);
CREATE INDEX IF NOT EXISTS idx_streets_geom ON streets USING GIST (geom);

-- 3) Responsible Authorities Directory
CREATE TABLE IF NOT EXISTS authorities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category TEXT NOT NULL CHECK (category IN ('electricity', 'water', 'gas', 'sewage', 'infra', 'escalation')),
  district_scope TEXT NOT NULL,
  name_ar TEXT NOT NULL,
  hotline TEXT NOT NULL,
  backup_phone TEXT,
  address_ar TEXT,
  sla_ack_hours INTEGER NOT NULL DEFAULT 12,
  sla_resolve_hours INTEGER NOT NULL DEFAULT 48,
  is_verified BOOLEAN NOT NULL DEFAULT TRUE
);

-- 4) Reports (Minimal PII; reporter_hash is salted/hashed and never exposed publicly)
CREATE TABLE IF NOT EXISTS reports (
  id UUID PRIMARY KEY, -- Client-generated UUIDv7 for offline-first idempotency
  tenant_id TEXT NOT NULL DEFAULT 'cairo_dar_el_salam',
  reporter_hash TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('electricity', 'water', 'gas', 'sewage', 'infra')),
  report_type TEXT NOT NULL DEFAULT 'active' CHECK (report_type IN ('active', 'predictive')),
  severity_level TEXT NOT NULL DEFAULT 'medium' CHECK (severity_level IN ('urgent', 'medium', 'low')),
  households_affected INTEGER NOT NULL DEFAULT 1 CHECK (households_affected >= 1),
  safety_risk_score SMALLINT NOT NULL DEFAULT 1 CHECK (safety_risk_score BETWEEN 1 AND 5),
  status TEXT NOT NULL DEFAULT 'submitted' CHECK (
    status IN ('submitted', 'needs_boundary_review', 'expert_triaged', 'routed', 'in_progress', 'resolved_pending_confirm', 'closed', 'rejected')
  ),
  description_clean TEXT,
  consequences JSONB NOT NULL DEFAULT '{}'::jsonb,
  zone_id UUID REFERENCES administrative_zones(id) ON DELETE RESTRICT,
  street_id UUID REFERENCES streets(id) ON DELETE SET NULL,
  h3_r9_cell TEXT,
  geom GEOMETRY(Point, 4326) NOT NULL,
  upvotes_count INTEGER NOT NULL DEFAULT 1 CHECK (upvotes_count >= 1),
  created_at_device TIMESTAMPTZ NOT NULL,
  synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_reports_geom ON reports USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_reports_agg ON reports (tenant_id, street_id, category, status, created_at_device DESC);
CREATE INDEX IF NOT EXISTS idx_reports_h3 ON reports (tenant_id, h3_r9_cell, category);

-- 5) Hash-Chained Immutable Audit Log (Anti-Tamper)
CREATE TABLE IF NOT EXISTS report_audit_log (
  seq BIGSERIAL PRIMARY KEY,
  report_id UUID NOT NULL REFERENCES reports(id) ON DELETE CASCADE,
  actor_role TEXT NOT NULL,
  action TEXT NOT NULL,
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  prev_hash TEXT NOT NULL,
  entry_hash TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6) Privacy-Safe Aggregated View (Enforces k-anonymity >= 3; never returns individual reports)
CREATE OR REPLACE VIEW v_street_service_summary AS
SELECT
  r.tenant_id,
  r.street_id,
  r.h3_r9_cell,
  r.category,
  r.status,
  COUNT(*) AS report_count,
  ROUND(AVG(r.households_affected), 1) AS avg_households_affected,
  ROUND(AVG(EXTRACT(EPOCH FROM (COALESCE(r.resolved_at, NOW()) - r.created_at_device)) / 3600.0), 1) AS avg_age_hours,
  MAX(r.safety_risk_score) AS max_safety_risk
FROM reports r
GROUP BY r.tenant_id, r.street_id, r.h3_r9_cell, r.category, r.status
HAVING COUNT(*) >= 3;

-- Enable Row Level Security (Strict Default Deny)
ALTER TABLE reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE report_audit_log ENABLE ROW LEVEL SECURITY;

-- Public/Anonymous may ONLY read privacy-safe aggregated views, NOT raw reporter rows.
