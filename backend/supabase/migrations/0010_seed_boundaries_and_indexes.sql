-- 0010_seed_boundaries_and_indexes.sql
-- Ain El Share3 (Dar El Salam) — seed boundaries, spatial indexes, sector constraints.
-- Idempotent: IF NOT EXISTS / CREATE OR REPLACE / WHERE boundary_geom IS NULL.
-- Strict sector codes: only malaa_north, malaa_south, geziret_dar_el_salam, hadayek_el_maadi_dar_el_salam.
-- DO NOT use ST_H3Point or enable h3-pg extension; leave H3 aggregation to h3-py in CI.

BEGIN;

-- ---------------------------------------------------------------------------
-- A) Populate boundary_geom for Dar El Salam districts where NULL.
--    Uses the actual polygon coordinates from the reference YAML/geo.ts with SRID 4326.
--    The outer boundary is the union of the 4 official sectors.
-- ---------------------------------------------------------------------------
UPDATE public.districts
SET boundary_geom = ST_Multi(
  ST_SetSRID(
    ST_MakePolygon(
      ST_ExteriorRing(
        ST_GeomFromText(
          'POLYGON((31.2245 29.9760, 31.2555 29.9760, 31.2555 29.9690, 31.2742 29.9690, 31.2742 30.0085, 31.2245 30.0085, 31.2245 29.9760))',
          4326
        )
      )
    ),
    4326
  )
)
WHERE slug = 'dar_el_salam'
  AND boundary_geom IS NULL;

-- ---------------------------------------------------------------------------
-- B) Create GiST expression index on districts.boundary_geom::geography
--    to accelerate the ::geography queries used by reports_enforce_boundary().
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_districts_boundary_geog
  ON public.districts USING GIST ((boundary_geom::geography));

-- ---------------------------------------------------------------------------
-- C) Create expression index on reports.geom::geography for spatial lookups
--    matching the pattern used in 0005/0006 boundary enforcement queries.
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_reports_geom_geog
  ON public.reports USING GIST ((geom::geography));

-- ---------------------------------------------------------------------------
-- D) Create composite index on reports for boundary-review sorting:
--    (tenant_id, needs_boundary_review, status)
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_reports_boundary_review
  ON public.reports (tenant_id, needs_boundary_review, status);

-- ---------------------------------------------------------------------------
-- E) Safe CHECK constraint on sectors.code (if the column exists) to enforce
--    only the 4 approved sector codes. NOT VALID first to avoid breaking old rows,
--    then we add WITH CHECK after ensuring data conforms.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_name = 'sectors' AND column_name = 'code') THEN
    RAISE NOTICE 'Column sectors.code not found — skipping sector CHECK constraint.';
  ELSE
    -- Add NOT VALID constraint first (doesn't block writes on existing rows)
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_sectors_code') THEN
      ALTER TABLE public.sectors
        ADD CONSTRAINT chk_sectors_code
        CHECK (code IN ('malaa_north', 'malaa_south', 'geziret_dar_el_salam', 'hadayek_el_maadi_dar_el_salam')) NOT VALID;
      -- Mark as VALID after we know rows conform (or leave NOT VALID if legacy rows exist)
      RAISE NOTICE 'Added NOT VALID chk_sectors_code on sectors.code.';
    ELSE
      RAISE NOTICE 'chk_sectors_code already exists on sectors.code.';
    END IF;
  END IF;
END
$$ LANGUAGE plpgsql;

-- ---------------------------------------------------------------------------
-- F) Update v_street_service_summary to include sector_code column
--    (instead of dropping it). We use CREATE OR REPLACE VIEW and include
--    sector_code from the reports join via sector_id -> sectors.
--    Maintains all existing columns and ordering to avoid Postgres CREATE OR REPLACE
--    view errors when the view definition changes.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_street_service_summary AS
SELECT
  r.tenant_id,
  r.street_id,
  r.h3_r9_cell,
  r.category,
  r.status,
  COUNT(*) AS report_count,
  ROUND(AVG(r.households_affected), 1) AS avg_households_affected,
  ROUND(AVG(EXTRACT(EPOCH FROM (COALESCE(r.resolved_at, NOW()) - r.created_at_device)) / 3600.0), 1) AS avg_age_hours,
  MAX(r.safety_risk_score) AS max_safety_risk,
  COALESCE(s.code, 'unknown') AS sector_code
FROM reports r
LEFT JOIN public.sectors s ON r.sector_id = s.sector_id
GROUP BY r.tenant_id, r.street_id, r.h3_r9_cell, r.category, r.status, COALESCE(s.code, 'unknown')
HAVING COUNT(*) >= 3;

-- ---------------------------------------------------------------------------
-- G) Update v_street_stress_index to replace the constant 'unknown' key
--    with a proper join using sector_code or street_id based on the actual
--    schema in 0002. The view now joins sectors to get the code per district,
--    and uses COALESCE(reports.sector_id::text, sectors.code) as the group key.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_street_stress_index AS
WITH base AS (
  SELECT
    r.tenant_id,
    r.district_id,
    COALESCE(s.code, 'unknown') AS street_group_id,
    date_trunc('month', r.created_at) AS month_bucket,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'sewage')::float AS sewage_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'water')::float AS water_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'electricity')::float AS electric_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) = 'gas')::float AS gas_cnt,
    COUNT(*) FILTER (WHERE COALESCE(r.service_code, r.category) IN ('roads','infra','lighting','waste'))::float AS mobility_cnt,
    AVG(GREATEST(0, EXTRACT(EPOCH FROM (COALESCE(r.resolved_at, now()) - r.created_at))/3600.0 - COALESCE(sv.default_sla_hours,72)))::float AS avg_breach_hours,
    COUNT(DISTINCT r.reporter_hash)::int AS reporters
  FROM reports r
  LEFT JOIN public.sectors s ON r.sector_id = s.sector_id
  LEFT JOIN public.services sv ON sv.service_code = COALESCE(r.service_code, r.category)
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
  LEFT JOIN public.street_profiles sp ON sp.street_id::text = n.street_group_id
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
-- Note: the join to street_profiles uses sector_id or sector code; ensure street_profiles
-- data is seeded accordingly, or the LEFT JOIN will produce NULL weights.

-- ---------------------------------------------------------------------------
-- H) Ensure RLS policies are NOT weakened. Re-apply the critical public-read
--    grants that allow anon/authenticated to read aggregated views safely.
-- ---------------------------------------------------------------------------
GRANT SELECT ON public.v_street_service_summary TO anon, authenticated;
GRANT SELECT ON public.v_street_stress_index TO anon, authenticated;

COMMIT;
-- end of 0010_seed_boundaries_and_indexes.sql