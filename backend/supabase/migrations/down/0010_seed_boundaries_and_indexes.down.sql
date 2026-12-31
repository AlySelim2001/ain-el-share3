-- down/0010_seed_boundaries_and_indexes.down.sql
-- Reverse of 0010_seed_boundaries_and_indexes.sql.
-- Removes indexes and constraints added in the up migration.
-- Does NOT delete report rows or district boundary_geom data.
-- Run with: psql "$SUPABASE_DB_URL" -f down/0010_seed_boundaries_and_indexes.down.sql

-- ---------------------------------------------------------------------------
-- Drop the composite index on reports for boundary-review sorting
-- ---------------------------------------------------------------------------
DROP INDEX IF EXISTS idx_reports_boundary_review;

-- ---------------------------------------------------------------------------
-- Drop the GiST expression index on reports.geom::geography
-- ---------------------------------------------------------------------------
DROP INDEX IF EXISTS idx_reports_geom_geog;

-- ---------------------------------------------------------------------------
-- Drop the GiST expression index on districts.boundary_geom::geography
-- ---------------------------------------------------------------------------
DROP INDEX IF EXISTS idx_districts_boundary_geog;

-- ---------------------------------------------------------------------------
-- Drop the CHECK constraint on sectors.code (if it exists)
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_sectors_code') THEN
    ALTER TABLE public.sectors DROP CONSTRAINT chk_sectors_code;
    RAISE NOTICE 'Dropped chk_sectors_code from sectors.code.';
  ELSE
    RAISE NOTICE 'chk_sectors_code not found — already removed or never applied.';
  END IF;
END
$$ LANGUAGE plpgsql;

-- ---------------------------------------------------------------------------
-- Drop the updated views (v_street_service_summary and v_street_stress_index)
--    — they will be recreated if a later migration re-applies them.
--    We use DROP CASCADE to keep things clean, but we do NOT drop base tables.
-- ---------------------------------------------------------------------------
DROP VIEW IF EXISTS public.v_street_service_summary CASCADE;
DROP VIEW IF EXISTS public.v_street_stress_index CASCADE;

-- ---------------------------------------------------------------------------
-- Note: boundary_geom data in districts is preserved (not deleted).
--       Report rows are preserved entirely.
-- ---------------------------------------------------------------------------

COMMIT;