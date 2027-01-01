# OES V1.0 Factory Runbook / دليل مصنع الوكلاء

Free, open-source, evidence-driven, least-privilege governance (2027). No paid runtime APIs, no card, no National ID.
Status labels ONLY: `PASS` · `FAIL` · `BLOCKED` · `NOT_RUN` · `NOT_VERIFIED` · `PENDING_EXTERNAL`.

## 1. Agent invocation / استدعاء الوكلاء
`subagent_depth: 1`: dispatch ONE specialist at a time; no nested subagents. Human approval before commit/push/install/MCP enablement.

| Agent / الوكيل | Invoke / الاستدعاء | Use for / الاستخدام |
|---|---|---|
| `coordinator` | Open with `@coordinator` (primary) | Read `AGENTS.md`, sequence phases, enforce approval gates |
| `auditor` | `@auditor` or `subagent(agent="auditor")` | READ-ONLY gaps, dead code, unused deps, CJK/mojibake, missing tests, doc drift |
| `architect` | `@architect` or `subagent(agent="architect")` | ADRs, offline outbox/sync, Supabase RLS contracts, ~1MB mobile budget |
| `ui-a11y` | `@ui-a11y` or `subagent(agent="ui-a11y")` | Arabic RTL, Material 3, WCAG 2.2 AA, 56dp targets, TalkBack/VoiceOver |
| `security` | `@security` or `subagent(agent="security")` | OWASP MASVS/ASVS, RLS, secrets hygiene, supply-chain pinning |
| `qa-release` | `@qa-release` or `subagent(agent="qa-release")` | Vitest, Playwright + axe, flutter test/analyze, honest matrix |

Phase order: `auditor` -> `architect` -> `security` -> `ui-a11y` -> `qa-release` -> coordinator synthesis (<= 12 lines/phase).
Session 1 = factory + CI + runbook only. Session 2 = full codebase audit and fixes.

## 2. Token-efficient MCP policy / سياسة MCP المقتصدة
- Active ceiling: **2–3 lean MCPs**. Recommended pair: `Context7` (docs API) + `Sequential Thinking` (reasoning).
- Prefer **Playwright CLI** (already in `.github/workflows/ci-accessibility.yml`) over heavy browser MCP servers.
- Keep official `GitHub MCP`, `Supabase MCP`, `Mobile MCP` **disabled** until a concrete task requires them; enable one at a time with human approval.
- **BAN** archived `@modelcontextprotocol/server-github` — never install or enable it.
- Never use npm plugins, global installs, local LLM/Ollama, heavy WASM, or Edge AI binaries.

## 3. Free-tier privacy & zero-card / الخصوصية وبدون بطاقة
- Zero paid runtime APIs and zero paid CI secrets: `gitleaks` (CLI binary), `OSV-Scanner`, `Semgrep CE` are all free OSS.
- Never read/commit `.env*`, `~/.secrets/*`, `~/.config/opencode/*`, API keys, tokens, or credentials.
- `opencode.jsonc` must be valid JSON with no `apiKey` field and no machine-local override; flag violations, never add an `apiKey`.
- Never require National ID; k-anonymity >= 3 for H3/PMTiles aggregation; strict Dar El-Salam police district vs Maadi/Basatin.
- Offline-first: report submission, media queue, and boundary lookup work offline; local EXIF stripping + pHash duplicate guard.
- Never treat placeholder `echo` checks as passing WCAG, lint, or security gates.

## 4. Git worktree workflow / مساحة العمل المعزولة
```sh
git worktree add -b oes-session-2 /tmp/opencode/oes-session-2
cd /tmp/opencode/oes-session-2
# run ONE specialist phase; no commit/push without explicit approval
git status --short && git diff --stat
```
Keep main worktree clean; delete a finished worktree only with human approval (`git worktree remove <path>`).
Never run `git commit`, `git push`, `git reset`, `git clean`, `git rebase`, or `sudo`.

## 5. Supply-chain pinning / تثبيت سلاسل التوريد
- Actions: exact release tag or commit SHA (e.g. `actions/checkout@v7.0.1`); never `@main` or `@latest`.
- Binaries/tools: pinned version + SHA256 verification (`gitleaks v8.30.1`, `OSV-Scanner v2.8.1`, `semgrep==1.190.0`).
- CI least privilege: `permissions: contents: read`, `concurrency` guard, `timeout-minutes: 15` per job, `gitleaks --redact`.
- Avoid duplicate jobs: `build-mobile-apk.yml` owns `flutter analyze`/`flutter test`; `ci-accessibility.yml` owns axe/Playwright.

## 6. Tier-2 specialists & cloud Android E2E / الوكلاء المتخصصون
Zero RAM/token cost until invoked; keep `subagent_depth: 1` (one specialist at a time, no nested subagents). Human approval before commit/push.

| Agent / الوكيل | Call when / متى يُستدعى |
|---|---|
| `@critic` | READ-ONLY adversarial diff review before merge: logic bugs, races, Offline→Online `syncOutbox()` conflicts, edge cases, over-engineering |
| `@roadmap-planner` | Convert `GAP_AUDIT_SUMMARY.md`, `docs/REPO_HEALTH_REPORT_2027.md`, `docs/ADR-*`, and `PENDING_EXTERNAL` into small testable ~1MB-safe PR slices (Passkeys/WebAuthn, gamification, deferred Edge AI stay external) |
| `@perf-budget` | ~1MB initial bundle guard (e.g. remove Dashboard `maplibre` modulepreload ~988K), code-splitting, tree-shaking, 2-3GB RAM Android, battery/network hygiene |
| `@appsec-redteam` | READ-ONLY OWASP MASVS v2, Supabase RLS bypass (`0009` `app.role` GUC, anon INSERT), CSP `'unsafe-inline'`/`'wasm-unsafe-eval'`, free `pgTAP`/`MobSF`/`OWASP ZAP` plans |
| `@android-e2e` | Cloud-CI Maestro YAML flows + Patrol native OS scenarios (permissions, airplane mode/offline, Arabic RTL, 56dp targets, TalkBack); never emulator on phone RAM |

Manual cloud E2E trigger (`workflow_dispatch` ONLY to protect free minutes):
- GitHub Actions UI: **Actions → Android E2E (Maestro, Free OSS) → Run workflow**.
- CLI: `gh workflow run android-e2e.yml`.
- Live emulator execution is `PENDING_EXTERNAL` until CI logs/artifacts show real results; authored YAML is `NOT_VERIFIED`.

Separation rule: **PRoot** = text agents & fast unit checks; **GitHub Actions** = emulator E2E, `MobSF`, `pgTAP`, `OWASP ZAP`.
