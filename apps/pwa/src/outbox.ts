import { config } from './config';
import { classifyBoundary, SECTOR_BY_ID } from './geo';
import type { OutboxReport, OutboxStatus, ReportDraft, ServiceCategory, SyncFailureKind } from './types';

const DB_NAME = 'ain-el-share3';
const STORE = 'outbox';
const VERSION = 1;

// ---------------------------------------------------------------------------
// Retry / backoff policy (offline-outbox-qa: explicit states, never silent)
// ---------------------------------------------------------------------------
/** First automatic retry after 30 seconds. */
export const RETRY_BASE_MS = 30_000;
/** Backoff caps at 30 minutes so a sleeping district is not hammered. */
export const RETRY_MAX_MS = 30 * 60_000;
/** Invalid payloads (4xx) get a 24h cooldown; manual retry stays available. */
const FATAL_COOLDOWN_MS = 24 * 60 * 60_000;
/** Per-request timeout so a stalled connection never hangs the queue. */
export const SYNC_TIMEOUT_MS = 15_000;
/** Synced reports are pruned from the device after this many days (privacy). */
export const PRUNE_AFTER_DAYS = 30;

export const FAILURE_MESSAGES_AR: Record<SyncFailureKind, string> = {
  retryable: 'فشل مؤقت في الإرسال (شبكة أو خادم) — ستُعاد المحاولة تلقائيًا.',
  fatal: 'تعذّر الإرسال: الخادم رفض بيانات البلاغ. راجع البلاغ ثم اضغط «إعادة المحاولة».',
  conflict: 'البلاغ موجود مسبقًا على الخادم (تطابق المعرف) — تم اعتباره مُرسلًا بنجاح.'
};

export class SyncError extends Error {
  kind: SyncFailureKind;
  status: number | null;
  constructor(kind: SyncFailureKind, status: number | null, detail?: string) {
    super(status === null ? `network: ${detail || 'تعذر الاتصال'}` : `HTTP ${status}${detail ? ': ' + detail : ''}`);
    this.name = 'SyncError';
    this.kind = kind;
    this.status = status;
  }
}

/** Exponential backoff: 30s, 60s, 120s ... capped at 30 minutes. */
export function backoffDelayMs(attempts: number): number {
  const a = Math.max(0, Math.floor(attempts));
  return Math.min(RETRY_BASE_MS * 2 ** a, RETRY_MAX_MS);
}

/** Classifies a sync failure: conflicts resolve as success; 5xx/timeout retry; other 4xx are fatal. */
export function classifySyncFailure(status: number | null, body?: string): SyncFailureKind {
  if (status === null) return 'retryable'; // network error / abort / timeout
  const text = body || '';
  if (status === 409 || status === 23505 || /unique constraint|duplicate key|23505/i.test(text)) return 'conflict';
  if (status === 408 || status === 425 || status === 429 || status >= 500) return 'retryable';
  if ([400, 401, 403, 410, 413, 415, 422].includes(status)) return 'fatal';
  return 'retryable';
}

/** Maps legacy statuses from older installs ('pending'/'sending'/'failed') onto the current lifecycle. */
export function normalizeStatus(raw: string | undefined): OutboxStatus {
  switch (raw) {
    case 'synced': return 'synced';
    case 'sending':
    case 'syncing': return 'syncing';
    case 'failed':
    case 'failed_retryable': return 'failed_retryable';
    default: return 'queued'; // 'pending', missing, or unknown
  }
}

// ---------------------------------------------------------------------------
// UUIDv7 — client-generated, time-ordered, idempotent server key (no deps)
// ---------------------------------------------------------------------------
function randomBytes(n: number): Uint8Array {
  const b = new Uint8Array(n);
  if (typeof crypto !== 'undefined' && crypto.getRandomValues) {
    crypto.getRandomValues(b);
  } else {
    for (let i = 0; i < n; i++) b[i] = Math.floor(Math.random() * 256);
  }
  return b;
}

/** RFC 9562 UUIDv7: 48-bit unix ms + version/variant bits + random tail. */
export function uuidv7(nowMs = Date.now()): string {
  const ts = BigInt(nowMs);
  const bytes = new Uint8Array(16);
  bytes[0] = Number((ts >> 40n) & 0xffn);
  bytes[1] = Number((ts >> 32n) & 0xffn);
  bytes[2] = Number((ts >> 24n) & 0xffn);
  bytes[3] = Number((ts >> 16n) & 0xffn);
  bytes[4] = Number((ts >> 8n) & 0xffn);
  bytes[5] = Number(ts & 0xffn);
  const rnd = randomBytes(10);
  bytes[6] = 0x70 | (rnd[0] & 0x0f); // version 7
  bytes[7] = rnd[1];
  bytes[8] = 0x80 | (rnd[2] & 0x3f); // variant 10xx
  for (let i = 9; i < 16; i++) bytes[i] = rnd[i - 6];
  const h = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`;
}

// ---------------------------------------------------------------------------
// IndexedDB Outbox
// ---------------------------------------------------------------------------
function openDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains(STORE)) {
        db.createObjectStore(STORE, { keyPath: 'id' });
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

async function putReport(report: OutboxReport): Promise<void> {
  const db = await openDb();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(STORE, 'readwrite');
    tx.objectStore(STORE).put(report);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
  db.close();
}

export async function saveReport(draft: ReportDraft, exifStripped: boolean): Promise<OutboxReport> {
  const report: OutboxReport = {
    ...draft,
    id: draft.id || uuidv7(),
    createdAt: draft.createdAt || new Date().toISOString(),
    status: 'queued',
    exifStripped
  };
  await putReport(report);
  return report;
}

export async function listReports(): Promise<OutboxReport[]> {
  const db = await openDb();
  const items = await new Promise<OutboxReport[]>((resolve, reject) => {
    const tx = db.transaction(STORE, 'readonly');
    const req = tx.objectStore(STORE).getAll();
    req.onsuccess = () => resolve((req.result as OutboxReport[]).sort((a, b) => b.createdAt.localeCompare(a.createdAt)));
    req.onerror = () => reject(req.error);
  });
  db.close();
  // Normalize legacy statuses transparently for records written by older versions.
  return items.map((r) => (r.status === 'queued' || r.status === 'syncing' || r.status === 'synced' || r.status === 'failed_retryable')
    ? r
    : { ...r, status: normalizeStatus(r.status) });
}

async function persistPatch(id: string, patch: Partial<OutboxReport>): Promise<void> {
  const db = await openDb();
  const tx = db.transaction(STORE, 'readwrite');
  const store = tx.objectStore(STORE);
  const req = store.get(id);
  req.onsuccess = () => {
    const item = req.result as OutboxReport | undefined;
    if (item) store.put({ ...item, ...patch });
  };
  await new Promise<void>((resolve, reject) => { tx.oncomplete = () => resolve(); tx.onerror = () => reject(tx.error); });
  db.close();
}

export async function updateStatus(id: string, status: OutboxStatus, syncError?: string): Promise<void> {
  await persistPatch(id, { status, syncError: status === 'failed_retryable' ? syncError : undefined });
}

export async function markSynced(id: string): Promise<void> {
  await persistPatch(id, { status: 'synced' });
}

/** Manual retry: clears the backoff window so the report is picked up immediately. */
export async function resetForRetry(id: string): Promise<void> {
  await persistPatch(id, {
    status: 'queued',
    nextRetryAt: undefined,
    syncError: undefined
  });
}

/** Privacy hygiene: drop synced reports older than `olderThanDays`, keeping the most recent `keep`. */
export async function pruneSynced(olderThanDays = PRUNE_AFTER_DAYS, keep = 50): Promise<number> {
  const cutoff = Date.now() - olderThanDays * 86_400_000;
  const all = await listReports();
  const syncedOld = all
    .filter((r) => r.status === 'synced')
    .filter((r) => (Date.parse(r.createdAt) || 0) < cutoff);
  const toDelete = syncedOld.slice(keep); // newest first from listReports; keep the most recent ones
  if (toDelete.length === 0) return 0;
  const db = await openDb();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(STORE, 'readwrite');
    const store = tx.objectStore(STORE);
    for (const r of toDelete) store.delete(r.id);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
  db.close();
  return toDelete.length;
}

/** Stable, non-identifying device pseudonym hashed before leaving the browser (no PII). */
export async function reporterHash(): Promise<string> {
  let deviceId = localStorage.getItem('ain-el-share3-device-id');
  if (!deviceId) {
    deviceId = uuidv7();
    localStorage.setItem('ain-el-share3-device-id', deviceId);
  }
  const data = new TextEncoder().encode(`ain-el-share3:${deviceId}`);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

function mapCategory(category: ServiceCategory | null, description: string): 'electricity' | 'water' | 'gas' | 'sewage' | 'infra' {
  const txt = description.toLowerCase();
  if (category === 'gas') return 'gas';
  if (category === 'electricity') return 'electricity';
  if (category === 'water_sewage') {
    return /صرف|طفح|بالوع|مجاري|sewage/.test(txt) ? 'sewage' : 'water';
  }
  return 'infra';
}

/** Builds a privacy-safe PostgREST payload matching backend/supabase/migrations/0001_initial_schema.sql. */
async function toReportPayload(r: OutboxReport): Promise<Record<string, unknown>> {
  const anchor = SECTOR_BY_ID[r.sectorId]?.labelAt || [31.2372, 29.9873];
  const lng = typeof r.lng === 'number' ? r.lng : anchor[0];
  const lat = typeof r.lat === 'number' ? r.lat : anchor[1];
  const boundary = classifyBoundary(lng, lat);
  const category = mapCategory(r.category, r.description || '');
  const cleanDescription = (r.description || '').replace(/\s+/g, ' ').trim().slice(0, 500);

  return {
    id: r.id,
    tenant_id: 'cairo_dar_el_salam',
    reporter_hash: await reporterHash(),
    category,
    severity_level: category === 'gas' ? 'urgent' : 'medium',
    safety_risk_score: category === 'gas' ? 5 : 2,
    households_affected: 1,
    status: boundary.inScope ? 'submitted' : 'needs_boundary_review',
    description_clean: cleanDescription || null,
    geom: `SRID=4326;POINT(${lng} ${lat})`,
    created_at_device: r.createdAt
  };
}

export type SyncResult = {
  sent: number;
  failed: number;
  conflicts: number;
  skipped: boolean;
};

/**
 * Syncs queued/failed Outbox reports to Supabase via anonymous REST API (anon key only, RLS enforced).
 * Conflict resolution: POST uses `Prefer: resolution=merge-duplicates` so a retry of the same
 * UUIDv7 id upserts instead of failing; a 409/23505 response is treated as already-synced.
 * Failures get exponential backoff (never silently dropped) with explicit Arabic states.
 */
export async function syncOutbox(onlyId?: string): Promise<SyncResult> {
  if (!config.supabaseUrl || !config.supabaseAnonKey || !navigator.onLine) {
    return { sent: 0, failed: 0, conflicts: 0, skipped: true };
  }
  const now = Date.now();
  const all = await listReports();
  const queue = all.filter((r) => {
    if (r.status === 'synced') return false;
    if (onlyId) return r.id === onlyId; // manual retry ignores the backoff window
    if (r.status === 'queued' || r.status === 'syncing') return true; // 'syncing' = recover stuck mid-flight sends
    // failed_retryable: only when the backoff window has elapsed
    const next = r.nextRetryAt ? Date.parse(r.nextRetryAt) : 0;
    return Number.isFinite(next) ? now >= next : true;
  });

  let sent = 0;
  let failed = 0;
  let conflicts = 0;

  for (const r of queue) {
    await persistPatch(r.id, { status: 'syncing', lastError: undefined });
    try {
      const payload = await toReportPayload(r);
      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), SYNC_TIMEOUT_MS);
      let res: Response;
      try {
        res = await fetch(`${config.supabaseUrl}/rest/v1/reports`, {
          method: 'POST',
          headers: {
            apikey: config.supabaseAnonKey,
            Authorization: `Bearer ${config.supabaseAnonKey}`,
            'Content-Type': 'application/json',
            // Idempotent upsert on the primary key: retried UUIDv7 ids merge instead of 409.
            Prefer: 'return=minimal, resolution=merge-duplicates'
          },
          body: JSON.stringify(payload),
          signal: ctrl.signal
        });
      } finally {
        clearTimeout(timer);
      }
      if (!res.ok) {
        const detail = (await res.text().catch(() => '')).slice(0, 200);
        throw new SyncError(classifySyncFailure(res.status, detail), res.status, detail);
      }
      await persistPatch(r.id, { status: 'synced', syncError: undefined, failureKind: undefined, nextRetryAt: undefined, lastError: `HTTP ${res.status}` });
      sent += 1;
    } catch (e) {
      const kind = e instanceof SyncError ? e.kind : classifySyncFailure(null);
      const detail = e instanceof Error ? e.message : 'تعذر الإرسال';
      if (kind === 'conflict') {
        // The server already holds this report id: idempotent success, never lose the report.
        await persistPatch(r.id, {
          status: 'synced',
          failureKind: 'conflict',
          syncError: undefined,
          nextRetryAt: undefined,
          lastError: FAILURE_MESSAGES_AR.conflict
        });
        conflicts += 1;
        continue;
      }
      const attempts = (r.syncAttempts || 0) + 1;
      const delay = kind === 'fatal' ? FATAL_COOLDOWN_MS : backoffDelayMs(attempts);
      await persistPatch(r.id, {
        status: 'failed_retryable',
        syncAttempts: attempts,
        nextRetryAt: new Date(Date.now() + delay).toISOString(),
        failureKind: kind,
        syncError: `${FAILURE_MESSAGES_AR[kind]}`,
        lastError: detail.slice(0, 180)
      });
      failed += 1;
    }
  }
  // Privacy hygiene: purge synced reports older than retention window (keeps most recent ones).
  // Only prune when at least one report was successfully sent, to avoid unnecessary I/O on pure failures.
  if (sent > 0) {
    await pruneSynced();
  }
  return { sent, failed, conflicts, skipped: false };
}
