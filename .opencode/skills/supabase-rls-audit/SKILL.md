---
name: supabase-rls-audit
description: Audit PostgreSQL/PostGIS migrations, RLS default-deny policies, SHA-256 hash-chained audit logs, zero secret leaks, and card-free Supabase Storage integrations.
---
# Supabase, PostGIS & Security Audit
- Verify `ENABLE ROW LEVEL SECURITY` on all sensitive tables (`reports`, `reporter_contacts`, `report_audit_log`, `crisis_events`, `crisis_affected_confirmations`).
- Never expose `SUPABASE_SERVICE_ROLE_KEY`, `reporter_hash`, phone numbers, or exact reporter addresses in frontend code or public views.
- Confirm `v_street_service_summary` and `v_street_stress_index` enforce `HAVING COUNT(*) >= 3` (`k-anonymity >= 3`).
- Keep `verify_audit_chain()` and `verify_audit_chain_tenant()` intact and verify SQL syntax with valid spacing.
- Use card-free `Supabase Storage` (`ain-el-share3-maps`) for aggregated map artifacts; keep Cloudflare R2 disabled unless explicitly requested.
- Check for hardcoded secrets and reject any `GPL/AGPL` dependency inside `apps/`.
