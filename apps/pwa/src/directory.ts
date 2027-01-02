import { config } from "./config";
import { SECTORS } from "./data";
import { reporterHash, uuidv7 } from "./outbox";

export type SectorCode = (typeof SECTORS)[number]["id"];

export type DirectoryEntryType = "service" | "food" | "circle";
export type DirectoryContactChannel = "phone" | "whatsapp" | "none";
export type ListingType = "offer" | "request" | "exchange";

export interface PublicDirectoryEntry {
  entry_id: string;
  tenant_id: string;
  sector_code: SectorCode;
  entry_type: DirectoryEntryType;
  category: string;
  display_name_ar: string;
  description_ar: string | null;
  public_phone: string | null;
  contact_channel: DirectoryContactChannel;
  available_now: boolean;
  safety_confirmed: boolean;
  vouch_count: number;
  community_verified: boolean;
  created_at: string;
  updated_at: string;
}

export interface PublicNeighborhoodListing {
  listing_id: string;
  tenant_id: string;
  sector_code: SectorCode;
  listing_type: ListingType;
  title_ar: string;
  description_ar: string | null;
  public_phone: string | null;
  contact_channel: DirectoryContactChannel;
  available_now: boolean;
  created_at: string;
  updated_at: string;
}

export interface DirectoryEntryInput {
  sector_code: SectorCode;
  entry_type: DirectoryEntryType;
  category: string;
  display_name_ar: string;
  description_ar?: string;
  public_phone?: string;
  contact_channel?: DirectoryContactChannel;
  available_now?: boolean;
  safety_confirmed?: boolean;
}

export interface NeighborhoodListingInput {
  sector_code: SectorCode;
  listing_type: ListingType;
  title_ar: string;
  description_ar?: string;
  public_phone?: string;
  contact_channel?: DirectoryContactChannel;
  available_now?: boolean;
}

export const CANONICAL_SECTOR_CODES = SECTORS.map(
  (s) => s.id,
) as readonly SectorCode[];

export const DIRECTORY_CATEGORIES = [
  { id: "pharmacy", label: "صيدلية", entryType: "service" as const },
  { id: "clinic", label: "عيادة/طبيب", entryType: "service" as const },
  { id: "electrician", label: "كهربائي", entryType: "service" as const },
  { id: "plumber", label: "سباك", entryType: "service" as const },
  { id: "carpenter", label: "نجار", entryType: "service" as const },
  { id: "mechanic", label: "ميكانيكي/صنايعي", entryType: "service" as const },
  { id: "bakery", label: "مخبز/أكل جاهز", entryType: "food" as const },
  { id: "community_meal", label: "مبادرة طعام", entryType: "food" as const },
  { id: "study_circle", label: "حلقة/درس", entryType: "circle" as const },
  {
    id: "community_support",
    label: "دعم مجتمعي",
    entryType: "circle" as const,
  },
] as const;

const DIRECTORY_CACHE_KEY = "ain_directory_cache_v1";
const LISTINGS_CACHE_KEY = "ain_listings_cache_v1";

function isSectorCode(value: unknown): value is SectorCode {
  return (
    typeof value === "string" &&
    (CANONICAL_SECTOR_CODES as readonly string[]).includes(value)
  );
}

function cleanPhone(value?: string): string | null {
  const v = (value || "").trim();
  if (!v) return null;
  if (!/^[0-9+][0-9\s\-]{6,20}$/.test(v)) return null;
  return v;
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
    const url = `${config.supabaseUrl}/rest/v1/${view}?select=*&order=available_now.desc,created_at.desc&limit=200`;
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
        error: "تعذر تحديث الدليل الآن. تم عرض آخر نسخة محفوظة على الجهاز.",
      };
    }
    return {
      items: [],
      fromCache: false,
      error: "تعذر تحميل الدليل الآن. جرّب مرة أخرى عند توفر الاتصال.",
    };
  }
}

export async function listDirectoryEntries(): Promise<{
  items: PublicDirectoryEntry[];
  fromCache: boolean;
  error?: string;
}> {
  const result = await fetchView<PublicDirectoryEntry>(
    "v_public_directory",
    DIRECTORY_CACHE_KEY,
  );
  // Defensive client-side filter: only canonical sectors / known types.
  const items = result.items.filter(
    (e) =>
      isSectorCode(e.sector_code) &&
      ["service", "food", "circle"].includes(e.entry_type),
  );
  return { ...result, items };
}

export async function listNeighborhoodListings(): Promise<{
  items: PublicNeighborhoodListing[];
  fromCache: boolean;
  error?: string;
}> {
  const result = await fetchView<PublicNeighborhoodListing>(
    "v_public_neighborhood_listings",
    LISTINGS_CACHE_KEY,
  );
  const items = result.items.filter(
    (e) =>
      isSectorCode(e.sector_code) &&
      ["offer", "request", "exchange"].includes(e.listing_type),
  );
  return { ...result, items };
}

function ensureConfigured(): void {
  if (!config.supabaseUrl || !config.supabaseAnonKey) {
    throw new Error("قاعدة البيانات غير مفعّلة على هذا الجهاز.");
  }
}

export function validateDirectoryInput(
  input: DirectoryEntryInput,
): string | null {
  if (!isSectorCode(input.sector_code))
    return "اختر قطاعًا صحيحًا داخل دار السلام.";
  if (!["service", "food", "circle"].includes(input.entry_type))
    return "نوع الإدخال غير صحيح.";
  if (!input.display_name_ar?.trim()) return "اكتب اسم الخدمة أو المكان.";
  if (!input.category?.trim()) return "اختر التصنيف.";
  if (input.entry_type === "food" && input.safety_confirmed !== true)
    return "عروض الطعام تتطلب تأكيد السلامة قبل النشر.";
  if (input.public_phone && !cleanPhone(input.public_phone))
    return "رقم التواصل غير صالح.";
  return null;
}

export function validateListingInput(
  input: NeighborhoodListingInput,
): string | null {
  if (!isSectorCode(input.sector_code))
    return "اختر قطاعًا صحيحًا داخل دار السلام.";
  if (!["offer", "request", "exchange"].includes(input.listing_type))
    return "نوع المشاركة غير صحيح.";
  if (!input.title_ar?.trim()) return "اكتب عنوانًا واضحًا للمشاركة.";
  if (input.public_phone && !cleanPhone(input.public_phone))
    return "رقم التواصل غير صالح.";
  return null;
}

export async function submitDirectoryEntry(
  input: DirectoryEntryInput,
): Promise<void> {
  const validationError = validateDirectoryInput(input);
  if (validationError) throw new Error(validationError);
  ensureConfigured();

  const payload = {
    tenant_id: "cairo_dar_el_salam",
    sector_code: input.sector_code,
    entry_type: input.entry_type,
    category: input.category.trim().slice(0, 64),
    display_name_ar: input.display_name_ar.trim().slice(0, 120),
    description_ar: input.description_ar?.trim().slice(0, 500) || null,
    public_phone: cleanPhone(input.public_phone),
    contact_channel:
      input.contact_channel ||
      (cleanPhone(input.public_phone) ? "phone" : "none"),
    available_now: !!input.available_now,
    safety_confirmed:
      input.entry_type === "food"
        ? input.safety_confirmed === true
        : !!input.safety_confirmed,
    reporter_hash: await reporterHash(),
    client_generated_id: uuidv7(),
    // status/vouch_count intentionally omitted: DB trigger forces pending_review/0.
  };

  const res = await fetch(`${config.supabaseUrl}/rest/v1/directory_entries`, {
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
    throw new Error(detail || "تعذر إرسال الإدخال للمراجعة.");
  }
}

export async function submitNeighborhoodListing(
  input: NeighborhoodListingInput,
): Promise<void> {
  const validationError = validateListingInput(input);
  if (validationError) throw new Error(validationError);
  ensureConfigured();

  const payload = {
    tenant_id: "cairo_dar_el_salam",
    sector_code: input.sector_code,
    listing_type: input.listing_type,
    title_ar: input.title_ar.trim().slice(0, 120),
    description_ar: input.description_ar?.trim().slice(0, 500) || null,
    public_phone: cleanPhone(input.public_phone),
    contact_channel:
      input.contact_channel ||
      (cleanPhone(input.public_phone) ? "phone" : "none"),
    available_now: input.available_now !== false,
    reporter_hash: await reporterHash(),
    client_generated_id: uuidv7(),
    // status intentionally omitted: DB trigger forces pending_review.
  };

  const res = await fetch(
    `${config.supabaseUrl}/rest/v1/neighborhood_listings`,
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
    throw new Error(detail || "تعذر إرسال المشاركة للمراجعة.");
  }
}

export interface VouchResult {
  ok: true;
  duplicate: boolean;
}

export async function submitCommunityVouch(
  entryId: string,
  turnstileToken: string,
): Promise<VouchResult> {
  if (!entryId.trim() || !turnstileToken.trim()) {
    throw new Error(
      "\u064a\u0631\u062c\u0649 \u0625\u0643\u0645\u0627\u0644 \u0627\u0644\u062a\u062d\u0642\u0642 \u0642\u0628\u0644 \u0627\u0644\u062a\u0648\u062b\u064a\u0642.",
    );
  }
  ensureConfigured();

  const res = await fetch(`${config.supabaseUrl}/functions/v1/submit-vouch`, {
    method: "POST",
    headers: {
      ...supabaseHeaders(),
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      entry_id: entryId.trim(),
      voucher_hash: await reporterHash(),
      turnstile_token: turnstileToken.trim(),
    }),
  });

  if (res.status === 429) {
    throw new Error(
      "\u062a\u062c\u0627\u0648\u0632\u062a \u0627\u0644\u062d\u062f \u0627\u0644\u0645\u0633\u0645\u0648\u062d \u0645\u0646 \u0627\u0644\u062a\u0648\u062b\u064a\u0642\u0627\u062a \u0647\u0630\u0647 \u0627\u0644\u0633\u0627\u0639\u0629.",
    );
  }
  if (res.status === 403) {
    throw new Error(
      "\u0641\u0634\u0644 \u0627\u0644\u062a\u062d\u0642\u0642 \u0627\u0644\u0628\u0634\u0631\u064a. \u062d\u0627\u0648\u0644 \u0645\u0631\u0629 \u0623\u062e\u0631\u0649.",
    );
  }
  if (res.status === 503) {
    throw new Error(
      "\u062e\u062f\u0645\u0629 \u0627\u0644\u062a\u0648\u062b\u064a\u0642 \u063a\u064a\u0631 \u0645\u0641\u0639\u0651\u0644\u0629 \u0639\u0644\u0649 \u0627\u0644\u062e\u0627\u062f\u0645 \u0628\u0639\u062f.",
    );
  }
  if (!res.ok) {
    throw new Error(
      "\u062a\u0639\u0630\u0631 \u0625\u0631\u0633\u0627\u0644 \u0627\u0644\u062a\u0648\u062b\u064a\u0642 \u062d\u0627\u0644\u064a\u064b\u0627.",
    );
  }

  const data = (await res.json()) as { ok?: boolean; duplicate?: boolean };
  if (!data.ok) {
    throw new Error(
      "\u062a\u0639\u0630\u0631 \u062a\u0633\u062c\u064a\u0644 \u0627\u0644\u062a\u0648\u062b\u064a\u0642.",
    );
  }
  return { ok: true, duplicate: !!data.duplicate };
}

export type VouchState =
  "pending" | "success" | "already_vouched" | "offline" | "error";

const VOUCHED_IDS_KEY = "ain_vouched_entry_ids_v1";

function readVouchedIds(): string[] {
  try {
    const raw = localStorage.getItem(VOUCHED_IDS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed)
      ? parsed.filter((x): x is string => typeof x === "string")
      : [];
  } catch {
    return [];
  }
}

export function hasLocalVouch(entryId: string): boolean {
  return readVouchedIds().includes(entryId);
}

export function markLocalVouch(entryId: string): void {
  try {
    const ids = new Set(readVouchedIds());
    ids.add(entryId);
    localStorage.setItem(
      VOUCHED_IDS_KEY,
      JSON.stringify(Array.from(ids).slice(-500)),
    );
  } catch {
    // Best-effort local marker.
  }
}

/**
 * Direct anon REST insert for community_vouches (offline-first friendly).
 * Treats HTTP 409 / unique-duplicate as already_vouched (no crash).
 */
export async function submitVouch(
  entryId: string,
): Promise<{ ok: true; duplicate: boolean }> {
  const cleanId = entryId.trim();
  if (!cleanId) throw new Error("معرف الإدخال غير صالح.");
  if (hasLocalVouch(cleanId)) return { ok: true, duplicate: true };
  ensureConfigured();
  if (typeof navigator !== "undefined" && navigator.onLine === false) {
    throw new SyncVouchOfflineError();
  }

  const payload = {
    tenant_id: "cairo_dar_el_salam",
    entry_id: cleanId,
    voucher_hash: await reporterHash(),
  };

  const res = await fetch(`${config.supabaseUrl}/rest/v1/community_vouches`, {
    method: "POST",
    headers: {
      ...supabaseHeaders(),
      "Content-Type": "application/json",
      Prefer: "return=minimal, resolution=merge-duplicates",
    },
    body: JSON.stringify(payload),
  });

  if (res.status === 409) {
    markLocalVouch(cleanId);
    return { ok: true, duplicate: true };
  }
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).toLowerCase();
    if (
      res.status === 23505 ||
      detail.includes("duplicate") ||
      detail.includes("unique")
    ) {
      markLocalVouch(cleanId);
      return { ok: true, duplicate: true };
    }
    if (typeof navigator !== "undefined" && navigator.onLine === false) {
      throw new SyncVouchOfflineError();
    }
    throw new Error("تعذر تسجيل التوثيق الآن.");
  }

  markLocalVouch(cleanId);
  return { ok: true, duplicate: false };
}

export class SyncVouchOfflineError extends Error {
  constructor() {
    super("لا يوجد اتصال. سيتمكن التوثيق عند عودة الاتصال.");
    this.name = "SyncVouchOfflineError";
  }
}
