import { useEffect, useMemo, useState } from "react";
import { TurnstileWidget } from "./TurnstileWidget";
import { SECTORS } from "./data";
import {
  DIRECTORY_CATEGORIES,
  hasLocalVouch,
  listDirectoryEntries,
  listNeighborhoodListings,
  markLocalVouch,
  submitDirectoryEntry,
  submitVouch,
  type DirectoryEntryType,
  type PublicDirectoryEntry,
  type PublicNeighborhoodListing,
  type SectorCode,
} from "./directory";

type Props = {
  onSpeak?: (text: string) => void;
  initialSector?: SectorCode | "";
  initialType?: DirectoryEntryType | "all";
};

const ENTRY_TYPES: { id: DirectoryEntryType | "all"; label: string }[] = [
  { id: "all", label: "الكل" },
  { id: "service", label: "خدمات/حرفيين" },
  { id: "food", label: "طعام" },
  { id: "circle", label: "حلقات/دعم" },
];

export function LocalDirectory({
  onSpeak,
  initialSector = "",
  initialType = "all",
}: Props) {
  const [entries, setEntries] = useState<PublicDirectoryEntry[]>([]);
  const [listings, setListings] = useState<PublicNeighborhoodListing[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [fromCache, setFromCache] = useState(false);
  const [sector, setSector] = useState<SectorCode | "">(initialSector);
  const [entryType, setEntryType] = useState<DirectoryEntryType | "all">(
    initialType,
  );
  const [availableOnly, setAvailableOnly] = useState(false);
  const [showAdd, setShowAdd] = useState(false);
  const [saving, setSaving] = useState(false);
  const [notice, setNotice] = useState("");

  // Minimal add form (pending review). No PII.
  const [formType, setFormType] = useState<DirectoryEntryType>("service");
  const [formSector, setFormSector] = useState<SectorCode | "">("");
  const [formCategory, setFormCategory] = useState("pharmacy");
  const [formName, setFormName] = useState("");
  const [formDesc, setFormDesc] = useState("");
  const [formPhone, setFormPhone] = useState("");
  const [formAvailable, setFormAvailable] = useState(true);
  const [formSafety, setFormSafety] = useState(false);

  async function load() {
    setLoading(true);
    setError("");
    const [dirRes, listRes] = await Promise.all([
      listDirectoryEntries(),
      listNeighborhoodListings(),
    ]);
    setEntries(dirRes.items);
    setListings(listRes.items);
    setFromCache(dirRes.fromCache || listRes.fromCache);
    const err = dirRes.error || listRes.error || "";
    setError(err);
    setLoading(false);
  }

  useEffect(() => {
    void load();
  }, []);

  const filteredEntries = useMemo(() => {
    return entries.filter((e) => {
      if (sector && e.sector_code !== sector) return false;
      if (entryType !== "all" && e.entry_type !== entryType) return false;
      if (availableOnly && !e.available_now) return false;
      return true;
    });
  }, [entries, sector, entryType, availableOnly]);

  const filteredListings = useMemo(() => {
    return listings.filter((l) => {
      if (sector && l.sector_code !== sector) return false;
      if (availableOnly && !l.available_now) return false;
      return true;
    });
  }, [listings, sector, availableOnly]);

  const categoriesForType = DIRECTORY_CATEGORIES.filter(
    (c) => c.entryType === formType,
  );

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setNotice("");
    setSaving(true);
    try {
      await submitDirectoryEntry({
        sector_code: formSector as SectorCode,
        entry_type: formType,
        category: formCategory,
        display_name_ar: formName,
        description_ar: formDesc,
        public_phone: formPhone,
        contact_channel: formPhone.trim() ? "phone" : "none",
        available_now: formAvailable,
        safety_confirmed: formType === "food" ? formSafety : false,
      });
      setNotice("تم استلام الإدخال للمراجعة. لن يظهر للعامة إلا بعد الاعتماد.");
      setShowAdd(false);
      setFormName("");
      setFormDesc("");
      setFormPhone("");
      setFormSafety(false);
    } catch (err) {
      setNotice(err instanceof Error ? err.message : "تعذر الإرسال.");
    } finally {
      setSaving(false);
    }
  }

  function speak(text: string) {
    if (onSpeak) {
      onSpeak(text);
      return;
    }
    if (!("speechSynthesis" in window)) return;
    window.speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = "ar-EG";
    u.rate = 0.95;
    window.speechSynthesis.speak(u);
  }

  return (
    <section
      aria-label="دليل دار السلام المحلي"
      className="panel"
      style={{ marginTop: 16 }}
    >
      <div className="section-head" style={{ marginBottom: 8 }}>
        <h2 style={{ margin: 0 }}>دليل دار السلام المحلي</h2>
        <button
          type="button"
          className="btn btn-secondary"
          onClick={() => void load()}
          disabled={loading}
          style={{ minHeight: 48 }}
        >
          {loading ? "جارٍ التحميل..." : "تحديث"}
        </button>
      </div>
      <p className="muted" style={{ marginTop: 0 }}>
        خدمات وحرفيون وطعام ومبادرات مجتمعية داخل القطاعات الأربعة لدار السلام
        فقط. بدون بيانات شخصية أو رقم قومي.
      </p>

      {fromCache && (
        <div className="notice" role="status">
          أوفلاين/اتصال ضعيف: يتم عرض آخر نسخة محفوظة على الجهاز.
        </div>
      )}
      {error && (
        <div className="notice" role="status">
          {error}
        </div>
      )}
      {notice && (
        <div className="notice" role="status" aria-live="polite">
          {notice}
        </div>
      )}

      <div className="row" style={{ alignItems: "flex-end" }}>
        <label style={{ flex: 1, minWidth: 180 }}>
          <div className="field-label">القطاع</div>
          <select
            className="input"
            value={sector}
            onChange={(e) =>
              setSector((e.target.value || "") as SectorCode | "")
            }
            aria-label="تصفية حسب القطاع"
          >
            <option value="">كل القطاعات</option>
            {SECTORS.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </select>
        </label>
        <label style={{ flex: 1, minWidth: 180 }}>
          <div className="field-label">النوع</div>
          <select
            className="input"
            value={entryType}
            onChange={(e) =>
              setEntryType(e.target.value as DirectoryEntryType | "all")
            }
            aria-label="تصفية حسب النوع"
          >
            {ENTRY_TYPES.map((t) => (
              <option key={t.id} value={t.id}>
                {t.label}
              </option>
            ))}
          </select>
        </label>
        <label
          className="chip"
          style={{
            minHeight: 56,
            display: "inline-flex",
            alignItems: "center",
            gap: 8,
            cursor: "pointer",
          }}
        >
          <input
            type="checkbox"
            checked={availableOnly}
            onChange={(e) => setAvailableOnly(e.target.checked)}
          />
          المتاح الآن فقط
        </label>
      </div>

      <div className="row" style={{ marginTop: 14 }}>
        <button
          type="button"
          className="btn btn-primary"
          onClick={() => setShowAdd((v) => !v)}
          style={{ minHeight: 48 }}
          aria-expanded={showAdd}
        >
          {showAdd ? "إغلاق نموذج الإضافة" : "＋ أضف خدمة/مبادرة للمراجعة"}
        </button>
        <button
          type="button"
          className="btn btn-secondary"
          onClick={() =>
            speak(
              "دليل دار السلام المحلي. يمكنك تصفية الخدمات حسب القطاع والنوع، والاتصال مباشرة بالأرقام المتاحة.",
            )
          }
          style={{ minHeight: 48 }}
        >
          🔊 قراءة مساعدة
        </button>
      </div>

      {showAdd && (
        <form
          className="panel"
          onSubmit={onSubmit}
          style={{ marginTop: 14, background: "#f8fafc" }}
          aria-label="إضافة إدخال للدليل"
        >
          <h3 style={{ marginTop: 0 }}>إضافة إدخال (يُنشر بعد المراجعة)</h3>
          <div className="grid-2">
            <label>
              <div className="field-label">النوع</div>
              <select
                className="input"
                value={formType}
                onChange={(e) => {
                  const v = e.target.value as DirectoryEntryType;
                  setFormType(v);
                  const first = DIRECTORY_CATEGORIES.find(
                    (c) => c.entryType === v,
                  );
                  if (first) setFormCategory(first.id);
                }}
              >
                <option value="service">خدمة/حرفي</option>
                <option value="food">طعام</option>
                <option value="circle">حلقة/دعم مجتمعي</option>
              </select>
            </label>
            <label>
              <div className="field-label">القطاع</div>
              <select
                className="input"
                value={formSector}
                onChange={(e) =>
                  setFormSector(e.target.value as SectorCode | "")
                }
                required
              >
                <option value="">اختر القطاع...</option>
                {SECTORS.map((s) => (
                  <option key={s.id} value={s.id}>
                    {s.name}
                  </option>
                ))}
              </select>
            </label>
          </div>
          <label>
            <div className="field-label">التصنيف</div>
            <select
              className="input"
              value={formCategory}
              onChange={(e) => setFormCategory(e.target.value)}
            >
              {categoriesForType.map((c) => (
                <option key={c.id} value={c.id}>
                  {c.label}
                </option>
              ))}
            </select>
          </label>
          <label>
            <div className="field-label">الاسم الظاهر</div>
            <input
              className="input"
              value={formName}
              onChange={(e) => setFormName(e.target.value)}
              maxLength={120}
              required
              placeholder="مثال: صيدلية / سباك / مبادرة..."
            />
          </label>
          <label>
            <div className="field-label">
              وصف مختصر (اختياري، بدون عنوان منزل)
            </div>
            <textarea
              className="input"
              rows={3}
              value={formDesc}
              onChange={(e) => setFormDesc(e.target.value)}
              maxLength={500}
              placeholder="معلومة عامة مفيدة فقط"
            />
          </label>
          <label>
            <div className="field-label">رقم تواصل عام (اختياري)</div>
            <input
              className="input"
              value={formPhone}
              onChange={(e) => setFormPhone(e.target.value)}
              inputMode="tel"
              dir="ltr"
              placeholder="01xxxxxxxxx"
            />
          </label>
          <label
            style={{
              display: "flex",
              gap: 10,
              alignItems: "center",
              minHeight: 48,
              marginTop: 10,
            }}
          >
            <input
              type="checkbox"
              checked={formAvailable}
              onChange={(e) => setFormAvailable(e.target.checked)}
            />
            متاح الآن
          </label>
          {formType === "food" && (
            <label
              style={{
                display: "flex",
                gap: 10,
                alignItems: "flex-start",
                minHeight: 48,
                marginTop: 10,
              }}
            >
              <input
                type="checkbox"
                checked={formSafety}
                onChange={(e) => setFormSafety(e.target.checked)}
                required
              />
              <span>
                أؤكد أن عرض الطعام آمن ونظيف ومناسب للمشاركة المجتمعية (مطلوب).
              </span>
            </label>
          )}
          <p className="muted small">
            لن نطلب رقم قومي أو عنوان منزل. الإدخالات تخضع للمراجعة قبل الظهور.
          </p>
          <div className="row">
            <button
              type="submit"
              className="btn btn-primary"
              disabled={saving}
              style={{ minHeight: 48 }}
            >
              {saving ? "جارٍ الإرسال..." : "إرسال للمراجعة"}
            </button>
          </div>
        </form>
      )}

      <div style={{ marginTop: 16 }}>
        <h3>الخدمات والمبادرات المعتمدة ({filteredEntries.length})</h3>
        {!loading && filteredEntries.length === 0 && (
          <div className="panel" role="status">
            لا توجد إدخالات معتمدة مطابقة الآن. يمكنك إضافة إدخال للمراجعة أو
            تغيير التصفية.
          </div>
        )}
        <TurnstileWidget />
        <div className="queue-list" aria-live="polite">
          {filteredEntries.map((e) => (
            <article key={e.entry_id} className="queue-item">
              <div className="queue-top">
                <strong>{e.display_name_ar}</strong>
                <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                  {e.available_now && (
                    <span className="badge synced">متاح الآن</span>
                  )}
                  {e.community_verified && (
                    <span
                      className="badge"
                      style={{ background: "#dbeafe", color: "#1e40af" }}
                    >
                      موثّق من الجيران
                    </span>
                  )}
                  {e.entry_type === "food" && e.safety_confirmed && (
                    <span
                      className="badge"
                      style={{ background: "#fef3c7", color: "#92400e" }}
                    >
                      تم تأكيد السلامة
                    </span>
                  )}
                </div>
              </div>
              <div className="muted">
                {ENTRY_TYPES.find((t) => t.id === e.entry_type)?.label ||
                  e.entry_type}{" "}
                ·{" "}
                {DIRECTORY_CATEGORIES.find((c) => c.id === e.category)?.label ||
                  e.category}{" "}
                ·{" "}
                {SECTORS.find((s) => s.id === e.sector_code)?.name ||
                  e.sector_code}
              </div>
              {e.description_ar && <div>{e.description_ar}</div>}
              <div className="row" style={{ marginTop: 10 }}>
                {e.public_phone ? (
                  <a
                    className="btn btn-primary"
                    href={`tel:${e.public_phone}`}
                    style={{ minHeight: 48 }}
                    aria-label={`اتصال بـ ${e.display_name_ar}`}
                  >
                    📞 اتصال <span dir="ltr">{e.public_phone}</span>
                  </a>
                ) : (
                  <span className="muted">لا يوجد رقم عام.</span>
                )}
                <span className="muted small">
                  توثيقات الجيران: {e.vouch_count}
                </span>
                <button
                  type="button"
                  className="btn-secondary"
                  style={{ minHeight: "48px", minWidth: "48px" }}
                  aria-label="\u0648\u062b\u0651\u0642"
                  onClick={async () => {
                    try {
                      const result = await submitVouch(e.entry_id);
                      if (result.duplicate) {
                        alert(
                          "\u0627\u0644\u062a\u0648\u062b\u064a\u0642 \u064a\u062d\u062a\u0627\u062c \u0627\u0644\u062a\u0648\u062b\u064a\u0642 \u062d\u0627\u0646\u064a \u0648\u062a\u0642\u064a\u0648\u0629.",
                        );
                      } else {
                        markLocalVouch(e.entry_id);
                        // Refresh entries to show updated state
                        void load();
                      }
                    } catch (err: any) {
                      if (err.name === "SyncVouchOfflineError") {
                        alert(
                          "لا توجد اتصال إنترنت. سيتم إرسال التوثيق عند عودة الاتصال.",
                        );
                      } else {
                        alert(
                          "فشل التوثيق: " + (err.message || "تعذر الإرسال."),
                        );
                      }
                    }
                  }}
                >
                  \u0648\u062b\u0651\u0642
                </button>
              </div>
            </article>
          ))}
        </div>
      </div>

      <div style={{ marginTop: 18 }}>
        <h3>مشاركات الجيران ({filteredListings.length})</h3>
        {!loading && filteredListings.length === 0 && (
          <div className="muted">لا توجد مشاركات معتمدة مطابقة الآن.</div>
        )}
        <div className="queue-list">
          {filteredListings.map((l) => (
            <article key={l.listing_id} className="queue-item">
              <div className="queue-top">
                <strong>{l.title_ar}</strong>
                <span className="badge pending">
                  {l.listing_type === "offer"
                    ? "عرض"
                    : l.listing_type === "request"
                      ? "طلب"
                      : "تبادل"}
                </span>
              </div>
              <div className="muted">
                {SECTORS.find((s) => s.id === l.sector_code)?.name ||
                  l.sector_code}
              </div>
              {l.description_ar && <div>{l.description_ar}</div>}
              {l.public_phone && (
                <div className="row" style={{ marginTop: 10 }}>
                  <a
                    className="btn btn-secondary"
                    href={`tel:${l.public_phone}`}
                    style={{ minHeight: 48 }}
                  >
                    📞 اتصال <span dir="ltr">{l.public_phone}</span>
                  </a>
                </div>
              )}
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}
