import type { OutboxReport, ReportDraft } from './types';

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

export async function saveReport(draft: ReportDraft, exifStripped: boolean): Promise<OutboxReport> {
  const db = await openDb();
  const report: OutboxReport = {
    ...draft,
    id: draft.id || (crypto.randomUUID ? crypto.randomUUID() : `r_${Date.now()}_${Math.random().toString(16).slice(2)}`),
    createdAt: draft.createdAt || new Date().toISOString(),
    status: 'pending',
    exifStripped
  };
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(STORE, 'readwrite');
    tx.objectStore(STORE).put(report);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
  db.close();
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

export async function markSynced(id: string): Promise<void> {
  const db = await openDb();
  const tx = db.transaction(STORE, 'readwrite');
  const store = tx.objectStore(STORE);
  const req = store.get(id);
  req.onsuccess = () => {
    const item = req.result as OutboxReport | undefined;
    if (item) {
      item.status = 'synced';
      store.put(item);
    }
  };
  await new Promise<void>((resolve, reject) => { tx.oncomplete = () => resolve(); tx.onerror = () => reject(tx.error); });
  db.close();
}
