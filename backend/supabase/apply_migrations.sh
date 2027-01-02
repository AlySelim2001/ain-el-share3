#!/usr/bin/env bash
# Safe Supabase migration apply script (Dar El Salam / Ain El Share3).
# Requires SUPABASE_DB_URL from environment (DO NOT hardcode secrets).
# Usage:
#   export SUPABASE_DB_URL="postgresql://..."   # from local env/CI secret manager
#   bash backend/supabase/apply_migrations.sh
# ---------------------------------------------------------------
# Migration order: 0001 -> ... -> 0010_seed_boundaries_and_indexes
# 0010 adds: boundary_geom population, GiST indexes, sector CHECK constraint,
#            v_street_service_summary sector_code column, v_street_stress_index fix,
#            and composite index for boundary-review sorting.
# ---------------------------------------------------------------
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SQL_DIR="$ROOT_DIR/backend/supabase"
MIGRATIONS_DIR="$SQL_DIR/migrations"

if [[ -z "${SUPABASE_DB_URL:-}" ]]; then
  echo "ERROR: SUPABASE_DB_URL is not set. Export it in your environment (never commit it)." >&2
  echo "Example: export SUPABASE_DB_URL='postgresql://postgres.<ref>:<password>@aws-0-<region>.pooler.supabase.com:6543/postgres'" >&2
  exit 2
fi

if ! command -v psql >/dev/null 2>&1; then
  echo "ERROR: psql is required but not installed." >&2
  exit 2
fi

FILES=(
  "$MIGRATIONS_DIR/0001_initial_schema.sql"
  "$MIGRATIONS_DIR/0002_h3_audit_crisis_sla.sql"
  "$MIGRATIONS_DIR/0003_crisis_promotion.sql"
  "$MIGRATIONS_DIR/0004_harden_public_views.sql"
  "$MIGRATIONS_DIR/0005_harden_further.sql"
  "$MIGRATIONS_DIR/0006_fix_insert_triggers.sql"
  "$MIGRATIONS_DIR/0007_fix_anon_insert_policy.sql"
  "$MIGRATIONS_DIR/0008_fix_pgcrypto_search_path.sql"
  "$MIGRATIONS_DIR/0009_tighten_tenant_policy.sql"
  "$MIGRATIONS_DIR/0010_seed_boundaries_and_indexes.sql"
  "$MIGRATIONS_DIR/0011_lock_initial_report_status.sql"
  "$MIGRATIONS_DIR/0012_directory_and_sharing.sql"
  "$MIGRATIONS_DIR/0013_vouch_rate_limit.sql"
  "$MIGRATIONS_DIR/0014_authority_directory_rls.sql"
  "$MIGRATIONS_DIR/0015_community_campaigns_and_social.sql"
  "$MIGRATIONS_DIR/0016_moderator_rls.sql"
  "$SQL_DIR/seed_authorities_dar_el_salam.sql"
  "$SQL_DIR/verify_deployment.sql"
)

for f in "${FILES[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "ERROR: required SQL file missing: $f" >&2
    exit 2
  fi
done

echo "== Applying Ain El Share3 SQL files (in order) =="
for f in "${FILES[@]}"; do
  echo "--> $(basename "$f")"
  psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f "$f"
done

echo "== Done. Verification completed (verify_deployment.sql was last). =="
