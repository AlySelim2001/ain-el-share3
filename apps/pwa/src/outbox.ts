import { config } from './config';
import { classifyBoundary, SECTOR_BY_ID } from './geo';
import type { OutboxReport, ReportDraft, ServiceCategory } from './types';

const DB_NAME = 'ain-el-share3';
const STORE = 'outbox';
const VERSION = 1;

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
    id: draft.id || (crypto.randomUUID ? crypto.randomUUID() : `r_${Date.now()}_${Math.random().toString(16).slice(2)}`),
    createdAt: draft.createdAt || new Date().toISOString(),
    status: 'pending',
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
  return items;
}

export async function updateStatus(id: string, status: OutboxReport['status'], syncError?: string): Promise<void> {
  const db = await openDb();
  const tx = db.transaction(STORE, 'readwrite');
  const store = tx.objectStore(STORE);
  const req = store.get(id);
  req.onsuccess = () => {
    const item = req.result as OutboxReport | undefined;
    if (item) {
      item.status = status;
      item.syncError = status === 'failed' ? syncError : undefined;
      store.put(item);
    }
  };
  await new Promise<void>((resolve, reject) => { tx.oncomplete = () => resolve(); tx.onerror = () => reject(tx.error); });
  db.close();
}

export async function markSynced(id: string): Promise<void> {
  await updateStatus(id, 'synced');
}

/** Stable, non-identifying device pseudonym hashed before leaving the browser (no PII). */
async function reporterHash(): Promise<string> {
  let deviceId = localStorage.getItem('ain-el-share3-device-id');
  if (!deviceId) {
    deviceId = crypto.randomUUID ? crypto.randomUUID() : `dev_${Date.now()}_${Math.random().toString(36).slice(2)}`;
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

/** Syncs pending/failed Outbox reports to Supabase via anonymous REST API (anon key only, RLS enforced). */
export async function syncOutbox(onlyId?: string): Promise<{ sent: number; failed: number; skipped: boolean }> {
  if (!config.supabaseUrl || !config.supabaseAnonKey || !navigator.onLine) {
    return { sent: 0, failed: 0, skipped: true };
  }
  const all = await listReports();
  const queue = all.filter((r) =>
    r.status !== 'synced' && r.status !== 'sending' && (!onlyId || r.id === onlyId)
  );
  let sent = 0;
  let failed = 0;
  for (const r of queue) {
    await updateStatus(r.id, 'sending');
    try {
      const payload = await toReportPayload(r);
      const res = await fetch(`${config.supabaseUrl}/rest/v1/reports`, {
        method: 'POST',
        headers: {
          apikey: config.supabaseAnonKey,
          Authorization: `Bearer ${config.supabaseAnonKey}`,
          'Content-Type': 'application/json',
          Prefer: 'return=minimal'
        },
        body: JSON.stringify(payload)
      });
      if (!res.ok) {
        const detail = (await res.text().catch(() => '')).slice(0, 180);
        throw new Error(`HTTP ${res.status}${detail ? ': ' + detail : ''}`);
      }
      await markSynced(r.id);
      sent += 1;
    } catch (e) {
      await updateStatus(r.id, 'failed', e instanceof Error ? e.message : 'تعذر الإرسال');
      failed += 1;
    }
  }
  return { sent, failed, skipped: false };
}
