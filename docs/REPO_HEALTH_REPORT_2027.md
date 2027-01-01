# REPO HEALTH REPORT 2027 — Ain El Share3 (OES V1.0, Session 2 READ-ONLY)

Branch `feat/phase-4-p0-and-spec-sync` | Scope: `apps/pwa`, `apps/dashboard`, `apps/mobile`, `backend/supabase`, `.github/workflows`, `.opencode/agents`, `docs`, `GAP_AUDIT_SUMMARY.md`.
Statuses ONLY: `PASS` | `FAIL` | `BLOCKED` | `NOT_RUN` | `NOT_VERIFIED` | `PENDING_EXTERNAL`. No app source edited; no secrets read; no commit/push/delete.

## 1. Session 2 Verification (exact commands, real outputs)

| # | Command | Result | Status |
|---|---|---|---|
| 1 | `bash -n backend/supabase/apply_migrations.sh` | `EXIT=0` (10 migrations + seed + verify listed in order) | PASS |
| 2 | `npm --prefix apps/pwa test -- --reporter=dot` | `EXIT=0`; 3 files, **25/25** tests (geo 4, image_privacy 3, outbox 18) | PASS |
| 3 | `npm --prefix apps/dashboard test -- --reporter=dot` | `EXIT=0`; 1 file, **10/10** tests (geo 10) | PASS |
| 4 | CJK `[\u4e00-\u9fff]` on 10 modified/new `.md` from `git status --short` | `CHECKED=10 FILES_WITH_CJK=0` | PASS |
| 5 | `git status` / `git diff --stat` | 24 entries; 13 tracked files changed, +323/-47 | PASS |
| 6 | `flutter test` / `flutter analyze` | `FLUTTER_NOT_INSTALLED` | NOT_RUN |
| 7 | Playwright + axe CI, live Supabase 0010 apply, E2E browser/device | Not executed locally | PENDING_EXTERNAL |

## 2. Inventory

**Modules / scripts** (`package.json`): `apps/pwa` & `apps/dashboard` each: `dev` (vite), `build` (`tsc --noEmit && vite build`), `preview`, `test` (`vitest run`). `apps/mobile`: Flutter/Dart, `pubspec.yaml` (19 direct deps, 2 dev). `backend/supabase/apply_migrations.sh` (psql, requires `SUPABASE_DB_URL`), `migrations/0001..0010` + `down/0010`, `seed_authorities_dar_el_salam.sql`, `verify_deployment.sql`, `tests/crisis_promotion_test.sql`. `pipelines/map_builder/build_daily_pmtiles.py` (Tippecanoe/PMTiles). Root config: `biome.json`, `opencode.jsonc`, `.github/dependabot.yml`, `backend/geo_config/dar_el_salam.yaml`.

**Workflows (5):** `ci-accessibility.yml` (REAL gate: builds both apps, serves `dist/`, Playwright + `@axe-core/playwright` tags `wcag2a/2aa/21a/21aa/22aa`, fails on violations or `dir!="rtl"`/`lang!="ar*"`, uploads `a11y-reports/`); `oes-security-audit.yml` (gitleaks v8.30.1 `--redact` + SHA256, OSV-Scanner v2.8.1 + SHA256, Semgrep CE 1.190.0, `contents: read`, 15m timeout); `ci-license-check.yml` (heavy binary rejection + governance files); `build-mobile-apk.yml` (`flutter analyze`, `flutter test`, APK via `--dart-define` anon key only); `daily-pmtiles.yml` (cron `0 1 * * *`, Tippecanoe from source, `--dry-run` unless secrets set). Zero placeholder `echo PASS` gates found (`grep -rniE 'placeholder|echo .*PASS|exit 0' .github/workflows/` = 0).

**Agents (9 `.opencode/agents/*.md`):** `coordinator` (primary), `auditor`, `architect`, `security`, `qa-release`, `ui-a11y` (active English/Arabic); `a11y-auditor`, `gis-auditor`, `reviewer` (mojibake). 8 skills in `.opencode/skills/`. `auditor`/`security` explicitly `deny` `read` on `*.env*`.

**Tests (6 files, 44 local cases + 6 Flutter widget cases):** `apps/pwa/src/__tests__/{geo,image_privacy,outbox}.test.ts` (25), `apps/dashboard/src/__tests__/geo.test.ts` (10), `apps/mobile/test/{sync_service_test,widget_test}.dart` (3 + `testWidgets`=6), `backend/supabase/tests/crisis_promotion_test.sql` (SQL assertions, NOT_RUN locally).

**Docs (10):** `ADR-0001-stack-and-standards.md`, `DEPLOYMENT_RUNBOOK_2027.md`, `FIELD_A11Y_TEST_SCRIPT_AR.md`, `OES_FACTORY_RUNBOOK.md`, `OFFICIAL_BOUNDARY_HANDOFF.md`, `PRIVACY_AND_SECURITY_AR.md`, `QA_GAP_AUDIT.md`, `RELEASE_NOTES_V3.md`, `V2_3_FULL_AUDIT_AND_ROADMAP_2027.md`, plus `GAP_AUDIT_SUMMARY.md` (204 lines).

## 3. Cleanup Candidates — HUMAN APPROVAL ONLY (nothing deleted)

| Candidate | Evidence | Risk / Action |
|---|---|---|
| `apps/dashboard/src/maps.ts` (30 lines) | `imported_by=0` across `apps/dashboard/src`; dashboard reads views directly | Dead code; confirm before removal |
| `apps/mobile/pubspec.yaml:14,20,22,29` | `cupertino_icons`, `flutter_secure_storage`, `geolocator`, `crypto` have 0 `package:` imports in `lib/` + `test/` | Unused deps (low risk). `sqlcipher_flutter_libs` was removed in Wave 3 (unused, caused Android plugin registration error). |
| `opencode.jsonc:10` | Tracked config has `apiKey: "{file:/root/.secrets/freellmapi-key}"` — violates `docs/OES_FACTORY_RUNBOOK.md:31` (`no apiKey`, `no machine-local override`) | **P0/P1 governance leak of local secret path**; move to machine-local config, never print secret |
| `.github/workflows/ci-accessibility.yml:26-27` | `rm -f package-lock.json && npm install` discards pinned lockfile in CI | Supply-chain drift; use `npm ci` |
| Mojibake (`???` replacing Arabic) | `AGENTS.md:1`, `GAP_AUDIT_SUMMARY.md:199-203`, `.github/workflows/ci-accessibility.yml:1`, `.opencode/agents/{a11y-auditor,gis-auditor,reviewer}.md`, 3 skills | Encoding defect; restore UTF-8 Arabic |
| Local artifacts (ignored) | `apps/mobile/build/`, `apps/mobile/android/local.properties`, `.wrangler/tmp/*.pid`, `apps/{pwa,dashboard}/dist/`, `supabase/.temp/` | Already `.gitignore`d; no deletion needed. `apps/mobile/android/` (2 files) untracked — decide commit vs ignore |

## 4. Static Security & Supabase RLS Notes

- **PASS:** No `SERVICE_ROLE_KEY`, token, or National ID collection in `apps/*/src`; no `dangerouslySetInnerHTML|innerHTML|eval(|setHTML(` sinks. `_headers` in both apps: HSTS, `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy`, `Permissions-Policy`, tight CSP (`connect-src`/`img-src` limited to self, OSM tiles, `*.supabase.co`).
- **PASS (static):** RLS enabled on all public tables (`0001`, `0002:592-599`, `0005:8-12`), `anon`/`PUBLIC` revoked on `reports`, `reporter_contacts`, `report_audit_log`, `crisis_affected_confirmations`, `v_reports_public_safe` (`0004:8-15`); `anon` gets aggregated views with `k_anonymity_ok=true` (`0002:416-450`), `GRANT INSERT ON reports` with tenant-slug allowlist + `app.role` allowlist (`0009`), `verify_deployment.sql` fails if any public table lacks RLS, `SECURITY DEFINER` functions have pinned `search_path = public, extensions` (`0008`), `promote_crisis_candidates()` EXECUTE revoked from PUBLIC/anon/authenticated (`0003:174-179`). Hash-chained audit `verify_audit_chain()` present.
- **P1/P2 notes:** `0009` `reports_public_insert` still relies on client-set `app.role` GUC (empty allowed) — enforce rate limiting/captcha at edge before public launch; `promote_crisis_candidates()` is maintenance-only so crisis cards do not auto-populate (`PARTIAL`); `reports_fill_h3_cell` trigger depends on PostGIS; `0010` migration statically checked only, not applied live; `ci-license-check.yml` / `ci-accessibility.yml` use mutable major action tags (`@v4`) vs `oes-security-audit.yml` pinned `@v7.0.1`; CSP keeps `style-src 'unsafe-inline'` and unused PWA `script-src 'wasm-unsafe-eval'`.

## 5. Mobile UI/UX, RTL, WCAG 2.2 AA, 56dp, ~1MB Budget

- **RTL/lang PASS (static):** `apps/{pwa,dashboard}/index.html:2` `<html lang="ar" dir="rtl">`; PWA manifest `lang: ar, dir: rtl`; mobile `Directionality(rtl)` + `Locale('ar','EG')`; phone numbers use `TextDirection.ltr`. ARIA labels: PWA 16+6+4, Dashboard 7+2.
- **Touch targets FAIL (repo-mandated >=56dp):** `apps/pwa/src/styles.css:33,40,66,85` `.status-pill/.chip/.btn/.input` = `min-height: 48px`; `apps/dashboard/src/styles.css:9,44` `.btn/select` = `44px`. `.big-card` 150px, `.danger-cta` 72px, `.contact-card` 72px pass. Mobile `IconButton` defaults (48dp) not explicitly raised to 56dp; `NOT_VERIFIED` on device.
- **Contrast/access modes:** 4 persisted modes (standard/simple/high-contrast/large-text), `aria-pressed`, `ar-EG` `speechSynthesis` with fallback, `:focus-visible`, `prefers-reduced-motion` present; measured 4.5:1 / AAA 7:1 ratios `NOT_VERIFIED` (axe CI not run locally).
- **Bundle budget FAIL (~1MB target):** built `apps/pwa/dist/assets/` = 980K `maplibre` + 192K `index` + 72K + 12K CSS + 8K workbox ≈ **1.26 MB** (precache ~1255 KiB per `GAP_AUDIT_SUMMARY.md:20`); dashboard = 988K + 168K + 80K ≈ **1.24 MB** with `<link rel="modulepreload" href="/assets/maplibre-*.js">`. PWA lazy-loads map via `React.lazy` + ErrorBoundary (`App.tsx:8-46`), dashboard does not. No WASM/Edge-AI models committed (good).

## 6. Prioritized Implementation Tasks (separate from external blockers)

| Priority | Task | Evidence | Status |
|---|---|---|---|
| P0 | Remove `apiKey` machine-local secret reference from tracked `opencode.jsonc:10` (human-approved edit) | `docs/OES_FACTORY_RUNBOOK.md:31` | BLOCKED |
| P0 | Raise interactive control min-height to 56px/56dp in both CSS + mobile IconButtons | `styles.css` 48px/44px vs `AGENTS.md:10` | BLOCKED |
| P1 | Replace `rm -f package-lock.json && npm install` with `npm ci` in `ci-accessibility.yml:26-27` | Lockfile bypass | BLOCKED |
| P1 | Restore UTF-8 Arabic in mojibake files (incl. `AGENTS.md:1`, 3 agents, `ci-accessibility.yml:1`) | `???` findings | BLOCKED |
| P1 | Defer/lazy-load Dashboard MapLibre chunk to cut initial JS | `dist/index.html` modulepreload 988K | BLOCKED |
| P1 | Wire CSV/export guard `applyKAnonymity()` (`apps/dashboard/src/kAnonymity.ts`) everywhere and centralize k=3→5 | `kAnonymity.ts:1-15`, `ADR-0001:16-17` | PASS (guard present; rollout pending) |
| P2 | Verify/delete `apps/dashboard/src/maps.ts` and 5 unused Flutter deps | §3 | BLOCKED |
| P2 | Tighten CSP (`'unsafe-inline'`, unused `'wasm-unsafe-eval'`), pin `@v4` actions, add rate-limit/captcha on anon INSERT | `_headers`, workflows, `0009` | BLOCKED |

**PENDING_EXTERNAL (human/third-party, not repo-side):** official Dar El-Salam legal boundary geometry (`docs/OFFICIAL_BOUNDARY_HANDOFF.md`); live Supabase apply of migration `0010` + `districts.boundary_geom` seed; real Playwright+axe CI run and 5-person TalkBack/VoiceOver field session (`docs/FIELD_A11Y_TEST_SCRIPT_AR.md`); live PMTiles upload secrets; `flutter analyze`/`flutter test` on machine with Flutter SDK; E2E browser/device GPS, speech, PNG/CSV checks; legal sign-off on PDPL 151/2020 before collecting citizen data; Edge AI / Passkeys / gamification (deferred behind "قريبًا").

## 7. Final Approval Table

| Gate | Status | Evidence |
|---|---|---|
| Shell syntax (`apply_migrations.sh`) | PASS | `bash -n` exit 0 |
| PWA unit tests | PASS | 25/25 (`--reporter=dot`) |
| Dashboard unit tests | PASS | 10/10 (`--reporter=dot`) |
| CJK hygiene (new/modified `.md`) | PASS | 10 files, 0 hits |
| Security static / RLS policy definitions | PASS | §4; live DB state NOT_VERIFIED |
| WCAG 2.2 AA / 56dp compliance | FAIL | §5 (48px/44px controls); axe CI PENDING_EXTERNAL |
| ~1MB initial bundle budget | FAIL | §5 (~1.24–1.26 MB built) |
| Governance (`opencode.jsonc` apiKey) | FAIL | §3, §6 P0 |
| Encoding (Arabic mojibake) | FAIL | §3 |
| Flutter tests / analysis | NOT_RUN | No Flutter SDK locally |
| Live CI / Supabase / E2E / field a11y | PENDING_EXTERNAL | §6 |
| Commit / push / deploy / delete | BLOCKED | Awaiting explicit human approval |

## 8. Created / Modified Files — Sessions 1 & 2 (line counts)

| File | Lines | Session | Key status |
|---|---|---|---|
| `00_context/master_rules.md` | 53 | 1 | PASS (AA/AAA clarified) |
| `AGENTS.md` | 17 | 1 | FAIL (title mojibake) |
| `docs/ADR-0001-stack-and-standards.md` | 34 | 1/2 | PASS (§0.3 fixes) |
| `docs/OES_FACTORY_RUNBOOK.md` | 50 | 1 | PASS |
| `docs/REPO_HEALTH_REPORT_2027.md` | 106 | 2 | PASS (this report) |
| `.github/workflows/oes-security-audit.yml` | 68 | 1 | PASS |
| `.opencode/agents/{architect,auditor,coordinator,qa-release,security,ui-a11y}.md` | 21/28/26/23/24/21 | 1 | PASS |
| `apps/dashboard/src/kAnonymity.ts` | 15 | 2 | PASS |
| `apps/dashboard/src/App.tsx`, `src/__tests__/geo.test.ts` | 516, 142 | 1/2 | PASS (10/10) |
| `apps/pwa/src/App.tsx`, `src/data.ts` | 655, 34 | 1/2 | PASS (25/25) |
| `apps/mobile/lib/config/dar_el_salam.dart` | 94 | 2 | PASS |
| `apps/mobile/lib/screens/{directory,emergency,guide,report}_screen.dart` | 139/181/403/456 | 2 | NOT_VERIFIED (no SDK) |
| `apps/mobile/lib/services/sync_service.dart` | 186 | 2 | NOT_VERIFIED |
| `apps/mobile/test/sync_service_test.dart` | 40 | 2 | NOT_RUN |
| `apps/mobile/android/` (2 files) | — | 2 | BLOCKED (untracked; decide) |

**Verdict: CONDITIONAL — DO NOT COMMIT/PUSH/DEPLOY/DELETE.** Resolve P0 items, then obtain explicit human approval.
