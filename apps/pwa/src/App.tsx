import React, {
  lazy,
  Suspense,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { CATEGORIES, CONTACTS, OUT_OF_SCOPE, SECTORS } from "./data";
import { config } from "./config";
import { fetchMapsManifest } from "./maps";
import {
  listReports,
  pruneSynced,
  resetForRetry,
  saveReport,
  syncOutbox,
} from "./outbox";
import { stripExifToDataUrl } from "./exif";

// Simple React ErrorBoundary for Map loading failures
interface MapErrorBoundaryProps {
  children: React.ReactNode;
  onRetry?: () => void;
}

class MapErrorBoundary extends React.Component<
  MapErrorBoundaryProps,
  { hasError: boolean }
> {
  constructor(props: MapErrorBoundaryProps) {
    super(props);
    this.state = { hasError: false };
  }

  static getDerivedStateFromError(_error: Error) {
    return { hasError: true };
  }

  componentDidCatch(error: Error, info: { componentStack: string }) {
    console.error("Map ErrorBoundary caught:", error, info);
  }

  private handleRetry = () => {
    // Reset error state first so children re-mount, then let parent reload lazy chunk
    this.setState({ hasError: false }, () => this.props.onRetry?.());
  };

  render() {
    if (this.state.hasError) {
      return (
        <div
          role="status"
          className="muted"
          style={{ textAlign: "center", padding: "2rem" }}
        >
          <strong>تعذر تحميل الخريطة</strong>
          <br />
          حدث خطأ أثناء تحميل مكتبة MapLibre. اضغط الزر أدناه لإعادة المحاولة.
          <button
            type="button"
            className="btn btn-primary"
            style={{ marginTop: "1rem" }}
            onClick={this.handleRetry}
          >
            إعادة المحاولة
          </button>
        </div>
      );
    }
    return this.props.children;
  }
}

import { imagePHash, isNearDuplicate } from "./phash";

// Lazy-loaded MapLibre component (code-split, ~268 KB gzip deferred).
// Factory lets retry create a fresh lazy wrapper so a rejected chunk import is re-attempted.
const loadMapComponent = () => lazy(() => import("./DarElSalamMap"));

const MapLoadingFallback = () => (
  <div
    role="status"
    className="muted"
    style={{ textAlign: "center", padding: "2rem" }}
  >
    <strong>جارٍ تحميل الخريطة...</strong>
    <br />
    سيتم عرض الخريطة بعد دقائق من تحميل الصفحة
  </div>
);
import { CommunityHub } from "./CommunityHub";
import { LocalDirectory } from "./LocalDirectory";
import { GreenCampaigns } from "./GreenCampaigns";
import { NeighborhoodNotices } from "./NeighborhoodNotices";
import { ElderModeBar, type ElderModeState } from "./ElderModeBar";
import { classifyBoundary, type BoundaryCheck } from "./geo";
import type {
  AppView,
  OutboxReport,
  ReportDraft,
  ServiceCategory,
  ViewMode,
} from "./types";

const EMERGENCY = CONTACTS.filter(
  (c) => c.emergency && ["129", "121", "125", "175"].includes(c.phone),
);
const ESCALATION = CONTACTS.filter((c) =>
  ["16528", "0225272350"].includes(c.phone),
);
const MODE_KEY = "ain-el-share3-access-mode";

const emptyDraft: ReportDraft = {
  category: null,
  description: "",
  sectorId: "",
  locationMode: "manual",
  landmark: "",
};

function speakRaw(text: string): boolean {
  if (!("speechSynthesis" in window)) return false;
  window.speechSynthesis.cancel();
  const u = new SpeechSynthesisUtterance(text);
  u.lang = "ar-EG";
  u.rate = 0.95;
  window.speechSynthesis.speak(u);
  return true;
}

function categoryLabel(id: ServiceCategory | null) {
  return CATEGORIES.find((c) => c.id === id)?.label || "لم يتم الاختيار";
}

function statusLabel(
  status: OutboxReport["status"],
  failureKind?: OutboxReport["failureKind"],
) {
  switch (status) {
    case "synced":
      return "تم الإرسال";
    case "syncing":
      return "جارٍ الإرسال";
    case "failed_retryable":
      return failureKind === "fatal"
        ? "تعذّر الإرسال — راجع البلاغ وأعد المحاولة"
        : "فشل مؤقت — ستُعاد المحاولة تلقائيًا";
    default:
      return "في طابور الإرسال (أوفلاين)";
  }
}

export default function App() {
  const [view, setView] = useState<AppView>("home");
  const [online, setOnline] = useState<boolean>(navigator.onLine);
  const [mode, setMode] = useState<ViewMode>(() => {
    const saved = localStorage.getItem(MODE_KEY);
    return saved === "simple" ||
      saved === "high-contrast" ||
      saved === "large-text" ||
      saved === "standard"
      ? saved
      : "standard";
  });
  const [elderMode, setElderMode] = useState<ElderModeState>({
    enabled: false,
    fontScale: 1,
    highContrast: false,
    voiceAssist: false,
  });
  const [draft, setDraft] = useState<ReportDraft>(emptyDraft);
  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [queue, setQueue] = useState<OutboxReport[]>([]);
  const [notice, setNotice] = useState<string>("");
  const [mapsKMin, setMapsKMin] = useState<number | null>(null);
  const [saving, setSaving] = useState(false);
  const [syncing, setSyncing] = useState(false);
  const [listening, setListening] = useState(false);
  const [picked, setPicked] = useState<{ lat: number; lng: number } | null>(
    null,
  );
  const [MapComponent, setMapComponent] = useState(loadMapComponent);
  const handleMapRetry = () => setMapComponent(() => loadMapComponent());
  const [boundary, setBoundary] = useState<BoundaryCheck | null>(null);
  const recognitionRef = useRef<any>(null);

  useEffect(() => {
    localStorage.setItem(MODE_KEY, mode);
  }, [mode]);

  useEffect(() => {
    const on = () => {
      setOnline(true);
      void syncNow();
    };
    const off = () => setOnline(false);
    window.addEventListener("online", on);
    window.addEventListener("offline", off);
    void refreshQueue();
    void pruneSynced().catch(() => {
      /* privacy pruning is best-effort */
    });
    void fetchMapsManifest().then((m) => {
      if (m) setMapsKMin(m.k_anonymity ?? 3);
    });
    if (navigator.onLine) void syncNow();
    // Automatic retry loop: syncOutbox itself respects per-report backoff windows.
    const retryTimer = window.setInterval(() => {
      if (navigator.onLine) void syncNow();
    }, 60_000);
    return () => {
      window.removeEventListener("online", on);
      window.removeEventListener("offline", off);
      window.clearInterval(retryTimer);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function speak(text: string) {
    if (!speakRaw(text))
      setNotice(
        "المتصفح لا يدعم القراءة الصوتية. يمكنك قراءة النص بدلًا من ذلك.",
      );
  }

  async function refreshQueue() {
    try {
      setQueue(await listReports());
    } catch {
      /* ignore */
    }
  }

  async function syncNow(onlyId?: string) {
    if (!navigator.onLine) return;
    setSyncing(true);
    try {
      const res = await syncOutbox(onlyId);
      await refreshQueue();
      if (!res.skipped) {
        if (res.sent > 0 && res.conflicts > 0) {
          setNotice(
            `تمت مزامنة ${res.sent + res.conflicts} بلاغ (منها ${res.conflicts} كان مُرسلًا سابقًا وطابقه الخادم بالمعرف).`,
          );
        } else if (res.sent > 0) {
          setNotice(
            `تم إرسال ${res.sent} بلاغ إلى Supabase بنجاح (باستخدام المفتاح العام مع RLS).`,
          );
        } else if (res.conflicts > 0) {
          setNotice(
            `${res.conflicts} بلاغ طابق سجلًا موجودًا على الخادم واعتُبر مُرسلًا — لا تكرار.`,
          );
        } else if (res.failed > 0) {
          setNotice(
            `تعذر إرسال ${res.failed} بلاغ الآن. ستُعاد المحاولة تلقائيًا، أو اضغط «إعادة المحاولة» من بلاغاتي.`,
          );
        }
      }
    } finally {
      setSyncing(false);
    }
  }

  async function retryOne(id: string) {
    await resetForRetry(id);
    await refreshQueue();
    await syncNow(id);
  }

  const modeClass = useMemo(() => {
    const elderHighContrast = elderMode.enabled && elderMode.highContrast;
    return [
      "app",
      mode === "simple" ? "mode-simple" : "",
      mode === "high-contrast" || elderHighContrast ? "mode-high-contrast" : "",
      mode === "large-text" ? "mode-large-text" : "",
      elderMode.enabled ? "mode-elder" : "",
    ]
      .filter(Boolean)
      .join(" ");
  }, [mode, elderMode]);

  function go(v: AppView) {
    setView(v);
    setNotice("");
    if (v === "report") {
      setStep(1);
    }
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  function startVoice() {
    const SR =
      (window as any).SpeechRecognition ||
      (window as any).webkitSpeechRecognition;
    if (!SR) {
      setNotice("المتصفح لا يدعم الإملاء الصوتي. يمكنك كتابة الوصف.");
      return;
    }
    const rec = new SR();
    recognitionRef.current = rec;
    rec.lang = "ar-EG";
    rec.interimResults = false;
    rec.maxAlternatives = 1;
    rec.onresult = (e: any) => {
      const text = e.results?.[0]?.[0]?.transcript || "";
      setDraft((d) => ({
        ...d,
        description: (d.description ? d.description + " " : "") + text,
      }));
      setListening(false);
    };
    rec.onerror = () => {
      setListening(false);
      setNotice("تعذر تشغيل الصوت. جرّب الكتابة.");
    };
    rec.onend = () => setListening(false);
    setListening(true);
    rec.start();
  }

  function stopVoice() {
    recognitionRef.current?.stop?.();
    setListening(false);
  }

  async function onImage(file?: File | null) {
    if (!file) return;
    try {
      const { dataUrl, stripped } = await stripExifToDataUrl(file);
      let phash: string | undefined;
      try {
        phash = await imagePHash(dataUrl);
      } catch {
        /* hash optional */
      }
      if (phash) {
        const existing = queue
          .map((r) => r.imagePHash)
          .filter(Boolean) as string[];
        if (isNearDuplicate(phash, existing)) {
          setNotice(
            "تنبيه: هذه الصورة مطابقة تقريبًا لصورة بلاغ محفوظ سابقًا على هذا الجهاز. لم يتم إرفاقها لتجنب التكرار.",
          );
          setDraft((d) => ({
            ...d,
            imageDataUrl: undefined,
            imageName: undefined,
            imagePHash: undefined,
          }));
          return;
        }
      }
      setDraft((d) => ({
        ...d,
        imageDataUrl: dataUrl,
        imageName: file.name,
        imagePHash: phash,
      }));
      setNotice(
        stripped
          ? "تم تجهيز الصورة وحذف بيانات الموقع/EXIF من النسخة المحفوظة."
          : "تم حفظ الصورة.",
      );
    } catch {
      setNotice("تعذر تجهيز الصورة. يمكنك الإرسال بدون صورة.");
    }
  }

  function applyPickedLocation(loc: {
    lat: number;
    lng: number;
    boundary: BoundaryCheck;
  }) {
    setPicked({ lat: loc.lat, lng: loc.lng });
    setBoundary(loc.boundary);
    setDraft((d) => ({
      ...d,
      locationMode: "gps",
      lat: loc.lat,
      lng: loc.lng,
      sectorId:
        loc.boundary.inScope && loc.boundary.sectorId
          ? loc.boundary.sectorId
          : d.sectorId,
    }));
  }

  function useGps() {
    if (!navigator.onLine) {
      setNotice(
        "أنت أوفلاين حاليًا؛ لا يمكن استخدام GPS. اختر القطاع يدويًا أو حدّد الموقع على الخريطة.",
      );
      return;
    }
    if (!navigator.geolocation) {
      setNotice("تحديد الموقع غير متاح على هذا الجهاز. اختر القطاع يدويًا.");
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const lat = Number(pos.coords.latitude.toFixed(5));
        const lng = Number(pos.coords.longitude.toFixed(5));
        applyPickedLocation({ lat, lng, boundary: classifyBoundary(lng, lat) });
        setNotice(
          "تم تحديد الموقع تقريبًا. راجع تنبيه النطاق الحدودي واختر القطاع الصحيح.",
        );
      },
      () =>
        setNotice(
          "لم نقدر نحدد الموقع (ربما رُفض الإذن). اختر القطاع والشارع/العلامة يدويًا أو استخدم دبوس الخريطة.",
        ),
      { enableHighAccuracy: true, timeout: 10000, maximumAge: 60000 },
    );
  }

  async function submit() {
    if (!draft.category || !draft.sectorId) {
      setNotice("من فضلك اختر نوع المشكلة والقطاع.");
      return;
    }
    setSaving(true);
    try {
      const saved = await saveReport(draft, !!draft.imageDataUrl);
      setQueue((q) => [saved, ...q]);
      setDraft(emptyDraft);
      setStep(3);
      setNotice(
        "تم حفظ البلاغ على جهازك. سيُرسل تلقائيًا عند توفر اتصال (أو راجع الأرقام للاتصال المباشر).",
      );
      speak("تم حفظ البلاغ على جهازك.");
      void syncNow(saved.id);
    } catch {
      setNotice("حدث خطأ أثناء الحفظ المحلي. جرّب مرة أخرى.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className={modeClass}>
      <a className="skip-link" href="#main">
        تخطّي إلى المحتوى
      </a>
      <header className="topbar">
        <div className="brand" role="banner">
          <div className="brand-mark" aria-hidden="true">
            👁️
          </div>
          <div>
            <div className="brand-title">عين الشارع</div>
            <div className="brand-sub">دار السلام — القاهرة</div>
          </div>
        </div>
        <div className="status-wrap">
          <span
            className={`status-pill ${online ? "online" : "offline"}`}
            aria-live="polite"
          >
            <span className="dot" aria-hidden="true" />
            {online ? "متصل بالإنترنت" : "أوفلاين — الحفظ شغال"}
          </span>
          <button
            type="button"
            className="btn btn-ghost"
            onClick={() => go("status")}
          >
            بلاغاتي ({queue.length})
          </button>
        </div>
      </header>

      <div className="access-bar" aria-label="إعدادات الوصول">
        <span className="access-label">وضع الوصول:</span>
        <button
          type="button"
          className={`chip ${mode === "standard" ? "active" : ""}`}
          onClick={() => setMode("standard")}
          aria-pressed={mode === "standard"}
        >
          قياسي
        </button>
        <button
          type="button"
          className={`chip ${mode === "simple" ? "active" : ""}`}
          onClick={() => setMode("simple")}
          aria-pressed={mode === "simple"}
        >
          مبسط
        </button>
        <button
          type="button"
          className={`chip ${mode === "high-contrast" ? "active" : ""}`}
          onClick={() => setMode("high-contrast")}
          aria-pressed={mode === "high-contrast"}
        >
          تباين عالي
        </button>
        <button
          type="button"
          className={`chip ${mode === "large-text" ? "active" : ""}`}
          onClick={() => setMode("large-text")}
          aria-pressed={mode === "large-text"}
        >
          خط كبير 200%
        </button>
        <button
          type="button"
          className="chip"
          onClick={() =>
            speak(
              "عين الشارع. يمكنك الإبلاغ عن مشكلة كهرباء أو مياه أو صرف أو غاز أو شارع. يمكنك الحفظ بدون إنترنت.",
            )
          }
          aria-label="قراءة مساعدة صوتية"
        >
          🔊 قراءة
        </button>
      </div>

      <main
        id="main"
        className="container"
        tabIndex={-1}
        style={
          elderMode.enabled
            ? { fontSize: `${elderMode.fontScale * 100}%` }
            : undefined
        }
      >
        {config.demoMode && (
          <div className="notice" role="status">
            وضع تجريبي (Demo): لم يتم ضبط إعدادات Supabase بعد. يعمل الحفظ
            المحلي والخرائط والأدلة بدون اتصال، ولن يتم إرسال البلاغات للسحابة
            حتى إعداد المتغيرات.
          </div>
        )}
        {notice && (
          <div className="notice" role="status" aria-live="polite">
            {notice}
          </div>
        )}
        {mapsKMin !== null && (
          <div className="notice" role="status">
            خريطة دار السلام المجمّعة متاحة (k-anonymity ≥ {mapsKMin}) — بدون
            بيانات شخصية أو نقاط فردية.
          </div>
        )}

        <ElderModeBar
          onEmergency={() => go("emergency")}
          onPharmacy={() => {
            setNotice("");
            go("local");
          }}
          onDirectory={() => {
            setNotice("");
            go("local");
          }}
          onReport={() => go("report")}
          onSpeak={speak}
          onChange={setElderMode}
        />

        {view === "home" && (
          <section aria-label="الرئيسية">
            <div className="hero">
              <h1>بلّغ عن مشكلة في دار السلام</h1>
              <p className="lead">
                3 خطوات بسيطة. خريطة فعلية وحفظ بدون إنترنت. بياناتك محفوظة
                والخصوصية أولًا.
              </p>
            </div>

            <div className="grid-2" aria-label="اختيار نوع المشكلة">
              {CATEGORIES.map((c) => (
                <button
                  type="button"
                  key={c.id}
                  className="big-card"
                  style={{ borderColor: c.color }}
                  onClick={() => {
                    setDraft((d) => ({ ...d, category: c.id }));
                    go("report");
                  }}
                  aria-label={`الإبلاغ عن مشكلة ${c.label}. ${c.hint}`}
                >
                  <span className="big-icon" aria-hidden="true">
                    {c.icon}
                  </span>
                  <span className="big-title">{c.label}</span>
                  <span className="big-hint">{c.hint}</span>
                </button>
              ))}
            </div>

            <button
              type="button"
              className="danger-cta"
              onClick={() => go("emergency")}
            >
              <span aria-hidden="true">🚨</span>
              <span>
                <strong>خطر طارئ / ريحة غاز / سلك مكشوف</strong>
                <small>افتح إرشادات السلامة وأرقام الطوارئ فورًا</small>
              </span>
            </button>

            <div className="quick-links">
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => go("directory")}
              >
                📞 دليل الجهات والأرقام
              </button>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => go("local")}
              >
                🏪 دليل الخدمات المحلي
              </button>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => go("map")}
              >
                🗺️ خريطة دار السلام الفعلية
              </button>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => go("status")}
              >
                📥 بلاغاتي
              </button>
            </div>

            <div className="upcoming-row" aria-label="ميزات قيد التطوير">
              <span className="soon-badge">قريبًا</span> بوت تليجرام للإبلاغ
              <span className="soon-badge">قريبًا</span> التعرف الصوتي المحلي
              (whisper.cpp)
            </div>

            <p className="privacy-note">
              <strong>خصوصيتك:</strong> لا نطلب اسمك أو رقمك. الموقع اختياري.
              الصور تُنظّف من بيانات EXIF على جهازك قبل الحفظ.
            </p>
          </section>
        )}

        {view === "report" && (
          <section aria-label="تسجيل بلاغ">
            <div className="section-head">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => go("home")}
              >
                ← رجوع
              </button>
              <h1>تسجيل بلاغ</h1>
            </div>
            <div className="steps" aria-label="خطوات البلاغ">
              {["١. الصورة/الوصف", "٢. النوع والمكان", "٣. تأكيد الحفظ"].map(
                (label, i) => (
                  <div
                    key={label}
                    className={`step ${step === i + 1 ? "active" : ""} ${step > i + 1 ? "done" : ""}`}
                  >
                    {label}
                  </div>
                ),
              )}
            </div>

            {step === 1 && (
              <div className="panel">
                <h2>١) احكي المشكلة أو صوّرها</h2>
                <p className="muted">
                  اختياري: صورة أو وصف صوتي أو كتابة. احذف بيانات الموقع من
                  الصورة تلقائيًا.
                </p>

                <label className="field-label" htmlFor="desc">
                  وصف المشكلة (اكتب بكلامك)
                </label>
                <textarea
                  id="desc"
                  className="input"
                  rows={5}
                  value={draft.description}
                  onChange={(e) =>
                    setDraft((d) => ({ ...d, description: e.target.value }))
                  }
                  placeholder="مثال: كابل كهرباء مكشوف جنب مدرسة..."
                />

                <div className="row">
                  <button
                    type="button"
                    className="btn btn-secondary"
                    onClick={listening ? stopVoice : startVoice}
                    aria-pressed={listening}
                    aria-label="تسجيل وصف صوتي"
                  >
                    {listening ? "⏹️ إيقاف التسجيل" : "🎤 سجّل وصف صوتي"}
                  </button>
                  <button
                    type="button"
                    className="btn btn-secondary"
                    onClick={() =>
                      speak(draft.description || "لم يتم كتابة وصف بعد.")
                    }
                  >
                    🔊 اقرأ الوصف
                  </button>
                </div>

                <label className="field-label" htmlFor="photo">
                  صورة (اختياري) — سيتم إزالة EXIF
                </label>
                <input
                  id="photo"
                  className="input"
                  type="file"
                  accept="image/*"
                  capture="environment"
                  onChange={(e) => void onImage(e.target.files?.[0])}
                />
                {draft.imageDataUrl && (
                  <div className="preview">
                    <img
                      src={draft.imageDataUrl}
                      alt="معاينة الصورة بعد إزالة بيانات EXIF"
                    />
                    <button
                      type="button"
                      className="btn btn-ghost"
                      onClick={() =>
                        setDraft((d) => ({
                          ...d,
                          imageDataUrl: undefined,
                          imageName: undefined,
                        }))
                      }
                    >
                      إزالة الصورة
                    </button>
                  </div>
                )}

                <div className="row end">
                  <button
                    type="button"
                    className="btn btn-primary"
                    onClick={() => setStep(2)}
                  >
                    التالي: النوع والمكان
                  </button>
                </div>
              </div>
            )}

            {step === 2 && (
              <div className="panel">
                <h2>٢) نوع المشكلة والمكان</h2>
                <label className="field-label" htmlFor="category">
                  نوع المشكلة
                </label>
                <select
                  id="category"
                  className="input"
                  value={draft.category || ""}
                  onChange={(e) =>
                    setDraft((d) => ({
                      ...d,
                      category: (e.target.value ||
                        null) as ServiceCategory | null,
                    }))
                  }
                >
                  <option value="">اختر نوع المشكلة...</option>
                  {CATEGORIES.map((c) => (
                    <option key={c.id} value={c.id}>
                      {c.label} — {c.hint}
                    </option>
                  ))}
                </select>

                <label className="field-label" htmlFor="sector">
                  القطاع داخل دار السلام
                </label>
                <select
                  id="sector"
                  className="input"
                  value={draft.sectorId}
                  onChange={(e) =>
                    setDraft((d) => ({ ...d, sectorId: e.target.value }))
                  }
                >
                  <option value="">اختر القطاع...</option>
                  {SECTORS.map((s) => (
                    <option key={s.id} value={s.id}>
                      {s.name}
                    </option>
                  ))}
                </select>

                <label className="field-label">
                  حدّد الموقع على الخريطة (انقر أو اسحب الدبوس)
                </label>
                <MapErrorBoundary onRetry={handleMapRetry}>
                  <Suspense fallback={<MapLoadingFallback />}>
                    <MapComponent
                      picked={picked}
                      onPick={applyPickedLocation}
                      onGpsMessage={setNotice}
                      height={380}
                    />
                  </Suspense>
                </MapErrorBoundary>

                <div className="row">
                  <button
                    type="button"
                    className="btn btn-secondary"
                    onClick={useGps}
                  >
                    📍 استخدم موقعي (GPS)
                  </button>
                  <span className="muted">
                    {draft.lat
                      ? `الإحداثيات المختارة (${draft.lat}, ${draft.lng})`
                      : "أو اختر يدويًا بدون GPS"}
                  </span>
                </div>

                <label className="field-label" htmlFor="landmark">
                  علامة قريبة / اسم شارع (اختياري)
                </label>
                <input
                  id="landmark"
                  className="input"
                  value={draft.landmark}
                  onChange={(e) =>
                    setDraft((d) => ({ ...d, landmark: e.target.value }))
                  }
                  placeholder="مثال: قرب مدرسة... / شارع..."
                />

                <div className="boundary-note" role="note">
                  <strong>تنبيه النطاق:</strong> الخدمة للقطاعات الأربعة التابعة
                  لدار السلام فقط. حدائق المعادي الجنوبي (جنوب شارع 164/المترو)
                  تتبع المعادي، وشرق المترو يتبع البساتين، وأثر النبي يتبع مصر
                  القديمة.
                </div>

                <div className="row between">
                  <button
                    type="button"
                    className="btn btn-ghost"
                    onClick={() => setStep(1)}
                  >
                    السابق
                  </button>
                  <button
                    type="button"
                    className="btn btn-primary"
                    onClick={() => void submit()}
                    disabled={saving || !draft.category || !draft.sectorId}
                  >
                    {saving ? "جارٍ الحفظ..." : "حفظ وإرسال البلاغ"}
                  </button>
                </div>
              </div>
            )}

            {step === 3 && (
              <div className="panel success-panel" role="status">
                <div className="success-icon" aria-hidden="true">
                  ✅
                </div>
                <h2>تم الحفظ في طابور الإرسال</h2>
                <p>
                  البلاغ محفوظ محليًا على جهازك (IndexedDB Outbox). عندما يرجع
                  الإنترنت سيتم إرساله تلقائيًا عبر Supabase REST API.
                </p>
                <ul className="checklist">
                  <li>لا يوجد اسم أو رقم قومي مطلوب.</li>
                  <li>
                    {queue[0]?.exifStripped
                      ? "تم إزالة بيانات EXIF من الصورة."
                      : "لم يتم رفع صورة أو لا توجد بيانات موقع مدمجة."}
                  </li>
                  <li>
                    الرقم المرجعي المحلي:{" "}
                    <strong dir="ltr">
                      {queue[0]?.id?.slice(0, 8) || "—"}
                    </strong>
                  </li>
                </ul>
                <div className="row">
                  <button
                    type="button"
                    className="btn btn-primary"
                    onClick={() => go("home")}
                  >
                    العودة للرئيسية
                  </button>
                  <button
                    type="button"
                    className="btn btn-secondary"
                    onClick={() => go("status")}
                  >
                    عرض بلاغاتي
                  </button>
                </div>
              </div>
            )}
          </section>
        )}

        {view === "emergency" && (
          <section aria-label="الطوارئ">
            <div className="section-head">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => go("home")}
              >
                ← رجوع
              </button>
              <h1>وضع الطوارئ</h1>
            </div>
            <div className="danger-panel">
              <h2>لو في خطر دلوقتي: اتصل الأول</h2>
              <p>
                لو ريحة غاز أو سلك كهرباء مكشوف أو مياه على كهرباء:{" "}
                <strong>ابعد عن المكان واتصل فورًا.</strong> لا تستخدم
                الكبريت/الولاعة/مفتاح الكهرباء في حالة ريحة غاز.
              </p>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() =>
                  speak(
                    "لو في خطر دلوقتي: ابعد عن المكان واتصل فورا. غاز 129، كهرباء 121، مياه 125، صرف 175.",
                  )
                }
              >
                🔊 قراءة إرشادات السلامة
              </button>
            </div>
            <div className="contacts-list">
              {EMERGENCY.map((c) => (
                <a
                  key={c.id}
                  className="contact-card emergency"
                  href={`tel:${c.phone}`}
                  aria-label={`اتصال بـ ${c.name} رقم ${c.phone}`}
                >
                  <div>
                    <div className="contact-name">{c.name}</div>
                    <div className="contact-note">{c.note}</div>
                  </div>
                  <div className="contact-phone" dir="ltr">
                    {c.phone}
                  </div>
                </a>
              ))}
            </div>
            <div className="panel">
              <h2>إرشادات سريعة</h2>
              <ul className="checklist">
                <li>
                  <strong>غاز:</strong> اقفل المحبس، افتح الشباك، اخرج، اتصل
                  129.
                </li>
                <li>
                  <strong>كهرباء:</strong> لا تلمس سلك/مياه، افصل من القاطع لو
                  آمن، اتصل 121.
                </li>
                <li>
                  <strong>صرف/مياه:</strong> ابتعد عن غرف الكهرباء/البيارات،
                  اتصل 175 أو 125.
                </li>
              </ul>
            </div>
            <div className="panel">
              <h2>أرقام التصعيد والحي</h2>
              <div className="contacts-list">
                {ESCALATION.map((c) => (
                  <a
                    key={c.id}
                    className="contact-card"
                    href={`tel:${c.phone}`}
                    aria-label={`اتصال بـ ${c.name} رقم ${c.phone}`}
                  >
                    <div>
                      <div className="contact-name">{c.name}</div>
                      <div className="contact-note">{c.note}</div>
                    </div>
                    <div className="contact-phone" dir="ltr">
                      {c.phone}
                    </div>
                  </a>
                ))}
              </div>
            </div>
          </section>
        )}

        {view === "directory" && (
          <section aria-label="دليل الجهات">
            <div className="section-head">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => go("home")}
              >
                ← رجوع
              </button>
              <h1>دليل الجهات والخدمات</h1>
            </div>
            <p className="muted">
              الأرقام تعمل من الموبايل مباشرة. هذا الدليل محفوظ ويعمل أوفلاين.
            </p>
            <div className="contacts-list">
              {CONTACTS.map((c) => (
                <a
                  key={c.id}
                  className={`contact-card ${c.emergency ? "emergency-soft" : ""}`}
                  href={`tel:${c.phone}`}
                  aria-label={`${c.name} ${c.phone}`}
                >
                  <div>
                    <div className="contact-name">{c.name}</div>
                    <div className="contact-note">{c.note}</div>
                    {c.phones?.length ? (
                      <div className="contact-note">
                        بديل: <span dir="ltr">{c.phones.join(" / ")}</span>
                      </div>
                    ) : null}
                  </div>
                  <div className="contact-phone" dir="ltr">
                    {c.phone}
                  </div>
                </a>
              ))}
            </div>
            <div className="row" style={{ marginTop: 16 }}>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => go("local")}
              >
                🏪 فتح دليل الخدمات المحلي (حرفيون/صيدليات/مبادرات)
              </button>
            </div>
          </section>
        )}

        {view === "local" && (
          <section aria-label="الدليل المحلي">
            <div className="section-head">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => go("home")}
              >
                ← رجوع
              </button>
              <h1>خدمات دار السلام المحلية</h1>
            </div>
            <LocalDirectory onSpeak={speak} />
            <GreenCampaigns onSpeak={speak} />
            <NeighborhoodNotices onSpeak={speak} />
          </section>
        )}

        {view === "map" && (
          <section aria-label="خريطة دار السلام الفعلية">
            <div className="section-head">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => go("home")}
              >
                ← رجوع
              </button>
              <h1>خريطة دار السلام الفعلية</h1>
            </div>
            <div className="panel">
              <p className="muted">
                خريطة MapLibre GL ببلاطات OpenStreetMap الحية. المضلعات والمحاور
                تقريبية للاسترشاد، والنقاط المجمّعة تُقرأ يوميًا من Supabase
                Storage بخصوصية k-anonymity ≥ 3. انقر أو اسحب الدبوس لفحص
                التبعية الحدودية.
              </p>
              <MapErrorBoundary onRetry={handleMapRetry}>
                <Suspense fallback={<MapLoadingFallback />}>
                  <MapComponent
                    picked={picked}
                    onPick={applyPickedLocation}
                    onGpsMessage={setNotice}
                    height={500}
                  />
                </Suspense>
              </MapErrorBoundary>
              <div className="row">
                <button
                  type="button"
                  className="btn btn-primary"
                  onClick={() => go("report")}
                >
                  تسجيل بلاغ بهذا الموقع
                </button>
                <button
                  type="button"
                  className="btn btn-secondary"
                  onClick={() =>
                    speak(
                      boundary
                        ? boundary.warning || boundary.message
                        : "خريطة دار السلام. انقر على الخريطة لفحص الموقع الحدودي.",
                    )
                  }
                >
                  🔊 اقرأ تنبيه النطاق
                </button>
              </div>
            </div>
            <div className="panel">
              <h2>القطاعات الرسمية الأربعة</h2>
              <div className="sectors">
                {SECTORS.map((s) => (
                  <div key={s.id} className="sector-card">
                    <div className="sector-name">{s.name}</div>
                    <div className="sector-meta">
                      تابع لحي/قسم شرطة دار السلام
                    </div>
                  </div>
                ))}
              </div>
            </div>
            <div className="panel warn">
              <h2>تمييز حدودي مهم</h2>
              <ul className="checklist">
                {OUT_OF_SCOPE.map((o) => (
                  <li key={o.area}>
                    <strong>{o.area}:</strong> {o.goesTo}
                  </li>
                ))}
              </ul>
            </div>
            <div className="panel">
              <h2>المحاور المرجعية الخمسة</h2>
              <p>
                كورنيش النيل — الطريق البطيء — الطريق الدائري — شارع مصر حلوان
                الزراعي — طريق الفيوم.
              </p>
            </div>
          </section>
        )}

        {view === "status" && (
          <section aria-label="بلاغاتي">
            <div className="section-head">
              <button
                type="button"
                className="btn btn-ghost"
                onClick={() => go("home")}
              >
                ← رجوع
              </button>
              <h1>بلاغاتي (البلاغات المحفوظة على جهازك)</h1>
            </div>
            <p className="muted">
              هذه القائمة محلية (Outbox). لا تُعرض للعامة. عند توفر الاتصال تُرسل
              البلاغات تلقائيًا إلى Supabase عبر المفتاح العام مع RLS.
            </p>
            <div className="row">
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => void refreshQueue()}
              >
                تحديث
              </button>
              <button
                type="button"
                className="btn btn-primary"
                onClick={() => void syncNow()}
                disabled={syncing || !online}
              >
                {syncing ? "جارٍ المزامنة..." : "مزامنة الآن"}
              </button>
              <button
                type="button"
                className="btn btn-secondary"
                onClick={() => go("report")}
              >
                بلاغ جديد
              </button>
            </div>
            {queue.length === 0 ? (
              <div className="panel">لا يوجد بلاغات محفوظة بعد.</div>
            ) : (
              <div className="queue-list">
                {queue.map((r) => (
                  <article key={r.id} className="queue-item">
                    <div className="queue-top">
                      <strong>{categoryLabel(r.category)}</strong>
                      <span
                        className={`badge ${r.status === "synced" ? "synced" : r.status === "failed_retryable" ? "failed" : r.status === "syncing" ? "sending" : "pending"}`}
                      >
                        {statusLabel(r.status, r.failureKind)}
                      </span>
                    </div>
                    <div className="muted">
                      {SECTORS.find((s) => s.id === r.sectorId)?.name ||
                        "قطاع غير محدد"}
                      {r.lat ? ` · (${r.lat}, ${r.lng})` : ""}
                    </div>
                    <div>
                      {r.description || (
                        <span className="muted">(بدون وصف مكتوب)</span>
                      )}
                    </div>
                    {r.syncError && (
                      <div className="sync-error">
                        تفاصيل الخطأ: {r.syncError}
                      </div>
                    )}
                    <div className="queue-meta" dir="ltr">
                      {new Date(r.createdAt).toLocaleString("ar-EG")} ·{" "}
                      {r.id.slice(0, 8)}
                    </div>
                    {r.status !== "synced" && (
                      <div className="row">
                        <button
                          type="button"
                          className="btn btn-secondary"
                          onClick={() => void retryOne(r.id)}
                          disabled={syncing || !online}
                        >
                          إعادة المحاولة
                        </button>
                      </div>
                    )}
                  </article>
                ))}
              </div>
            )}
          </section>
        )}
        <CommunityHub />
      </main>

      <footer className="footer">
        <p>
          عين الشارع — حي دار السلام. يعمل أوفلاين. لا يطلب بيانات شخصية.
          للأرقام الرسمية: 121 / 125 / 175 / 129 / 16528 / 0225272350.
        </p>
        <p className="muted small">
          الخرائط: © OpenStreetMap contributors (MapLibre GL, BSD-3-Clause)
        </p>
      </footer>
    </div>
  );
}
