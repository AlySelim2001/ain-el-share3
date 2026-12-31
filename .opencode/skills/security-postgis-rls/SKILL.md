---
name: Security PostGIS & RLS Auditor
description: Strict security, privacy, PostGIS/SQL, and secret-leak audit for Ain El Share3 before merging backend or media changes.
metadata:
  opencode/autoinvoke: "false"
  version: "1.0.0"
---

## Objective
Audit changed files and target modules against `SECURITY.md` and `00_context/master_rules.md`. Operate in read-only review mode first; do NOT modify files unless explicitly asked.

## Audit Checklist
1. **Secrets & Config:**
   - Scan staged diffs, `.env.example`, and scripts for hardcoded API keys, JWTs, service-role keys, or private tokens.
   - Verify client apps only receive publishable/anon keys and never privileged server keys.
2. **Database & PostGIS / RLS:**
   - Confirm Row Level Security (RLS) is enabled with explicit `SELECT/INSERT/UPDATE/DELETE` policies on every user-data or report table.
   - Flag raw string interpolation in SQL (SQL injection risk); require parameterized queries.
   - Check spatial queries for `GiST` / `H3` index usage and verify Dar El Salam geofence/bounds validation where specified.
3. **Media & Reporter Privacy:**
   - Verify uploaded images strip EXIF/GPS metadata before storage or public display.
   - Flag any endpoint exposing exact reporter identity, phone numbers, or raw home coordinates publicly.
   - Check file upload validation (MIME type, size limits, path traversal protection).
4. **Input & API Hardening:**
   - Verify schema validation on all incoming payloads, rate-limiting hooks, and safe error messages (no stack traces leaked).

## Output Format
Return findings grouped strictly by severity: `Critical`, `High`, `Medium`, `Low`.
For each finding include:
- Exact file path and line number.
- Risk summary (1 sentence).
- Minimal safe fix snippet or command.
End with a clear merge verdict: `BLOCK` (any Critical/High) or `PASS WITH NOTES` / `PASS`.
