import { Suspense, lazy, useEffect, useMemo, useState } from "react";
import {
  ARTISAN_CONTRIBS,
  PRIORITY_LABELS,
  SERVICE_LABELS,
  SECTORS,
  STATUS_LABELS,
} from "./data";
import type { Priority, Service, Status } from "./data";
import { config } from "./config";
import type { MapPoint } from "./DashboardMap";
import { MIN_K_ANONYMITY, applyKAnonymity } from "./kAnonymity";
import ModerationQueue from "./ModerationQueue";

const DashboardMap = lazy(() => import("./DashboardMap"));

type ReportRow = {
  id: string;
  sector: string;
  service: Service;
  status: Status;
  priority: Priority;
  reports: number;
  reporters: number;
  street: string;
  openHours: number;
  slaHours: number;
  stress: number;
};

type DataSource = "demo" | "live" | "live-empty" | "fallback";

type StreetSummaryRow = {
  tenant_id?: string;
  street_id?: string | null;
  h3_r9_cell?: string | null;
  category?: string | null;
  status?: string | null;
  report_count?: number | string | null;
  avg_age_hours?: number | string | null;
  max_safety_risk?: number | string | null;
  sector_code?: string | null;
};

type StressRow = {
  tenant_id?: string;
  district_id?: string | null;
  street_group_id?: string | null;
  month_bucket?: string | null;
  cssi?: number | string | null;
  priority_level?: string | null;
  month?: string | null;
};

type CrisisCard = {
  crisis_id: string;
  service_code?: string | null;
  status?: string | null;
  title_ar?: string | null;
  summary_ar?: string | null;
  safety_guidance_ar?: string | null;
  affected_count_agg?: number | null;
  last_update_at?: string | null;
  h3_r9_public?: string | null;
};

type CrisisState = "live" | "none" | "unavailable" | "demo-disabled";

const SECTOR_IDS = new Set<string>(SECTORS.map((s) => s.id));
const OUT_OF_SCOPE_SECTOR_ID = "out_of_scope";

function asNumber(v: unknown, fallback = 0): number {
  const n = typeof v === "number" ? v : typeof v === "string" ? Number(v) : NaN;
  return Number.isFinite(n) ? n : fallback;
}

function normalizeService(v: unknown): Service {
  const s = String(v || "").toLowerCase();
  if (
    s === "electricity" ||
    s === "water" ||
    s === "gas" ||
    s === "sewage" ||
    s === "infra"
  )
    return s;
  // legacy/other buckets map to infra for display
  if (s === "roads" || s === "lighting" || s === "waste" || s === "environment")
    return "infra";
  return "infra";
}

function normalizeStatus(v: unknown): Status {
  const s = String(v || "").toLowerCase();
  if (s === "new" || s === "submitted" || s === "needs_boundary_review")
    return "new";
  if (
    s === "in_progress" ||
    s === "routed" ||
    s === "expert_triaged" ||
    s === "assigned"
  )
    return "in_progress";
  if (s === "resolved" || s === "resolved_pending_confirm" || s === "closed")
    return "resolved";
  if (s === "escalated" || s === "rejected") return "escalated";
  return "new";
}

function normalizePriority(
  v: unknown,
  stress: number,
  safety: number,
): Priority {
  const p = String(v || "").toLowerCase();
  if (p === "urgent" || p === "high" || p === "critical") return "urgent";
  if (p === "medium" || p === "moderate") return "medium";
  if (p === "low") return "low";
  if (safety >= 4 || stress >= 70) return "urgent";
  if (stress >= 40) return "medium";
  return "low";
}

function sectorFromId(id: string | null | undefined): string {
  const raw = String(id || "").trim();
  if (!raw) return OUT_OF_SCOPE_SECTOR_ID;
  if (SECTOR_IDS.has(raw)) return raw;
  // common fallbacks from aggregated ids (only when a known sector keyword is present)
  const lower = raw.toLowerCase();
  if (lower.includes("north") || lower.includes("شمال")) return "malaa_north";
  if (lower.includes("south") || lower.includes("جنوب")) return "malaa_south";
  if (lower.includes("gez") || lower.includes("جزيرة"))
    return "geziret_dar_el_salam";
  if (lower.includes("hadayek") || lower.includes("حدائق"))
    return "hadayek_el_maadi_dar_el_salam";
  // Unknown sector IDs must not be silently attributed to a canonical sector.
  return OUT_OF_SCOPE_SECTOR_ID;
}

function sectorLabel(id: string): string {
  if (id === OUT_OF_SCOPE_SECTOR_ID) return "غير محدد / خارج النطاق";
  return SECTORS.find((s) => s.id === id)?.name || "غير محدد / خارج النطاق";
}

function shortGroupLabel(
  streetId: string | null | undefined,
  h3: string | null | undefined,
  sectorId: string,
): string {
  const s = String(streetId || "").trim();
  if (s && !/^[0-9a-f-]{20,}$/i.test(s)) return s;
  const h = String(h3 || "").trim();
  if (h) return `مجموعة ${sectorLabel(sectorId)} — خلية ${h.slice(-5)}`;
  return `مجموعة ${sectorLabel(sectorId)}`;
}

async function fetchView<T>(view: string): Promise<T[] | null> {
  if (!config.supabaseUrl || !config.supabaseAnonKey) return null;
  const url = `${config.supabaseUrl}/rest/v1/${view}?select=*`;
  const ctrl = new AbortController();
  const timer = window.setTimeout(() => ctrl.abort(), 8000);
  try {
    const res = await fetch(url, {
      signal: ctrl.signal,
      headers: {
        apikey: config.supabaseAnonKey,
        Authorization: `Bearer ${config.supabaseAnonKey}`,
        Accept: "application/json",
      },
    });
    if (!res.ok) return null;
    const data = await res.json();
    return Array.isArray(data) ? (data as T[]) : null;
  } catch {
    return null;
  } finally {
    window.clearTimeout(timer);
  }
}

function buildRowsFromLive(
  summary: StreetSummaryRow[] | null,
  stress: StressRow[] | null,
): ReportRow[] {
  const stressByGroup = new Map<string, StressRow>();
  for (const row of stress || []) {
    const key = String(row.street_group_id || "");
    if (!key) continue;
    const prev = stressByGroup.get(key);
    // keep latest month bucket
    if (
      !prev ||
      String(row.month_bucket || row.month || "") >
        String(prev.month_bucket || prev.month || "")
    ) {
      stressByGroup.set(key, row);
    }
  }

  const rows: ReportRow[] = [];
  for (const [idx, r] of (summary || []).entries()) {
    const sector = sectorFromId(r.sector_code || r.street_id || r.h3_r9_cell);
    const reports = Math.max(0, Math.round(asNumber(r.report_count, 0)));
    if (reports < MIN_K_ANONYMITY) continue; // enforce k-anonymity on client display too
    const groupKey = String(r.street_id || r.h3_r9_cell || `${sector}-${idx}`);
    const stressRow =
      stressByGroup.get(groupKey) ||
      stressByGroup.get(String(r.h3_r9_cell || ""));
    const stress = Math.max(
      0,
      Math.min(100, Math.round(asNumber(stressRow?.cssi, 0))),
    );
    const safety = Math.max(
      1,
      Math.min(5, Math.round(asNumber(r.max_safety_risk, 2))),
    );
    const avgAge = Math.max(0, asNumber(r.avg_age_hours, 0));
    // SLA baseline by service category (display-only; real SLA lives in DB)
    const service = normalizeService(r.category);
    const slaHours = service === "gas" ? 4 : 24;
    rows.push({
      id: `live-${idx}-${groupKey}`,
      sector,
      service,
      status: normalizeStatus(r.status),
      priority: normalizePriority(stressRow?.priority_level, stress, safety),
      reports,
      reporters: Math.max(3, reports), // exact reporter count not exposed by public view; >=3 guaranteed
      street: shortGroupLabel(r.street_id, r.h3_r9_cell, sector),
      openHours: Math.round(avgAge),
      slaHours,
      stress,
    });
  }
  return rows;
}

function toMapPoints(rows: ReportRow[]): MapPoint[] {
  // One circle per sector+service+priority group to keep the map readable.
  // Unknown/out-of-scope sector IDs are kept in table/KPIs but not plotted on the sector map.
  const grouped = new Map<string, ReportRow[]>();
  for (const r of rows) {
    if (r.sector === OUT_OF_SCOPE_SECTOR_ID) continue;
    const key = `${r.sector}|${r.service}|${r.priority}`;
    const arr = grouped.get(key) || [];
    arr.push(r);
    grouped.set(key, arr);
  }
  const points: MapPoint[] = [];
  for (const [key, arr] of grouped) {
    const [sectorId, service, priority] = key.split("|") as [
      string,
      Service,
      Priority,
    ];
    const reports = arr.reduce((a, b) => a + b.reports, 0);
    const stress = Math.round(
      arr.reduce((a, b) => a + b.stress, 0) / arr.length,
    );
    const top = [...arr].sort((a, b) => b.stress - a.stress)[0];
    points.push({
      id: key,
      sectorId,
      label: `${SERVICE_LABELS[service]} — ${top?.street || sectorLabel(sectorId)}`,
      priority,
      stress,
      reports,
    });
  }
  return points.sort((a, b) => b.stress - a.stress);
}

const EMPTY_ROWS: ReportRow[] = [];

export default function App() {
  const [sector, setSector] = useState<string>("all");
  const [service, setService] = useState<string>("all");
  const [status, setStatus] = useState<string>("all");
  const [priority, setPriority] = useState<string>("all");

  const [rows, setRows] = useState<ReportRow[]>(EMPTY_ROWS);
  const [source, setSource] = useState<DataSource>(
    config.demoMode ? "demo" : "live",
  );
  const [loading, setLoading] = useState<boolean>(!config.demoMode);
  const [lastUpdated, setLastUpdated] = useState<string>("");
  const [crises, setCrises] = useState<CrisisCard[]>([]);
  const [crisisState, setCrisisState] = useState<CrisisState>(
    config.demoMode ? "demo-disabled" : "unavailable",
  );

  useEffect(() => {
    let cancelled = false;
    async function load() {
      if (config.demoMode) {
        setRows(EMPTY_ROWS);
        setSource("demo");
        setCrises([]);
        setCrisisState("demo-disabled");
        setLoading(false);
        return;
      }
      setLoading(true);
      const [summary, stress, crisisCards] = await Promise.all([
        fetchView<StreetSummaryRow>("v_street_service_summary"),
        fetchView<StressRow>("v_street_stress_index"),
        fetchView<CrisisCard>("v_public_crisis_cards"),
      ]);
      if (cancelled) return;

      const hasLiveSignal = summary !== null || stress !== null;
      const liveRows = buildRowsFromLive(summary, stress);
      if (hasLiveSignal && liveRows.length > 0) {
        setRows(liveRows);
        setSource("live");
        setLastUpdated(new Date().toLocaleString("ar-EG"));
      } else if (hasLiveSignal && liveRows.length === 0) {
        // Connected to Supabase but no public aggregated rows (or below k threshold) yet.
        setRows([]);
        setSource("live-empty");
        setLastUpdated(new Date().toLocaleString("ar-EG"));
      } else {
        // Config exists but views couldn't be read (missing deploy/RLS/network).
        setRows(EMPTY_ROWS);
        setSource("fallback");
      }

      if (Array.isArray(crisisCards)) {
        setCrises(crisisCards);
        setCrisisState(crisisCards.length > 0 ? "live" : "none");
      } else {
        setCrises([]);
        setCrisisState("unavailable");
      }
      setLoading(false);
    }
    void load();
    return () => {
      cancelled = true;
    };
  }, []);

  const filtered = useMemo(
    () =>
      rows.filter(
        (r) =>
          (sector === "all" || r.sector === sector) &&
          (service === "all" || r.service === service) &&
          (status === "all" || r.status === status) &&
          (priority === "all" || r.priority === priority),
      ),
    [rows, sector, service, status, priority],
  );

  const kpis = useMemo(() => {
    const total = filtered.reduce((a, b) => a + b.reports, 0);
    const resolved = filtered
      .filter((r) => r.status === "resolved")
      .reduce((a, b) => a + b.reports, 0);
    const urgent = filtered
      .filter((r) => r.priority === "urgent")
      .reduce((a, b) => a + b.reports, 0);
    const open = filtered.filter((r) => r.status !== "resolved");
    const avgResp = open.length
      ? Math.round(
          open.reduce((a, b) => a + Math.min(b.openHours, b.slaHours), 0) /
            open.length,
        )
      : 0;
    const avgStress = filtered.length
      ? Math.round(filtered.reduce((a, b) => a + b.stress, 0) / filtered.length)
      : 0;
    const resolutionRate = total ? Math.round((resolved / total) * 100) : 0;
    return { total, resolved, urgent, avgResp, avgStress, resolutionRate };
  }, [filtered]);

  const streetRanking = useMemo(
    () =>
      [...filtered].sort(
        (a, b) => b.stress - a.stress || b.reports - a.reports,
      ),
    [filtered],
  );
  const mapPoints = useMemo(() => toMapPoints(filtered), [filtered]);

  function exportCsv() {
    const header = [
      "الشارع/المجموعة",
      "القطاع",
      "الخدمة",
      "الأولوية",
      "الحالة",
      "بلاغات مجمعة",
      "مبلّغون مستقلون",
      "ساعات مفتوحة",
      "SLA ساعة",
      "مؤشر العبء",
    ];
    // K-anonymity guard: only export aggregated data meeting MIN_K_ANONYMITY (see kAnonymity.ts).
    const rowsOut = applyKAnonymity(filtered).map((r) => [
      r.street,
      SECTORS.find((s) => s.id === r.sector)?.name || r.sector,
      SERVICE_LABELS[r.service],
      PRIORITY_LABELS[r.priority],
      STATUS_LABELS[r.status],
      r.reports,
      r.reporters,
      r.openHours,
      r.slaHours,
      r.stress,
    ]);
    const csv = [header, ...rowsOut]
      .map((row) =>
        row.map((v) => `"${String(v).replace(/"/g, '""')}"`).join(","),
      )
      .join("\n");
    // UTF-8 BOM so Excel/Arabic opens columns correctly.
    const blob = new Blob(["\uFEFF" + csv], {
      type: "text/csv;charset=utf-8;",
    });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `dar-el-salam-report-${new Date().toISOString().slice(0, 10)}.csv`;
    a.click();
    URL.revokeObjectURL(a.href);
  }

  const sourceBadge =
    source === "live"
      ? { cls: "live", text: "بيانات حية (Supabase)" }
      : source === "live-empty"
        ? {
            cls: "live",
            text: "متصل بـ Supabase (لا توجد بيانات مجمعة كافية بعد)",
          }
        : source === "fallback"
          ? {
              cls: "demo",
              text: "تعذر قراءة البيانات الحية — لا توجد بيانات معروضة",
            }
          : { cls: "demo", text: "وضع تجريبي: إعدادات Supabase غير مضبوطة" };

  const sourceDetail =
    source === "live"
      ? `مصدر: v_street_service_summary + v_street_stress_index (قراءة عامة anon/RLS). آخر تحديث: ${lastUpdated || "—"}.`
      : source === "live-empty"
        ? `متصل بـ Supabase لكن لا توجد صفوف مجمّعة مستوفية k-anonymity ≥ ${MIN_K_ANONYMITY} بعد. لا يتم عرض بيانات وهمية. آخر فحص: ${lastUpdated || "—"}.`
        : source === "fallback"
          ? "تم ضبط Supabase لكن تعذر قراءة العروض العامة الآن (تحقق من النشر/الصلاحيات). لا يتم عرض بيانات وهمية."
          : "لم يتم ضبط متغيرات Supabase العامة. لا يتم عرض بيانات وهمية.";

  const crisisBanner = (() => {
    if (crisisState === "live" && crises.length > 0) {
      const c = crises[0];
      return {
        tone: "active",
        title: c.title_ar || "أزمة خدمة نشطة (مجمّعة)",
        summary: c.summary_ar || "تم رصد إشارة أزمة مجمعة ضمن النطاق.",
        status: c.status || "نشطة",
        safety:
          c.safety_guidance_ar ||
          "اتبع إرشادات السلامة الرسمية وتجنب مصدر الخطر.",
        affected: c.affected_count_agg ?? "—",
        updated: c.last_update_at
          ? new Date(c.last_update_at).toLocaleString("ar-EG")
          : lastUpdated || "—",
        note: "المصدر: v_public_crisis_cards (Supabase). لا نقاط فردية.",
      };
    }
    if (crisisState === "none") {
      return {
        tone: "none",
        title: "لا توجد أزمات نشطة حاليًا",
        summary: "لم يتم رصد أزمة مجمعة مستوفية لعتبة الخصوصية والنشر.",
        status: "غير نشطة",
        safety:
          "في حالة خطر مباشر اتصل بأرقام الطوارئ (كهرباء 121 / مياه 125 / صرف 175 / غاز 129).",
        affected: "0",
        updated: lastUpdated || "—",
        note: "المصدر: v_public_crisis_cards (Supabase).",
      };
    }
    if (crisisState === "demo-disabled") {
      return {
        tone: "muted",
        title: "حالة الأزمات غير متاحة (وضع تجريبي)",
        summary: "لم يتم ضبط Supabase، لذلك لا يمكن التحقق من الأزمات الحية.",
        status: "غير متحقق",
        safety: "لا يتم عرض بيانات أزمات وهمية.",
        affected: "—",
        updated: "—",
        note: "اضبط إعدادات Supabase لقراءة v_public_crisis_cards.",
      };
    }
    return {
      tone: "muted",
      title: "تعذر التحقق من حالة الأزمات حاليًا",
      summary:
        "لم يمكن قراءة بيانات الأزمات من Supabase. لا يتم عرض بيانات أزمات وهمية.",
      status: "غير متحقق",
      safety: "في حالة خطر مباشر اتصل بالطوارئ المختصة.",
      affected: "—",
      updated: lastUpdated || "—",
      note: "تحقق من نشر v_public_crisis_cards وصلاحيات القراءة العامة.",
    };
  })();

  return (
    <div className="app">
      <header className="header no-print">
        <div>
          <div className="eyebrow">عين الشارع — لوحة القرار</div>
          <h1>متابعة خدمات دار السلام</h1>
          <p className="sub">
            تقرير مجمّع للقطاعات الأربعة. لا بيانات شخصية للمبلّغين. k-anonymity ≥{" "}
            {MIN_K_ANONYMITY}.
          </p>
        </div>
        <div className="header-actions">
          <button type="button" className="btn" onClick={exportCsv}>
            ⬇ تصدير CSV
          </button>
          <button
            type="button"
            className="btn primary"
            onClick={() => window.print()}
          >
            🖨 طباعة / PDF
          </button>
        </div>
      </header>

      <main className="container">
        <section
          className={`crisis-banner ${crisisBanner.tone === "none" ? "ok" : crisisBanner.tone === "muted" ? "muted" : ""}`}
          aria-label="حالة الأزمات"
        >
          <div className="crisis-badge">
            {crisisBanner.tone === "active"
              ? "🚨 أزمة نشطة (مجمّعة)"
              : crisisBanner.tone === "none"
                ? "✅ حالة الأزمات"
                : "ℹ️ حالة الأزمات"}
          </div>
          <div className="crisis-grid">
            <div>
              <h2>{crisisBanner.title}</h2>
              <p>{crisisBanner.summary}</p>
              <p>
                <strong>الحالة:</strong> {crisisBanner.status}
              </p>
              <p>
                <strong>إرشاد سلامة:</strong> {crisisBanner.safety}
              </p>
            </div>
            <div className="crisis-stats">
              <div className="cstat">
                <span className="n">{crisisBanner.affected}</span>
                <span className="l">متضررون (مجمّع)</span>
              </div>
              <div className="cstat">
                <span className="n">
                  {crisisState === "live" ? crises.length : 0}
                </span>
                <span className="l">أزمات نشطة معروضة</span>
              </div>
              <div className="cstat">
                <span className="n">≥{MIN_K_ANONYMITY}</span>
                <span className="l">عتبة k-anonymity</span>
              </div>
            </div>
          </div>
          <div className="crisis-meta">
            آخر تحديث: {crisisBanner.updated} · {crisisBanner.note}
          </div>
        </section>

        <section aria-label="مؤشرات الأداء">
          <div className="section-title">
            <h2>مؤشرات الأداء (KPIs)</h2>
            <span
              className={`source-badge ${sourceBadge.cls}`}
              aria-label="حالة مصدر البيانات"
            >
              {sourceBadge.text}
            </span>
          </div>
          <p className="muted small">
            {sourceDetail} {loading ? "جارٍ التحميل…" : ""}
          </p>
          <div className="kpis">
            <div className="kpi">
              <div className="kpi-n">{kpis.total}</div>
              <div className="kpi-l">إجمالي البلاغات المجمّعة</div>
            </div>
            <div className="kpi">
              <div className="kpi-n">{kpis.avgResp} س</div>
              <div className="kpi-l">متوسط زمن ضمن SLA (مفتوحة)</div>
            </div>
            <div className="kpi">
              <div className="kpi-n">{kpis.resolutionRate}%</div>
              <div className="kpi-l">نسبة الحل</div>
            </div>
            <div className="kpi">
              <div className="kpi-n">{kpis.avgStress}</div>
              <div className="kpi-l">متوسط مؤشر العبء (CSSI)</div>
            </div>
            <div className="kpi urgent">
              <div className="kpi-n">{kpis.urgent}</div>
              <div className="kpi-l">بلاغات عاجلة مجمّعة</div>
            </div>
          </div>
        </section>

        <section className="panel" aria-label="خريطة الأولوية">
          <div className="section-title">
            <h2>خريطة دار السلام — دوائر الأولوية المجمّعة</h2>
            <span className="muted small">
              OpenStreetMap + MapLibre GL · بدون نقاط فردية
            </span>
          </div>
          <Suspense
            fallback={
              <div
                className="muted small"
                role="status"
                aria-live="polite"
                style={{ padding: "1rem", textAlign: "center" }}
              >
                جارٍ تحميل الخريطة…
              </div>
            }
          >
            <DashboardMap
              points={mapPoints}
              sourceLabel={
                source === "live"
                  ? "بيانات حية مجمّعة (Supabase)"
                  : source === "live-empty"
                    ? "Supabase متصل — لا بيانات مجمّعة كافية (k<3)"
                    : source === "fallback"
                      ? "تعذر قراءة Supabase — لا بيانات معروضة"
                      : "وضع تجريبي — لا بيانات حية"
              }
            />
          </Suspense>
        </section>

        <ModerationQueue />

        <section className="panel" aria-label="الفلاتر">
          <div className="section-title">
            <h2>تصفية فورية</h2>
          </div>
          <div className="filters no-print">
            <label>
              القطاع
              <select
                value={sector}
                onChange={(e) => setSector(e.target.value)}
              >
                <option value="all">كل القطاعات (دار السلام)</option>
                {SECTORS.map((s) => (
                  <option key={s.id} value={s.id}>
                    {s.name}
                  </option>
                ))}
                <option value={OUT_OF_SCOPE_SECTOR_ID}>
                  غير محدد / خارج النطاق
                </option>
              </select>
            </label>
            <label>
              الخدمة
              <select
                value={service}
                onChange={(e) => setService(e.target.value)}
              >
                <option value="all">كل الخدمات</option>
                {Object.entries(SERVICE_LABELS).map(([k, v]) => (
                  <option key={k} value={k}>
                    {v}
                  </option>
                ))}
              </select>
            </label>
            <label>
              الحالة
              <select
                value={status}
                onChange={(e) => setStatus(e.target.value)}
              >
                <option value="all">كل الحالات</option>
                {Object.entries(STATUS_LABELS).map(([k, v]) => (
                  <option key={k} value={k}>
                    {v}
                  </option>
                ))}
              </select>
            </label>
            <label>
              الأولوية
              <select
                value={priority}
                onChange={(e) => setPriority(e.target.value)}
              >
                <option value="all">كل الأولويات</option>
                {Object.entries(PRIORITY_LABELS).map(([k, v]) => (
                  <option key={k} value={k}>
                    {v}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <div className="filter-summary print-only">
            القطاع: {sector === "all" ? "الكل" : sectorLabel(sector)} | الخدمة:{" "}
            {service === "all" ? "الكل" : SERVICE_LABELS[service as Service]} |
            الحالة:{" "}
            {status === "all" ? "الكل" : STATUS_LABELS[status as Status]} |
            الأولوية:{" "}
            {priority === "all"
              ? "الكل"
              : PRIORITY_LABELS[priority as Priority]}
          </div>
        </section>

        <section className="panel" aria-label="ترتيب الشوارع">
          <div className="section-title">
            <h2>ترتيب الشوارع/المجموعات حسب الأولوية والعبء</h2>
            <span className="muted">مجمّع — بدون بيانات مبلّغين</span>
          </div>
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>الشارع/المجموعة</th>
                  <th>القطاع</th>
                  <th>الخدمة</th>
                  <th>الأولوية</th>
                  <th>الحالة</th>
                  <th>بلاغات</th>
                  <th>مبلّغون مستقلون</th>
                  <th>SLA</th>
                  <th>CSSI</th>
                </tr>
              </thead>
              <tbody>
                {streetRanking.map((r) => (
                  <tr key={r.id}>
                    <td>{r.street}</td>
                    <td>{sectorLabel(r.sector)}</td>
                    <td>{SERVICE_LABELS[r.service]}</td>
                    <td>
                      <span className={`pill p-${r.priority}`}>
                        {PRIORITY_LABELS[r.priority]}
                      </span>
                    </td>
                    <td>{STATUS_LABELS[r.status]}</td>
                    <td>{r.reports}</td>
                    <td>
                      {r.reporters >= 3 ? `${r.reporters} (≥3)` : "< 3 (مخفي)"}
                    </td>
                    <td>
                      {r.openHours}س / {r.slaHours}س
                    </td>
                    <td>
                      <span
                        className={`stress ${r.stress >= 70 ? "high" : r.stress >= 40 ? "med" : "low"}`}
                      >
                        {r.stress}
                      </span>
                    </td>
                  </tr>
                ))}
                {streetRanking.length === 0 && (
                  <tr>
                    <td colSpan={9} className="empty">
                      {loading
                        ? "جارٍ تحميل البيانات…"
                        : source === "live-empty"
                          ? "وضع تجريبي/حي محدود: لم تتوفر بيانات مجمّعة كافية للعرض العام (k < 3)."
                          : source === "fallback" || source === "demo"
                            ? "لا توجد بيانات حية معروضة. اربط Supabase أو فعّل النشر لعرض المؤشر المجمع."
                            : "لا توجد صفوف مطابقة للفلاتر الحالية."}
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </section>

        <section className="panel" aria-label="مساهمات الحرفيين">
          <div className="section-title">
            <h2>مساهمات الحرفيين والمقتربات المجتمعية (مجهولة الهوية)</h2>
            <span className="muted small">
              عرض توضيحي ثابت — لا يُقرأ من Supabase بعد (خارج نطاق البيانات
              الحية الحالي)
            </span>
          </div>
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>الدور (مجهول)</th>
                  <th>القطاع</th>
                  <th>المبادرة</th>
                  <th>الحالة</th>
                  <th>الأثر (مجمّع)</th>
                </tr>
              </thead>
              <tbody>
                {ARTISAN_CONTRIBS.map((c, i) => (
                  <tr key={i}>
                    <td>{c.role}</td>
                    <td>{c.sector}</td>
                    <td>{c.initiative}</td>
                    <td>{c.status}</td>
                    <td>{c.impact}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <p className="muted small">
            * لا تُعرض أسماء أو أرقام أو عناوين. أي مساهمة فردية تظهر فقط بموافقة
            صريحة وباسم مستعار (غير مفعّل في هذا العرض).
          </p>
        </section>
      </main>

      <footer className="footer">
        <div>
          حي دار السلام — المنطقة الجنوبية، القاهرة. التقرير للمتابعة التشغيلية
          داخل النطاق فقط.
        </div>
        <div className="muted small">
          الخصوصية: لا PII، لا مواقع منازل، تجميع k-anonymity ≥{" "}
          {MIN_K_ANONYMITY}. مصدر البيانات موضّح بالأعلى (حي/تجريبي/تعذر اتصال).
        </div>
      </footer>
    </div>
  );
}
