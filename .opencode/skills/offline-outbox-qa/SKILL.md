---
name: offline-outbox-qa
description: Review and test offline-first IndexedDB Outbox, syncOutbox() conflict resolution, local EXIF stripping, pHash duplicate guard, Vitest unit tests, and low-RAM builds.
---
# Offline-First & Low-RAM QA Rules
- Use client-generated `UUIDv7` keys for idempotent offline report submission and prevent duplicate uploads.
- Before enqueueing any photo: run local EXIF stripping (`exif.ts`) and lightweight Canvas `pHash` dedup (`phash.ts`).
- Define explicit conflict resolution and retry backoff states (`queued`, `syncing`, `synced`, `failed_retryable`).
- Always run builds in Termux/Ubuntu with `NODE_OPTIONS="--max-old-space-size=1024" npm run build`.
- Back core logic (`geo.ts`, `exif.ts`, `phash.ts`, `outbox.ts`) with fast `Vitest` unit tests covering valid, borderline, invalid, and duplicate inputs.
- Never silently swallow network errors or claim live data without confirming Supabase connectivity.
