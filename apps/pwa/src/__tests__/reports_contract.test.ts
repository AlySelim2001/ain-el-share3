import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { IDBFactory } from 'fake-indexeddb';
import type { ReportDraft } from '../types';

// Contract test: verifies the anonymous insert payload matches the public.reports
// schema contract (backend/supabase/migrations/0001_initial_schema.sql).
// Keep this in sync with outbox.ts toReportPayload() and migration 0001.

vi.mock('../config', () => ({
  config: {
    supabaseUrl: 'https://test.supabase.co',
    supabaseAnonKey: 'test-anon-key',
    mapsBaseUrl: '',
    demoMode: false
  }
}));

const { saveReport, syncOutbox } = await import('../outbox');

const ALLOWED_CATEGORIES = ['electricity', 'water', 'gas', 'sewage', 'infra'] as const;
const ALLOWED_STATUSES = [
  'submitted',
  'needs_boundary_review',
  'expert_triaged',
  'routed',
  'in_progress',
  'resolved_pending_confirm',
  'closed',
  'rejected'
] as const;

const REQUIRED_KEYS = [
  'id',
  'tenant_id',
  'reporter_hash',
  'category',
  'description_clean',
  'status',
  'geom',
  'created_at_device'
] as const;

function makeDraft(overrides: Partial<ReportDraft> = {}): ReportDraft {
  return {
    category: 'electricity',
    description: 'انقطاع تيار كهربائي',
    sectorId: 'malaa_north',
    locationMode: 'manual',
    landmark: 'قرب المدرسة',
    ...overrides
  };
}

function captureFetch() {
  const calls: Array<{ url: string; headers: Record<string, string>; body: any }> = [];
  const fetchMock = vi.fn(async (url: any, init: any = {}) => {
    calls.push({ url: String(url), headers: init.headers || {}, body: JSON.parse(init.body || '{}') });
    return new Response(null, { status: 201 });
  });
  vi.stubGlobal('fetch', fetchMock);
  return calls;
}

beforeEach(() => {
  vi.stubGlobal('indexedDB', new IDBFactory());
  vi.stubGlobal('navigator', { onLine: true });
  vi.stubGlobal('localStorage', {
    getItem: () => 'device-contract-test',
    setItem: () => {},
    removeItem: () => {}
  });
});

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe('reports payload contract (0001_initial_schema.sql)', () => {
  it('sends required public.reports keys with allowed category/status enums', async () => {
    const calls = captureFetch();
    await saveReport(makeDraft(), true);
    const result = await syncOutbox();

    expect(result.sent).toBe(1);
    expect(calls).toHaveLength(1);
    expect(calls[0].url).toBe('https://test.supabase.co/rest/v1/reports');

    const payload = calls[0].body;
    for (const key of REQUIRED_KEYS) {
      expect(payload).toHaveProperty(key);
    }

    expect(payload.tenant_id).toBe('cairo_dar_el_salam');
    expect(typeof payload.id).toBe('string');
    expect(payload.id).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    expect(typeof payload.reporter_hash).toBe('string');
    expect((payload.reporter_hash as string)).toMatch(/^[0-9a-f]{64}$/);
    expect(ALLOWED_CATEGORIES).toContain(payload.category);
    expect(ALLOWED_STATUSES).toContain(payload.status);
    expect(typeof payload.created_at_device).toBe('string');
    expect(Number.isNaN(Date.parse(payload.created_at_device as string))).toBe(false);
    expect(typeof payload.geom).toBe('string');
    expect((payload.geom as string)).toMatch(/^SRID=4326;POINT\(-?\d+(\.\d+)? -?\d+(\.\d+)?\)$/);
    // description_clean is nullable in schema but must be present in payload shape
    expect(payload.description_clean === null || typeof payload.description_clean === 'string').toBe(true);
  });

  it('maps service categories to allowed DB categories', async () => {
    const cases: Array<{ category: ReportDraft['category']; description: string; expected: typeof ALLOWED_CATEGORIES[number] }> = [
      { category: 'electricity', description: 'انقطاع', expected: 'electricity' },
      { category: 'gas', description: 'ريحة غاز', expected: 'gas' },
      { category: 'water_sewage', description: 'كسر ماسورة مياه', expected: 'water' },
      { category: 'water_sewage', description: 'طفح صرف صحي', expected: 'sewage' },
      { category: 'roads_infra', description: 'حفرة', expected: 'infra' }
    ];

    for (const c of cases) {
      vi.stubGlobal('indexedDB', new IDBFactory());
      const calls = captureFetch();
      await saveReport(makeDraft({ category: c.category, description: c.description }), true);
      await syncOutbox();
      expect(calls[0].body.category).toBe(c.expected);
      vi.restoreAllMocks();
      vi.stubGlobal('indexedDB', new IDBFactory());
      vi.stubGlobal('navigator', { onLine: true });
      vi.stubGlobal('localStorage', {
        getItem: () => 'device-contract-test',
        setItem: () => {},
        removeItem: () => {}
      });
    }
  });

  it('uses needs_boundary_review when point is outside Dar El-Salam scope', async () => {
    const calls = captureFetch();
    await saveReport(makeDraft({
      locationMode: 'gps',
      // Far outside Dar El-Salam boundary
      lng: 31.0,
      lat: 30.5
    }), true);
    await syncOutbox();

    expect(calls).toHaveLength(1);
    expect(calls[0].body.status).toBe('needs_boundary_review');
    expect(ALLOWED_STATUSES).toContain(calls[0].body.status);
  });
});
