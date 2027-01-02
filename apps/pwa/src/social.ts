import { config } from "./config";
import { SECTORS } from "./data";
import { reporterHash, uuidv7 } from "./outbox";

export type SectorCode = (typeof SECTORS)[number]["id"];

export type CampaignType = "trees" | "facades" | "rooftops" | "grow_diy";
export type SpaceType = "balcony" | "room" | "rooftop" | "street";
export type NoticeType = "obituary" | "occasion";
export type OccasionSubtype =
  "wedding" | "newborn" | "graduation" | "achievement" | "holiday" | "other";

export interface PublicCampaign {
  campaign_id: string;
  tenant_id: string;
  sector_code: SectorCode;
  campaign_type: CampaignType;
  space_type: SpaceType | null;
  title_ar: string;
  description_ar: string | null;
  public_contact_hint: string | null;
  pledge_count: number;
  created_at: string;
  updated_at: string;
}

export interface PublicNeighborhoodNotice {
  notice_id: string;
  tenant_id: string;
  sector_code: SectorCode;
  notice_type: NoticeType;
  occasion_subtype: OccasionSubtype | null;
  honoree_name: string;
  message_ar: string | null;
  venue_hint: string | null;
  event_at: string | null;
  created_at: string;
  updated_at: string;
}

export interface CampaignInput {
  sector_code: SectorCode;
  campaign_type: CampaignType;
  space_type?: SpaceType | null;
  title_ar: string;
  description_ar?: string;
  public_contact_hint?: string;
}

export interface NoticeInput {
  sector_code: SectorCode;
  notice_type: NoticeType;
  occasion_subtype?: OccasionSubtype | null;
  honoree_name: string;
  message_ar?: string;
  venue_hint?: string;
  event_at?: string;
}

export const CANONICAL_SECTOR_CODES = SECTORS.map(
  (s) => s.id,
) as readonly SectorCode[];

export const CAMPAIGN_TYPES: {
  id: CampaignType;
  label: string;
  hint: string;
}[] = [
  { id: "trees", label: "تشجير", hint: "ازرع شجرة ظل قدام البيت أو المدرسة" },
  { id: "facades", label: "واجهات", hint: "دهان وتجميل واجهات العمارات" },
  { id: "rooftops", label: "أسطح", hint: "تنضيف أو زراعة السطح بشكل آمن" },
  {
    id: "grow_diy",
    label: "ازرعها بنفسك",
    hint: "أفكار بسيطة للبلكونة أو الأوضة أو السطح",
  },
];

export const SPACE_TYPES: { id: SpaceType; label: string }[] = [
  { id: "balcony", label: "بلكونة" },
  { id: "room", label: "أوضة" },
  { id: "rooftop", label: "سطح" },
  { id: "street", label: "شارع" },
];

export const OCCASION_SUBTYPES: { id: OccasionSubtype; label: string }[] = [
  { id: "wedding", label: "زواج" },
  { id: "newborn", label: "مولود جديد" },
  { id: "graduation", label: "تخرج" },
  { id: "achievement", label: "إنجاز" },
  { id: "holiday", label: "تهنئة بالعيد/مناسبة" },
  { id: "other", label: "مناسبة أخرى" },
];

export const GROW_DIY_TIPS: Record<Exclude<SpaceType, "street">, string[]> = {
  balcony: [
    "ابدأ بجرّة نعناع أو ريحان: ري خفيف يوم بعد يوم وصباح الشمس يكفي.",
    "استخدم علبة بلاستيك مثقوبة كأصيص، وحط طبق تحتها عشان الميه ما تقعش على المارة.",
    "البطاطس والثوم بينبتوا في صندوق عميق وتربة خفيفة بدون أدوات غالية.",
  ],
  room: [
    "نبتة البوتس أو الجلد تعيش في ضوء غير مباشر وري مرة لما التربة تنشف.",
    "حط الأصيص قريب من الشباك بس بعيد عن الشمس الحارقة وقت الظهر.",
    "إعادة استخدام برطمان زجاجي للبادرة السريعة: قطن مبلول وبذور حبق/جرجير.",
  ],
  rooftop: [
    "ابدأ بحوض صغير أو قصاري بلاستيك ثقيلة وثبّتّها بعيد عن الحافة.",
    "ازرع طماطم شيري أو فلفل في تربة مخلوطة بكمبوست بسيط، وري في الصبح الباكر.",
    "ظلّل الشتلات بشبك خفيف في الحر، واتفق مع الجيران على مواعيد الري والأمان.",
  ],
};

const CAMPAIGNS_CACHE_KEY = "ain_campaigns_cache_v1";
const NOTICES_CACHE_KEY = "ain_notices_cache_v1";

function isSectorCode(value: unknown): value is SectorCode {
  return (
    typeof value === "string" &&
    (CANONICAL_SECTOR_CODES as readonly string[]).includes(value)
  );
}

function cleanText(value?: string, max = 500): string | null {
  const v = (value || "").replace(/\s+/g, " ").trim();
  if (!v) return null;
  return v.slice(0, max);
}

function readCache<T>(key: string): T[] {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? (parsed as T[]) : [];
  } catch {
    return [];
  }
}

function writeCache<T>(key: string, value: T[]): void {
  try {
    localStorage.setItem(key, JSON.stringify(value.slice(0, 200)));
  } catch {
    // Best-effort cache; ignore quota/private-mode failures.
  }
}

function supabaseHeaders(): Record<string, string> {
  return {
    apikey: config.supabaseAnonKey,
    Authorization: `Bearer ${config.supabaseAnonKey}`,
  };
}

async function fetchView<T>(
  view: string,
  cacheKey: string,
  order: string,
): Promise<{ items: T[]; fromCache: boolean; error?: string }> {
  const cached = readCache<T>(cacheKey);
  if (!config.supabaseUrl || !config.supabaseAnonKey) {
    return {
      items: cached,
      fromCache: cached.length > 0,
      error: cached.length
        ? undefined
        : "لا يوجد اتصال بقاعدة البيانات. يتم عرض المحفوظ المحلي فقط.",
    };
  }
  try {
    const url = `${config.supabaseUrl}/rest/v1/${view}?select=*&order=${encodeURIComponent(order)}&limit=200`;
    const res = await fetch(url, { headers: supabaseHeaders() });
    if (!res.ok) {
      const detail = await res.text().catch(() => "");
      throw new Error(detail || `HTTP ${res.status}`);
    }
    const data = (await res.json()) as T[];
    const items = Array.isArray(data) ? data : [];
    if (items.length > 0 || navigator.onLine) writeCache(cacheKey, items);
    return { items, fromCache: false };
  } catch {
    if (cached.length > 0) {
      return {
        items: cached,
        fromCache: true,
        error: "تعذر التحديث الآن. تم عرض آخر نسخة محفوظة على الجهاز.",
      };
    }
    return {
      items: [],
      fromCache: false,
      error: "تعذر تحميل البيانات الآن. جرّب مرة أخرى عند توفر الاتصال.",
    };
  }
}

export async function listCampaigns(): Promise<{
  items: PublicCampaign[];
  fromCache: boolean;
  error?: string;
}> {
  const result = await fetchView<PublicCampaign>(
    "v_public_campaigns",
    CAMPAIGNS_CACHE_KEY,
    "created_at.desc",
  );
  const items = result.items.filter(
    (c) =>
      isSectorCode(c.sector_code) &&
      ["trees", "facades", "rooftops", "grow_diy"].includes(c.campaign_type) &&
      (c.campaign_type !== "grow_diy" ||
        c.space_type === null ||
        ["balcony", "room", "rooftop", "street"].includes(c.space_type)),
  );
  return { ...result, items };
}

export async function listNeighborhoodNotices(): Promise<{
  items: PublicNeighborhoodNotice[];
  fromCache: boolean;
  error?: string;
}> {
  const result = await fetchView<PublicNeighborhoodNotice>(
    "v_public_neighborhood_notices",
    NOTICES_CACHE_KEY,
    "event_at.desc.nullslast,created_at.desc",
  );
  const items = result.items.filter(
    (n) =>
      isSectorCode(n.sector_code) &&
      (n.notice_type === "obituary" || n.notice_type === "occasion") &&
      (n.notice_type !== "obituary" || n.occasion_subtype == null) &&
      (n.notice_type !== "occasion" ||
        [
          "wedding",
          "newborn",
          "graduation",
          "achievement",
          "holiday",
          "other",
        ].includes(String(n.occasion_subtype))),
  );
  return { ...result, items };
}

function ensureConfigured(): void {
  if (!config.supabaseUrl || !config.supabaseAnonKey) {
    throw new Error("قاعدة البيانات غير مفعّلة على هذا الجهاز.");
  }
}

export function validateCampaignInput(input: CampaignInput): string | null {
  if (!isSectorCode(input.sector_code))
    return "اختر قطاعًا صحيحًا داخل دار السلام.";
  if (
    !["trees", "facades", "rooftops", "grow_diy"].includes(input.campaign_type)
  )
    return "نوع الحملة غير صحيح.";
  if (
    input.campaign_type === "grow_diy" &&
    !["balcony", "room", "rooftop", "street"].includes(String(input.space_type))
  ) {
    return "اختر مكان الزراعة (بلكونة/أوضة/سطح/شارع).";
  }
  if (!input.title_ar?.trim()) return "اكتب عنوانًا واضحًا للحملة.";
  if (
    input.public_contact_hint &&
    input.public_contact_hint.trim().length > 120
  )
    return "ملاحظة التواصل طويلة جدًا.";
  return null;
}

export function validateNoticeInput(input: NoticeInput): string | null {
  if (!isSectorCode(input.sector_code))
    return "اختر قطاعًا صحيحًا داخل دار السلام.";
  if (input.notice_type !== "obituary" && input.notice_type !== "occasion")
    return "نوع الإعلان غير صحيح.";
  if (!input.honoree_name?.trim()) return "اكتب الاسم/الأسرة بشكل واضح.";
  if (
    input.notice_type === "occasion" &&
    ![
      "wedding",
      "newborn",
      "graduation",
      "achievement",
      "holiday",
      "other",
    ].includes(String(input.occasion_subtype))
  ) {
    return "اختر نوع المناسبة.";
  }
  if (input.notice_type === "obituary" && input.occasion_subtype != null) {
    return "إعلان الوفاة لا يقبل نوع مناسبة.";
  }
  if (input.message_ar && input.message_ar.trim().length > 700)
    return "النص طويل جدًا.";
  if (input.venue_hint && input.venue_hint.trim().length > 160)
    return "مكان/ملاحظة المكان طويلة جدًا.";
  return null;
}

export async function submitCampaign(input: CampaignInput): Promise<void> {
  const validationError = validateCampaignInput(input);
  if (validationError) throw new Error(validationError);
  ensureConfigured();

  const payload: Record<string, unknown> = {
    tenant_id: "cairo_dar_el_salam",
    sector_code: input.sector_code,
    campaign_type: input.campaign_type,
    space_type: input.campaign_type === "grow_diy" ? input.space_type : null,
    title_ar: cleanText(input.title_ar, 120),
    description_ar: cleanText(input.description_ar, 700),
    public_contact_hint: cleanText(input.public_contact_hint, 120),
    reporter_hash: await reporterHash(),
    client_generated_id: uuidv7(),
    status: "pending_review",
    // pledge_count intentionally omitted (default 0) to satisfy RLS/checks.
  };

  const res = await fetch(`${config.supabaseUrl}/rest/v1/community_campaigns`, {
    method: "POST",
    headers: {
      ...supabaseHeaders(),
      "Content-Type": "application/json",
      Prefer: "return=minimal, resolution=merge-duplicates",
    },
    body: JSON.stringify(payload),
  });
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).slice(0, 160);
    throw new Error(detail || "تعذر إرسال الحملة للمراجعة.");
  }
}

export async function submitNeighborhoodNotice(
  input: NoticeInput,
): Promise<void> {
  const validationError = validateNoticeInput(input);
  if (validationError) throw new Error(validationError);
  ensureConfigured();

  // Important privacy/shape guard: obituary must NOT send occasion_subtype.
  const payload: Record<string, unknown> = {
    tenant_id: "cairo_dar_el_salam",
    sector_code: input.sector_code,
    notice_type: input.notice_type,
    honoree_name: cleanText(input.honoree_name, 120),
    message_ar: cleanText(input.message_ar, 700),
    venue_hint: cleanText(input.venue_hint, 160),
    event_at: input.event_at ? new Date(input.event_at).toISOString() : null,
    reporter_hash: await reporterHash(),
    client_generated_id: uuidv7(),
    status: "pending_review",
  };
  if (input.notice_type === "occasion") {
    payload.occasion_subtype = input.occasion_subtype;
  }

  const res = await fetch(
    `${config.supabaseUrl}/rest/v1/neighborhood_notices`,
    {
      method: "POST",
      headers: {
        ...supabaseHeaders(),
        "Content-Type": "application/json",
        Prefer: "return=minimal, resolution=merge-duplicates",
      },
      body: JSON.stringify(payload),
    },
  );
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).slice(0, 160);
    throw new Error(detail || "تعذر إرسال الإعلان للمراجعة.");
  }
}

export type PledgeState =
  "pending" | "success" | "already_pledged" | "offline" | "error";

const PLEDGED_IDS_KEY = "ain_pledged_campaign_ids_v1";

function readPledgedIds(): string[] {
  try {
    const raw = localStorage.getItem(PLEDGED_IDS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed)
      ? parsed.filter((x): x is string => typeof x === "string")
      : [];
  } catch {
    return [];
  }
}

export function hasLocalPledge(campaignId: string): boolean {
  return readPledgedIds().includes(campaignId);
}

export function markLocalPledge(campaignId: string): void {
  try {
    const ids = new Set(readPledgedIds());
    ids.add(campaignId);
    localStorage.setItem(
      PLEDGED_IDS_KEY,
      JSON.stringify(Array.from(ids).slice(-500)),
    );
  } catch {
    // Best-effort local marker.
  }
}

export class CampaignPledgeOfflineError extends Error {
  constructor() {
    super("لا يوجد اتصال. يمكنك تسجيل التعهد عند عودة الاتصال.");
    this.name = "CampaignPledgeOfflineError";
  }
}

/**
 * Direct anon REST insert for campaign_pledges.
 * Treats HTTP 409 / unique-duplicate as already_pledged (no crash).
 */
export async function submitCampaignPledge(
  campaignId: string,
): Promise<{ ok: true; duplicate: boolean }> {
  const cleanId = campaignId.trim();
  if (!cleanId) throw new Error("معرف الحملة غير صالح.");
  if (hasLocalPledge(cleanId)) return { ok: true, duplicate: true };
  ensureConfigured();
  if (typeof navigator !== "undefined" && navigator.onLine === false) {
    throw new CampaignPledgeOfflineError();
  }

  // Column name follows 0015 schema: campaign_pledges.voucher_hash stores the pledger pseudonym.
  const payload = {
    tenant_id: "cairo_dar_el_salam",
    campaign_id: cleanId,
    voucher_hash: await reporterHash(),
  };

  const res = await fetch(`${config.supabaseUrl}/rest/v1/campaign_pledges`, {
    method: "POST",
    headers: {
      ...supabaseHeaders(),
      "Content-Type": "application/json",
      Prefer: "return=minimal, resolution=merge-duplicates",
    },
    body: JSON.stringify(payload),
  });

  if (res.status === 409) {
    markLocalPledge(cleanId);
    return { ok: true, duplicate: true };
  }
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).toLowerCase();
    if (
      res.status === 23505 ||
      detail.includes("duplicate") ||
      detail.includes("unique")
    ) {
      markLocalPledge(cleanId);
      return { ok: true, duplicate: true };
    }
    if (typeof navigator !== "undefined" && navigator.onLine === false) {
      throw new CampaignPledgeOfflineError();
    }
    throw new Error("تعذر تسجيل التعهد الآن.");
  }

  markLocalPledge(cleanId);
  return { ok: true, duplicate: false };
}
