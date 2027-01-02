import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { IDBFactory } from "fake-indexeddb";

vi.mock("../config", () => ({
  config: {
    supabaseUrl: "https://test.supabase.co",
    supabaseAnonKey: "test-anon-key",
    mapsBaseUrl: "",
    demoMode: false,
  },
}));

const { reporterHash } = await import("../outbox");
const {
  CANONICAL_SECTOR_CODES,
  hasLocalVouch,
  listDirectoryEntries,
  markLocalVouch,
  submitDirectoryEntry,
  submitVouch,
  validateDirectoryInput,
  validateListingInput,
} = await import("../directory");

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

beforeEach(() => {
  vi.stubGlobal("indexedDB", new IDBFactory());
  vi.stubGlobal("navigator", { onLine: true });
  const store = new Map<string, string>();
  vi.stubGlobal("localStorage", {
    getItem: (k: string) => store.get(k) ?? null,
    setItem: (k: string, v: string) => {
      store.set(k, v);
    },
    removeItem: (k: string) => {
      store.delete(k);
    },
    clear: () => {
      store.clear();
    },
  });
});

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe("directory module", () => {
  it("uses only the 4 canonical Dar El-Salam sectors", () => {
    expect(CANONICAL_SECTOR_CODES).toEqual([
      "malaa_north",
      "malaa_south",
      "geziret_dar_el_salam",
      "hadayek_el_maadi_dar_el_salam",
    ]);
  });

  it("rejects out-of-scope sector and invalid food entry without safety confirmation", () => {
    expect(
      validateDirectoryInput({
        sector_code: "maadi" as any,
        entry_type: "service",
        category: "pharmacy",
        display_name_ar: "Test",
      }),
    ).toContain("قطاع");

    expect(
      validateDirectoryInput({
        sector_code: "malaa_north",
        entry_type: "food",
        category: "community_meal",
        display_name_ar: "Food",
        safety_confirmed: false,
      }),
    ).toContain("السلامة");

    expect(
      validateDirectoryInput({
        sector_code: "malaa_north",
        entry_type: "food",
        category: "community_meal",
        display_name_ar: "Food",
        safety_confirmed: true,
      }),
    ).toBeNull();
  });

  it("validates listing inputs (sector + required title)", () => {
    expect(
      validateListingInput({
        sector_code: "hadayek_el_maadi_dar_el_salam",
        listing_type: "offer",
        title_ar: "كرسي متحرك",
      }),
    ).toBeNull();
    expect(
      validateListingInput({
        sector_code: "basatin" as any,
        listing_type: "offer",
        title_ar: "x",
      }),
    ).toContain("قطاع");
  });

  it("reads from local cache fallback when fetch fails (offline-safe)", async () => {
    const cached = [
      {
        entry_id: "e1",
        tenant_id: "cairo_dar_el_salam",
        sector_code: "malaa_south",
        entry_type: "service",
        category: "pharmacy",
        display_name_ar: "صيدلية محفوظة",
        description_ar: null,
        public_phone: "01000000000",
        contact_channel: "phone",
        available_now: true,
        safety_confirmed: false,
        vouch_count: 3,
        community_verified: true,
        created_at: new Date().toISOString(),
        updated_at: new Date().toISOString(),
      },
    ];
    localStorage.setItem("ain_directory_cache_v1", JSON.stringify(cached));
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => {
        throw new Error("offline");
      }),
    );

    const res = await listDirectoryEntries();
    expect(res.fromCache).toBe(true);
    expect(res.items).toHaveLength(1);
    expect(res.items[0].display_name_ar).toBe("صيدلية محفوظة");
    expect(res.error).toContain("آخر نسخة محفوظة");
  });

  it("submits directory entry via anon REST without status/vouch_count and uses reporterHash", async () => {
    const calls: Array<{ url: string; init: any; body: any }> = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: any, init: any) => {
        calls.push({ url: String(url), init, body: JSON.parse(init.body) });
        return jsonResponse({}, 201);
      }),
    );

    await submitDirectoryEntry({
      sector_code: "geziret_dar_el_salam",
      entry_type: "service",
      category: "plumber",
      display_name_ar: "سباك",
      public_phone: "01111111111",
      available_now: true,
      safety_confirmed: false,
    });

    expect(calls).toHaveLength(1);
    expect(calls[0].url).toContain("/rest/v1/directory_entries");
    expect(calls[0].init.headers.apikey).toBe("test-anon-key");
    expect(calls[0].body.status).toBeUndefined();
    expect(calls[0].body.vouch_count).toBeUndefined();
    expect(calls[0].body.reporter_hash).toMatch(/^[a-f0-9]{64}$/);
    expect(calls[0].body.tenant_id).toBe("cairo_dar_el_salam");
    // sanity: reporterHash is deterministic for same device id
    const h = await reporterHash();
    expect(h).toBe(calls[0].body.reporter_hash);
  });

  it("submits vouch and handles 409 duplicate as already_vouched without crashing", async () => {
    const calls: Array<{ url: string; init: any; body: any }> = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: any, init: any) => {
        calls.push({ url: String(url), init, body: JSON.parse(init.body) });
        return jsonResponse({ ok: true, duplicate: false }, 201);
      }),
    );

    // First call succeeds via network
    const first = await submitVouch("e1");
    expect(calls).toHaveLength(1);
    expect(calls[0].url).toContain("/rest/v1/community_vouches");
    expect(calls[0].init.headers.apikey).toBe("test-anon-key");
    expect(calls[0].body.entry_id).toBe("e1");
    expect(calls[0].body.tenant_id).toBe("cairo_dar_el_salam");
    expect(calls[0].body.voucher_hash).toMatch(/^[a-f0-9]{64}$/);
    expect(first.ok).toBe(true);
    expect(first.duplicate).toBe(false);

    // Second call: locally cached → no network call, still returns duplicate
    const second = await submitVouch("e1");
    expect(calls).toHaveLength(1); // short-circuited by localStorage
    expect(second.ok).toBe(true);
    expect(second.duplicate).toBe(true);
  });

  it("tracks vouched entry IDs in localStorage", async () => {
    const calls: Array<{ url: string; init: any; body: any }> = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: any, init: any) => {
        calls.push({ url: String(url), init, body: JSON.parse(init.body) });
        return jsonResponse({ ok: true, duplicate: false }, 201);
      }),
    );

    // Local storage pre-populated → no network call needed
    localStorage.setItem(
      "ain_vouched_entry_ids_v1",
      JSON.stringify(["e1", "e2"]),
    );

    expect(hasLocalVouch("e1")).toBe(true);
    expect(hasLocalVouch("e3")).toBe(false);

    // No fetch call made when already vouched locally
    await submitVouch("e1");
    expect(calls).toHaveLength(0);

    // Mark a new vouched ID
    markLocalVouch("e3");
    const stored = JSON.parse(
      localStorage.getItem("ain_vouched_entry_ids_v1") || "[]",
    );
    expect(stored).toContain("e3");
  });
});
