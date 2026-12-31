---
name: PR & MVP Triage Engineer
description: Triage open GitHub Pull Requests against MVP vertical slice scope, merge conflicts, and duplicate tasks in Ain El Share3.
metadata:
  opencode/autoinvoke: "false"
  version: "1.0.0"
---

## Objective
Turn a backlog of open PRs into a clean, executable merge sequence that ships a working MVP first.

## Rules
- Never merge, close, or rebase PRs automatically without explicit user approval.
- Ignore `task_13_awareness_campaign_dup.md` for execution (kept solely for Zero-Loss archive).
- Defer `05_2027_enterprise_upgrades` (`task_22-25`) to Phase 2 unless the PR fixes a blocker for the MVP vertical slice: **create report -> save locally/PostGIS -> render on Dar El Salam map**.

## Workflow
1. Read `AGENTS.md`, `GAP_AUDIT_SUMMARY.md`, and list open PRs via `gh pr list --limit 30 --json number,title,headRefName,baseRefName,isDraft,mergeable,updatedAt`.
2. Inspect diffs only for candidate PRs using `gh pr diff <num> --stat` first (save tokens on Termux).
3. Classify every PR into exactly one bucket:
   - `MERGE_NOW`: Small, clean, no conflicts, advances MVP or fixes CI/docs/security.
   - `FIX_AND_MERGE`: Valuable for MVP but has conflicts, lint errors, or missing tests.
   - `DEFER_PHASE_2`: Belongs to `task_22-25` or non-critical enhancements.
   - `CLOSE_SUPERSEDED`: Duplicate, stale, or superseded by a newer branch.
4. Check for overlapping file modifications between `MERGE_NOW` PRs to recommend a conflict-free merge order.

## Output Format
1. Compact Markdown table: `PR# | Bucket | Reason | Recommended Order`.
2. Next 3 exact `gh` commands for the user to run (not executed yet).
