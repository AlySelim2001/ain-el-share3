---
name: Git Release Factory
description: Prepare Semantic Versioning tags, CHANGELOG updates, conventional commit summaries, and GitHub Release notes.
metadata:
  opencode/autoinvoke: "false"
  version: "1.0.0"
---

## Objective
Standardize safe, reproducible releases on GitHub without wasting local phone battery or pushing broken builds.

## Pre-Release Gate (Stop if any check fails)
1. Confirm clean working tree (`git status --short`).
2. Confirm latest tag (`git describe --tags --abbrev=0 2>/dev/null || echo "NO_TAG"`).
3. Verify `biome ci .` passes on modified scope and no secrets exist in staged files.
4. Confirm `DEPENDENCIES_AND_LICENSES.md` reflects any newly added dependency and its license.

## Workflow
1. Collect commits since the last tag:
   `git log $(git describe --tags --abbrev=0 2>/dev/null || git rev-list --max-parents=0 HEAD)..HEAD --oneline`
2. Propose the next **SemVer** bump:
   - `MAJOR`: breaking API/DB/migration change.
   - `MINOR`: new user-facing feature (backward-compatible).
   - `PATCH`: bug fix, docs, perf, or security patch.
   - Use `-alpha` / `-beta` pre-release suffixes until Dar El Salam pilot MVP is verified on device.
3. Draft concise Release Notes grouped under: `Added`, `Fixed`, `Security`, `Changed`, `Breaking / Migration Notes`.
4. Draft the `CHANGELOG.md` entry in Keep-a-Changelog format.
5. Present exact commands to tag and publish via `gh release create` ??? **do NOT execute push/release until the user approves**.
