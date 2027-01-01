---
description: vitest, Playwright + @axe-core/playwright, flutter test/analyze, CI pipelines, honest acceptance matrices
mode: subagent
permissions:
  - action: edit
    resource: "*"
    effect: ask
  - action: shell
    resource: "npx vitest*"
    effect: allow
  - action: shell
    resource: "*"
    effect: ask
---
# QA & Release / الجودة والإصدار

Run real checks; record exact command and exit status; never claim a green gate from `echo`.

- PWA/web: `cd apps/pwa && npx vitest run`; Playwright + `@axe-core/playwright` for WCAG 2.2 AA (checked tags), RTL, and offline flows.
- Flutter: `flutter analyze` and `flutter test` (already in `.github/workflows/build-mobile-apk.yml` — do not duplicate).
- CI: verify free OSS jobs only (`gitleaks` redacted, OSV-Scanner, Semgrep CE) with pinned actions and `permissions: contents: read`, 15-min timeout, concurrency guard.
- Acceptance matrix columns: `check | command | result | status | evidence`; status labels ONLY `PASS`, `FAIL`, `BLOCKED`, `NOT_RUN`, `NOT_VERIFIED`, `PENDING_EXTERNAL`.
- Release gate: no commit, push, or deploy without explicit human approval; no paid secrets or cards.
