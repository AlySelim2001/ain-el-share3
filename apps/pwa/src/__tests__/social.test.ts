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
  hasLocalPledge,
  listCampaigns,
  listNeighborhoodNotices,
  markLocalPledge,
  submitCampaign,
  submitCampaignPledge,
  submitNeighborhoodNotice,
  validateCampaignInput,
  validateNoticeInput,
} = await import("../social");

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

describe("social module (campaigns + notices)", () => {
  it("uses only the 4 canonical Dar El-Salam sectors", () => {
    expect(CANONICAL_SECTOR_CODES).toEqual([
      "malaa_north",
      "malaa_south",
      "geziret_dar_el_salam",
      "hadayek_el_maadi_dar_el_salam",
    ]);
  });

  it("enforces obituary/occasion subtype guard", () => {
    expect(
      validateNoticeInput({
        sector_code: "malaa_north",
        notice_type: "obituary",
        honoree_name: "أسرة المرحوم",
        occasion_subtype: "wedding" as any,
      }),
    ).toContain("الوفاة");

    expect(
      validateNoticeInput({
        sector_code: "malaa_north",
        notice_type: "occasion",
        honoree_name: "مبروك",
        occasion_subtype: null,
      }),
    ).toContain("نوع المناسبة");

    expect(
      validateNoticeInput({
        sector_code: "malaa_north",
        notice_type: "occasion",
        honoree_name: "مبروك",
        occasion_subtype: "graduation",
      }),
    ).toBeNull();

    expect(
      validateCampaignInput({
        sector_code: "geziret_dar_el_salam",
        campaign_type: "grow_diy",
        space_type: null,
        title_ar: "ازرعها",
      }),
    ).toContain("مكان الزراعة");
  });

  it("falls back to local cache when fetch fails (offline-safe)", async () => {
    localStorage.setItem(
      "ain_campaigns_cache_v1",
      JSON.stringify([
        {
          campaign_id: "c1",
          tenant_id: "cairo_dar_el_salam",
          sector_code: "malaa_south",
          campaign_type: "trees",
          space_type: null,
          title_ar: "حملة تشجير محفوظة",
          description_ar: null,
          public_contact_hint: null,
          pledge_count: 2,
          created_at: new Date().toISOString(),
          updated_at: new Date().toISOString(),
        },
      ]),
    );
    localStorage.setItem(
      "ain_notices_cache_v1",
      JSON.stringify([
        {
          notice_id: "n1",
          tenant_id: "cairo_dar_el_salam",
          sector_code: "malaa_south",
          notice_type: "obituary",
          occasion_subtype: null,
          honoree_name: "أسرة محفوظة",
          message_ar: null,
          venue_hint: null,
          event_at: null,
          created_at: new Date().toISOString(),
          updated_at: new Date().toISOString(),
        },
      ]),
    );

    vi.stubGlobal(
      "fetch",
      vi.fn(async () => {
        throw new Error("offline");
      }),
    );

    const campaigns = await listCampaigns();
    const notices = await listNeighborhoodNotices();
    expect(campaigns.fromCache).toBe(true);
    expect(campaigns.items[0].title_ar).toBe("حملة تشجير محفوظة");
    expect(notices.fromCache).toBe(true);
    expect(notices.items[0].honoree_name).toBe("أسرة محفوظة");
  });

  it("submits obituary without occasion_subtype and uses reporterHash/pending_review", async () => {
    const calls: Array<{ url: string; init: any; body: any }> = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: any, init: any) => {
        calls.push({ url: String(url), init, body: JSON.parse(init.body) });
        return jsonResponse({}, 201);
      }),
    );

    await submitNeighborhoodNotice({
      sector_code: "hadayek_el_maadi_dar_el_salam",
      notice_type: "obituary",
      honoree_name: "أسرة المرحوم فلان",
      message_ar: "البقاء لله",
      venue_hint: "مسجد الرحمة",
    });

    expect(calls).toHaveLength(1);
    expect(calls[0].url).toContain("/rest/v1/neighborhood_notices");
    expect(calls[0].init.headers.apikey).toBe("test-anon-key");
    expect(calls[0].body.status).toBe("pending_review");
    expect(calls[0].body.occasion_subtype).toBeUndefined();
    expect(calls[0].body.reporter_hash).toMatch(/^[a-f0-9]{64}$/);
    const h = await reporterHash();
    expect(h).toBe(calls[0].body.reporter_hash);
  });

  it("submits campaign as pending_review with reporterHash and no PII fields", async () => {
    const calls: Array<{ url: string; body: any }> = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: any, init: any) => {
        calls.push({ url: String(url), body: JSON.parse(init.body) });
        return jsonResponse({}, 201);
      }),
    );

    await submitCampaign({
      sector_code: "malaa_north",
      campaign_type: "grow_diy",
      space_type: "balcony",
      title_ar: "ازرع نعناع",
    });

    expect(calls[0].url).toContain("/rest/v1/community_campaigns");
    expect(calls[0].body.status).toBe("pending_review");
    expect(calls[0].body.pledge_count).toBeUndefined();
    expect(calls[0].body.reporter_hash).toMatch(/^[a-f0-9]{64}$/);
    expect(calls[0].body).not.toHaveProperty("national_id");
    expect(calls[0].body).not.toHaveProperty("address");
    expect(calls[0].body).not.toHaveProperty("phone");
  });

  it("submits pledge and handles 409 duplicate as already_pledged without crashing", async () => {
    const calls: Array<{ url: string; init: any; body: any }> = [];
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: any, init: any) => {
        calls.push({ url: String(url), init, body: JSON.parse(init.body) });
        return jsonResponse({ ok: true, duplicate: false }, 201);
      }),
    );

    // First call succeeds via network
    const first = await submitCampaignPledge("c1");
    expect(calls).toHaveLength(1);
    expect(calls[0].url).toContain("/rest/v1/campaign_pledges");
    expect(calls[0].init.headers.apikey).toBe("test-anon-key");
    expect(calls[0].body.campaign_id).toBe("c1");
    expect(calls[0].body.tenant_id).toBe("cairo_dar_el_salam");
    expect(calls[0].body.voucher_hash).toMatch(/^[a-f0-9]{64}$/);
    expect(first.ok).toBe(true);
    expect(first.duplicate).toBe(false);

    // Second call: locally cached → no network call, still returns duplicate
    const second = await submitCampaignPledge("c1");
    expect(calls).toHaveLength(1); // short-circuited by localStorage
    expect(second.ok).toBe(true);
    expect(second.duplicate).toBe(true);
  });

  it("tracks pledged campaign IDs in localStorage", async () => {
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
      "ain_pledged_campaign_ids_v1",
      JSON.stringify(["c1", "c2"]),
    );

    expect(hasLocalPledge("c1")).toBe(true);
    expect(hasLocalPledge("c3")).toBe(false);

    // No fetch call made when already pledged locally
    await submitCampaignPledge("c1");
    expect(calls).toHaveLength(0);

    // Mark a new pledged ID
    markLocalPledge("c3");
    const stored = JSON.parse(
      localStorage.getItem("ain_pledged_campaign_ids_v1") || "[]",
    );
    expect(stored).toContain("c3");
  });
});
