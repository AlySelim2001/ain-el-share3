import { useEffect, useMemo, useState } from "react";
import { SECTORS } from "./data";
import {
  CAMPAIGN_TYPES,
  GROW_DIY_TIPS,
  SPACE_TYPES,
  listCampaigns,
  submitCampaign,
  submitCampaignPledge,
  type CampaignType,
  type PublicCampaign,
  type SectorCode,
  type SpaceType,
} from "./social";

type Props = {
  onSpeak?: (text: string) => void;
};

export function GreenCampaigns({ onSpeak }: Props) {
  const [items, setItems] = useState<PublicCampaign[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [fromCache, setFromCache] = useState(false);
  const [notice, setNotice] = useState("");

  const [tab, setTab] = useState<CampaignType>("trees");
  const [sector, setSector] = useState<SectorCode | "">("");
  const [space, setSpace] = useState<SpaceType | "">("");

  const [showForm, setShowForm] = useState(false);
  const [saving, setSaving] = useState(false);
  const [formSector, setFormSector] = useState<SectorCode | "">("");
  const [formSpace, setFormSpace] = useState<SpaceType>("balcony");
  const [formTitle, setFormTitle] = useState("");
  const [formDesc, setFormDesc] = useState("");

  async function load() {
    setLoading(true);
    setError("");
    const res = await listCampaigns();
    setItems(res.items);
    setFromCache(res.fromCache);
    setError(res.error || "");
    setLoading(false);
  }

  useEffect(() => {
    void load();
  }, []);

  const filtered = useMemo(() => {
    return items.filter((c) => {
      if (c.campaign_type !== tab) return false;
      if (sector && c.sector_code !== sector) return false;
      if (tab === "grow_diy" && space && c.space_type !== space) return false;
      return true;
    });
  }, [items, tab, sector, space]);

  const activeLabel =
    CAMPAIGN_TYPES.find((t) => t.id === tab)?.label || "حملات";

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

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setNotice("");
    setSaving(true);
    try {
      await submitCampaign({
        sector_code: formSector as SectorCode,
        campaign_type: tab,
        space_type: tab === "grow_diy" ? formSpace : null,
        title_ar: formTitle,
        description_ar: formDesc,
      });
      setNotice(
        "تم استلام اقتراح الحملة للمراجعة. لن يظهر للعامة إلا بعد الاعتماد (pending_review).",
      );
      setShowForm(false);
      setFormTitle("");
      setFormDesc("");
    } catch (err) {
      setNotice(err instanceof Error ? err.message : "تعذر الإرسال الآن.");
    } finally {
      setSaving(false);
    }
  }

  return (
    <section
      aria-label="حملات التشجير والتجميل"
      className="panel"
      style={{ marginTop: 16 }}
    >
      <div className="section-head" style={{ marginBottom: 8 }}>
        <h2 style={{ margin: 0 }}>حملات دار السلام الخضراء</h2>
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
        مبادرات تشجير وتجميل وزراعة منزلية داخل القطاعات الأربعة لدار السلام
        فقط. اقتراحات الأهالي تُراجع قبل النشر.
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

      <div
        className="row"
        role="tablist"
        aria-label="أنواع الحملات"
        style={{ flexWrap: "wrap" }}
      >
        {CAMPAIGN_TYPES.map((t) => (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={tab === t.id}
            className={`chip ${tab === t.id ? "active" : ""}`}
            style={{ minHeight: 48 }}
            onClick={() => {
              setTab(t.id);
              setShowForm(false);
            }}
          >
            {t.label}
          </button>
        ))}
      </div>

      <div
        className="panel"
        style={{ background: "#f0fdf4", borderColor: "#86efac", marginTop: 12 }}
      >
        <strong>{activeLabel}</strong>
        <div className="muted" style={{ marginTop: 4 }}>
          {CAMPAIGN_TYPES.find((t) => t.id === tab)?.hint}
        </div>
      </div>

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
        {tab === "grow_diy" && (
          <label style={{ flex: 1, minWidth: 180 }}>
            <div className="field-label">المكان</div>
            <select
              className="input"
              value={space}
              onChange={(e) =>
                setSpace((e.target.value || "") as SpaceType | "")
              }
              aria-label="تصفية حسب مكان الزراعة"
            >
              <option value="">كل الأماكن</option>
              {SPACE_TYPES.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.label}
                </option>
              ))}
            </select>
          </label>
        )}
      </div>

      {tab === "grow_diy" && (
        <div
          className="panel"
          style={{
            marginTop: 12,
            background: "#fffbeb",
            borderColor: "#fcd34d",
          }}
        >
          <h3 style={{ marginTop: 0 }}>أفكار جاهزة (تشتغل أوفلاين)</h3>
          {(Object.keys(GROW_DIY_TIPS) as Array<Exclude<SpaceType, "street">>)
            .filter((k) => !space || space === k)
            .map((k) => (
              <div key={k} style={{ marginBottom: 10 }}>
                <strong>{SPACE_TYPES.find((s) => s.id === k)?.label}</strong>
                <ul className="checklist" style={{ marginTop: 6 }}>
                  {GROW_DIY_TIPS[k].map((tip) => (
                    <li key={tip}>{tip}</li>
                  ))}
                </ul>
              </div>
            ))}
          <p className="muted small" style={{ marginBottom: 0 }}>
            نصائح عامة للسلامة: ثبتّ الأحواض بعيدًا عن الحافة، ولا تسِد الممرات،
            وتجنب سقي المارة.
          </p>
        </div>
      )}

      <div className="row" style={{ marginTop: 14 }}>
        <button
          type="button"
          className="btn btn-primary"
          onClick={() => {
            setShowForm((v) => !v);
            setNotice("");
          }}
          style={{ minHeight: 48 }}
          aria-expanded={showForm}
        >
          {showForm ? "إغلاق نموذج الاقتراح" : "＋ اقترح حملة للمراجعة"}
        </button>
        <button
          type="button"
          className="btn btn-secondary"
          onClick={() =>
            speak(
              `حملات دار السلام الخضراء. قسم ${activeLabel}. يمكنك تصفّح المبادرات أو اقتراح حملة للمراجعة.`,
            )
          }
          style={{ minHeight: 48 }}
        >
          🔊 قراءة مساعدة
        </button>
      </div>

      {showForm && (
        <form
          className="panel"
          onSubmit={onSubmit}
          style={{ marginTop: 14, background: "#f8fafc" }}
          aria-label="اقتراح حملة"
        >
          <h3 style={{ marginTop: 0 }}>
            اقتراح حملة ({activeLabel}) — مراجعة قبل النشر
          </h3>
          <div className="grid-2">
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
            {tab === "grow_diy" && (
              <label>
                <div className="field-label">المكان</div>
                <select
                  className="input"
                  value={formSpace}
                  onChange={(e) => setFormSpace(e.target.value as SpaceType)}
                >
                  {SPACE_TYPES.map((s) => (
                    <option key={s.id} value={s.id}>
                      {s.label}
                    </option>
                  ))}
                </select>
              </label>
            )}
          </div>
          <label>
            <div className="field-label">عنوان الحملة</div>
            <input
              className="input"
              value={formTitle}
              onChange={(e) => setFormTitle(e.target.value)}
              maxLength={120}
              required
              placeholder="مثال: زراعة شجر ظل في شارع..."
            />
          </label>
          <label>
            <div className="field-label">
              تفاصيل مختصرة (اختياري، بدون بيانات شخصية)
            </div>
            <textarea
              className="input"
              rows={3}
              value={formDesc}
              onChange={(e) => setFormDesc(e.target.value)}
              maxLength={700}
              placeholder="وصف عام يساعد الجيران يشاركوا"
            />
          </label>
          <p className="muted small">
            لن نطلب رقم قومي أو عنوان منزل. الحملة تُراجع قبل ظهورها.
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
        <h3>مبادرات معتمدة ({filtered.length})</h3>
        {!loading && filtered.length === 0 && (
          <div className="panel" role="status">
            لا توجد حملات معتمدة مطابقة الآن. يمكنك تغيير التصفية أو اقتراح حملة
            للمراجعة.
          </div>
        )}
        <div className="queue-list" aria-live="polite">
          {filtered.map((c) => (
            <article key={c.campaign_id} className="queue-item">
              <div className="queue-top">
                <strong>{c.title_ar}</strong>
                <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                  <span className="badge synced">
                    {CAMPAIGN_TYPES.find((t) => t.id === c.campaign_type)
                      ?.label || c.campaign_type}
                  </span>
                  {c.space_type && (
                    <span
                      className="badge"
                      style={{ background: "#fef3c7", color: "#92400e" }}
                    >
                      {SPACE_TYPES.find((s) => s.id === c.space_type)?.label ||
                        c.space_type}
                    </span>
                  )}
                </div>
              </div>
              <div className="muted">
                {SECTORS.find((s) => s.id === c.sector_code)?.name ||
                  c.sector_code}
              </div>
              {c.description_ar && <div>{c.description_ar}</div>}
              <div className="row" style={{ marginTop: 10 }}>
                <span className="muted small">
                  تعهدات مشاركة: {c.pledge_count}
                </span>
                {c.public_contact_hint && (
                  <span className="muted small">
                    تنسيق: {c.public_contact_hint}
                  </span>
                )}
                <button
                  type="button"
                  className="btn btn-primary"
                  style={{ minHeight: "48px", minWidth: "48px" }}
                  aria-label={"اقتراح تعهد: " + c.title_ar}
                  onClick={async () => {
                    try {
                      const result = await submitCampaignPledge(c.campaign_id);
                      if (result.duplicate) {
                        alert(
                          "\u0627\u0644\u062c\u0645\u0648\u0644 \u064a\u062d\u062a\u0627\u062c \u0627\u0644\u064a\u062c\u0627\u0644 \u062d\u0627\u0636\u062f \u062d\u062f\u0648\u064a \u062d\u062f\u0648\u064a \u0648\u0644\u0649.",
                        );
                      } else {
                        // Refresh campaigns to show updated state
                        void load();
                      }
                    } catch (err: any) {
                      if (err.name === "CampaignPledgeOfflineError") {
                        alert(
                          "لا يوجد اتصال إنترنت. سيتم إرسال التعهد عند عودة الاتصال.",
                        );
                      } else {
                        alert(
                          "فشل تسجيل التعهد: " +
                            (err.message || "تعذر الإرسال."),
                        );
                      }
                    }
                  }}
                >
                  \u0648\u062d\u0644\u0647
                </button>
              </div>
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}
