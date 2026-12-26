# ain-el-share3 ??? Engineering Rules

## Verified Commands
- Run PWA unit tests: `cd apps/pwa && npx vitest run`
- Check uncommitted changes: `git status && git diff --stat`

## Non-Negotiable Constraints
- Offline-first: every report submission, media queue, and boundary lookup MUST work offline.
- No fake CI gates: never treat placeholder `echo` checks as passing WCAG, lint, or security gates.
- Accessibility: WCAG AAA contrast (>= 7:1), touch targets >= 56dp, TalkBack/ARIA labels, RTL Arabic.
- Administrative accuracy: strict separation of Dar El-Salam police district (incl. its part of Hadayek El-Maadi) vs Maadi and Basatin.
- Privacy & Free Stack: zero paid runtime APIs; never require National ID; never read/commit `.env`.
- Git Safety: never run `git commit`, `git push`, or deploy without explicit user approval.

## Reporting Format
- Exact file paths + real command outputs; classify gaps as P0 / P1 / P2.
- Query `context7` or `deepwiki` MCP before guessing library APIs.
