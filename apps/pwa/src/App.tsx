import { useEffect, useMemo, useRef, useState } from 'react';
import { CATEGORIES, CONTACTS, OUT_OF_SCOPE, SECTORS } from './data';
import { config } from './config';
import { fetchMapsManifest } from './maps';
import { listReports, saveReport } from './outbox';
import { stripExifToDataUrl } from './exif';
import type { AppView, OutboxReport, ReportDraft, ServiceCategory, ViewMode } from './types';

const EMERGENCY = CONTACTS.filter((c) => c.emergency && ['129', '121', '125', '175'].includes(c.phone));

const emptyDraft: ReportDraft = {
  category: null,
  description: '',
  sectorId: '',
  locationMode: 'manual',
  landmark: ''
};

function speak(text: string) {
  if (!('speechSynthesis' in window)) return false;
  window.speechSynthesis.cancel();
  const u = new SpeechSynthesisUtterance(text);
  u.lang = 'ar-EG';
  u.rate = 0.95;
  window.speechSynthesis.speak(u);
  return true;
}

function categoryLabel(id: ServiceCategory | null) {
  return CATEGORIES.find((c) => c.id === id)?.label || 'لم يتم الاختيار';
}

export default function App() {
  const [view, setView] = useState<AppView>('home');
  const [online, setOnline] = useState<boolean>(navigator.onLine);
  const [mode, setMode] = useState<ViewMode>('standard');
  const [draft, setDraft] = useState<ReportDraft>(emptyDraft);
  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [queue, setQueue] = useState<OutboxReport[]>([]);
  const [notice, setNotice] = useState<string>('');
  const [mapsKMin, setMapsKMin] = useState<number | null>(null);
  const [saving, setSaving] = useState(false);
  const [listening, setListening] = useState(false);
  const recognitionRef = useRef<any>(null);

  useEffect(() => {
    const on = () => setOnline(true);
    const off = () => setOnline(false);
    window.addEventListener('online', on);
    window.addEventListener('offline', off);
    void refreshQueue();
    void fetchMapsManifest().then((m) => { if (m) setMapsKMin(m.k_anonymity ?? 3); });
    return () => { window.removeEventListener('online', on); window.removeEventListener('offline', off); };
  }, []);

  async function refreshQueue() {
    try { setQueue(await listReports()); } catch { /* ignore */ }
  }

  const modeClass = useMemo(() => {
    return ['app', mode === 'simple' ? 'mode-simple' : '', mode === 'high-contrast' ? 'mode-high-contrast' : '', mode === 'large-text' ? 'mode-large-text' : ''].filter(Boolean).join(' ');
  }, [mode]);

  function go(v: AppView) {
    setView(v);
    setNotice('');
    if (v === 'report') { setStep(1); }
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  function startVoice() {
    const SR = (window as any).SpeechRecognition || (window as any).webkitSpeechRecognition;
    if (!SR) {
      setNotice('المتصفح لا يدعم الإملاء الصوتي. يمكنك كتابة الوصف.');
      return;
    }
    const rec = new SR();
    recognitionRef.current = rec;
    rec.lang = 'ar-EG';
    rec.interimResults = false;
    rec.maxAlternatives = 1;
    rec.onresult = (e: any) => {
      const text = e.results?.[0]?.[0]?.transcript || '';
      setDraft((d) => ({ ...d, description: (d.description ? d.description + ' ' : '') + text }));
      setListening(false);
    };
    rec.onerror = () => { setListening(false); setNotice('تعذر تشغيل الصوت. جرّب الكتابة.'); };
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
      setDraft((d) => ({ ...d, imageDataUrl: dataUrl, imageName: file.name }));
      setNotice(stripped ? 'تم تجهيز الصورة وحذف بيانات الموقع/EXIF من النسخة المحفوظة.' : 'تم حفظ الصورة.');
    } catch {
      setNotice('تعذر تجهيز الصورة. يمكنك الإرسال بدون صورة.');
    }
  }

  async function useGps() {
    if (!navigator.geolocation) { setNotice('تحديد الموقع غير متاح على هذا الجهاز. اختر القطاع يدويًا.'); return; }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setDraft((d) => ({ ...d, locationMode: 'gps', lat: Number(pos.coords.latitude.toFixed(5)), lng: Number(pos.coords.longitude.toFixed(5)) }));
        setNotice('تم تحديد الموقع تقريبًا. تأكد من اختيار القطاع الصحيح.');
      },
      () => setNotice('لم نقدر نحدد الموقع. لا مشكلة: اختر القطاع والشارع/العلامة يدويًا.'),
      { enableHighAccuracy: false, timeout: 8000, maximumAge: 300000 }
    );
  }

  async function submit() {
    if (!draft.category || !draft.sectorId) {
      setNotice('من فضلك اختر نوع المشكلة والقطاع.');
      return;
    }
    setSaving(true);
    try {
      const saved = await saveReport(draft, !!draft.imageDataUrl);
      setQueue((q) => [saved, ...q]);
      setDraft(emptyDraft);
      setStep(3);
      setNotice('تم حفظ البلاغ على جهازك. سيُرسل تلقائيًا عند توفر اتصال (أو راجع الأرقام للاتصال المباشر).');
      speak('تم حفظ البلاغ على جهازك.');
    } catch {
      setNotice('حدث خطأ أثناء الحفظ المحلي. جرّب مرة أخرى.');
    } finally {
      setSaving(false);
    }
  }

  return (
    <div className={modeClass}>
      <a className="skip-link" href="#main">تخطّي إلى المحتوى</a>
      <header className="topbar">
        <div className="brand" role="banner">
          <div className="brand-mark" aria-hidden="true">👁️</div>
          <div>
            <div className="brand-title">عين الشارع</div>
            <div className="brand-sub">دار السلام — القاهرة</div>
          </div>
        </div>
        <div className="status-wrap">
          <span className={`status-pill ${online ? 'online' : 'offline'}`} aria-live="polite">
            <span className="dot" aria-hidden="true" />
            {online ? 'متصل بالإنترنت' : 'أوفلاين — الحفظ شغال'}
          </span>
          <button className="btn btn-ghost" onClick={() => go('status')} aria-label="عرض البلاغات المحفوظة على الجهاز">
            المحفوظ ({queue.length})
          </button>
        </div>
      </header>

      <div className="access-bar" aria-label="إعدادات الوصول">
        <span className="access-label">وضع الوصول:</span>
        <button className={`chip ${mode === 'standard' ? 'active' : ''}`} onClick={() => setMode('standard')} aria-pressed={mode === 'standard'}>قياسي</button>
        <button className={`chip ${mode === 'simple' ? 'active' : ''}`} onClick={() => setMode('simple')} aria-pressed={mode === 'simple'}>مبسط</button>
        <button className={`chip ${mode === 'high-contrast' ? 'active' : ''}`} onClick={() => setMode('high-contrast')} aria-pressed={mode === 'high-contrast'}>تباين عالي</button>
        <button className={`chip ${mode === 'large-text' ? 'active' : ''}`} onClick={() => setMode('large-text')} aria-pressed={mode === 'large-text'}>خط كبير 200%</button>
        <button className="chip" onClick={() => speak('عين الشارع. يمكنك الإبلاغ عن مشكلة كهرباء أو مياه أو صرف أو غاز أو شارع. يمكنك الحفظ بدون إنترنت.')} aria-label="قراءة مساعدة صوتية">🔊 قراءة</button>
      </div>

      <main id="main" className="container" tabIndex={-1}>
        {config.demoMode && (
          <div className="notice" role="status">
            وضع تجريبي (Demo): لم يتم ضبط إعدادات Supabase بعد. يعمل الحفظ المحلي والأدلة بدون اتصال، ولن يتم إرسال البلاغات للسحابة حتى إعداد المتغيرات.
          </div>
        )}
        {notice && <div className="notice" role="status" aria-live="polite">{notice}</div>}
        {mapsKMin !== null && (
          <div className="notice" role="status">
            خريطة دار السلام المجمّعة متاحة (k-anonymity ≥ {mapsKMin}) — بدون بيانات شخصية أو نقاط فردية.
          </div>
        )}

        {view === 'home' && (
          <section aria-label="الرئيسية">
            <div className="hero">
              <h1>بلّغ عن مشكلة في دار السلام</h1>
              <p className="lead">3 خطوات بسيطة. يعمل بدون إنترنت. بياناتك محفوظة والخصوصية أولًا.</p>
            </div>

            <div className="grid-2" aria-label="اختيار نوع المشكلة">
              {CATEGORIES.map((c) => (
                <button key={c.id} className="big-card" style={{ borderColor: c.color }}
                  onClick={() => { setDraft((d) => ({ ...d, category: c.id })); go('report'); }}
                  aria-label={`الإبلاغ عن مشكلة ${c.label}. ${c.hint}`}>
                  <span className="big-icon" aria-hidden="true">{c.icon}</span>
                  <span className="big-title">{c.label}</span>
                  <span className="big-hint">{c.hint}</span>
                </button>
              ))}
            </div>

            <button className="danger-cta" onClick={() => go('emergency')} aria-label="خطر طارئ: افتح أرقام الطوارئ وإرشادات السلامة">
              <span aria-hidden="true">🚨</span>
              <span>
                <strong>خطر طارئ / ريحة غاز / سلك مكشوف</strong>
                <small>افتح إرشادات السلامة وأرقام الطوارئ فورًا</small>
              </span>
            </button>

            <div className="quick-links">
              <button className="btn btn-secondary" onClick={() => go('directory')}>📞 دليل الجهات والأرقام</button>
              <button className="btn btn-secondary" onClick={() => go('map')}>🗺️ قطاعات دار السلام</button>
              <button className="btn btn-secondary" onClick={() => go('status')}>📥 البلاغات المحفوظة</button>
            </div>

            <p className="privacy-note"><strong>خصوصيتك:</strong> لا نطلب اسمك أو رقمك. الموقع اختياري. الصور تُنظّف من بيانات EXIF على جهازك قبل الحفظ.</p>
          </section>
        )}

        {view === 'report' && (
          <section aria-label="تسجيل بلاغ">
            <div className="section-head">
              <button className="btn btn-ghost" onClick={() => go('home')}>← رجوع</button>
              <h1>تسجيل بلاغ</h1>
            </div>
            <div className="steps" aria-label="خطوات البلاغ">
              {['١. الصورة/الوصف', '٢. النوع والمكان', '٣. تأكيد الحفظ'].map((label, i) => (
                <div key={label} className={`step ${step === i + 1 ? 'active' : ''} ${step > i + 1 ? 'done' : ''}`}>{label}</div>
              ))}
            </div>

            {step === 1 && (
              <div className="panel">
                <h2>١) احكي المشكلة أو صوّرها</h2>
                <p className="muted">اختياري: صورة أو وصف صوتي أو كتابة. احذف بيانات الموقع من الصورة تلقائيًا.</p>

                <label className="field-label" htmlFor="desc">وصف المشكلة (اكتب بكلامك)</label>
                <textarea id="desc" className="input" rows={5} value={draft.description}
                  onChange={(e) => setDraft((d) => ({ ...d, description: e.target.value }))}
                  placeholder="مثال: كابل كهرباء مكشوف جنب مدرسة..." />

                <div className="row">
                  <button className="btn btn-secondary" onClick={listening ? stopVoice : startVoice} aria-pressed={listening} aria-label="تسجيل وصف صوتي">
                    {listening ? '⏹️ إيقاف التسجيل' : '🎤 سجّل وصف صوتي'}
                  </button>
                  <button className="btn btn-secondary" onClick={() => speak(draft.description || 'لم يتم كتابة وصف بعد.')} aria-label="قراءة الوصف">🔊 اقرأ الوصف</button>
                </div>

                <label className="field-label" htmlFor="photo">صورة (اختياري) — سيتم إزالة EXIF</label>
                <input id="photo" className="input" type="file" accept="image/*" capture="environment" onChange={(e) => void onImage(e.target.files?.[0])} />
                {draft.imageDataUrl && (
                  <div className="preview">
                    <img src={draft.imageDataUrl} alt="معاينة الصورة بعد إزالة بيانات EXIF" />
                    <button className="btn btn-ghost" onClick={() => setDraft((d) => ({ ...d, imageDataUrl: undefined, imageName: undefined }))}>إزالة الصورة</button>
                  </div>
                )}

                <div className="row end">
                  <button className="btn btn-primary" onClick={() => setStep(2)}>التالي: النوع والمكان</button>
                </div>
              </div>
            )}

            {step === 2 && (
              <div className="panel">
                <h2>٢) نوع المشكلة والمكان</h2>
                <label className="field-label" htmlFor="category">نوع المشكلة</label>
                <select id="category" className="input" value={draft.category || ''} onChange={(e) => setDraft((d) => ({ ...d, category: (e.target.value || null) as ServiceCategory | null }))}>
                  <option value="">اختر نوع المشكلة...</option>
                  {CATEGORIES.map((c) => <option key={c.id} value={c.id}>{c.label} — {c.hint}</option>)}
                </select>

                <label className="field-label" htmlFor="sector">القطاع داخل دار السلام</label>
                <select id="sector" className="input" value={draft.sectorId} onChange={(e) => setDraft((d) => ({ ...d, sectorId: e.target.value }))}>
                  <option value="">اختر القطاع...</option>
                  {SECTORS.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                </select>

                <div className="row">
                  <button className="btn btn-secondary" onClick={() => void useGps()} aria-label="استخدم موقعي الحالي">📍 استخدم موقعي</button>
                  <span className="muted">{draft.lat ? `تم التقاط موقع تقريبي (${draft.lat}, ${draft.lng})` : 'أو اختر يدويًا بدون GPS'}</span>
                </div>

                <label className="field-label" htmlFor="landmark">علامة قريبة / اسم شارع (اختياري)</label>
                <input id="landmark" className="input" value={draft.landmark} onChange={(e) => setDraft((d) => ({ ...d, landmark: e.target.value }))} placeholder="مثال: قرب مدرسة... / شارع..." />

                <div className="boundary-note" role="note">
                  <strong>تنبيه النطاق:</strong> الخدمة للقطاعات الأربعة التابعة لدار السلام فقط.
                  حدائق المعادي الجنوبي (جنوب شارع 164/المترو) تتبع المعادي، وشرق المترو يتبع البساتين، وأثر النبي يتبع مصر القديمة.
                </div>

                <div className="row between">
                  <button className="btn btn-ghost" onClick={() => setStep(1)}>السابق</button>
                  <button className="btn btn-primary" onClick={() => void submit()} disabled={saving || !draft.category || !draft.sectorId}>
                    {saving ? 'جارٍ الحفظ...' : 'حفظ البلاغ على الجهاز'}
                  </button>
                </div>
              </div>
            )}

            {step === 3 && (
              <div className="panel success-panel" role="status">
                <div className="success-icon" aria-hidden="true">✅</div>
                <h2>تم الحفظ في طابور الإرسال</h2>
                <p>البلاغ محفوظ محليًا على جهازك (IndexedDB Outbox). عندما يرجع الإنترنت سيتم إرساله تلقائيًا.</p>
                <ul className="checklist">
                  <li>لا يوجد اسم أو رقم قومي مطلوب.</li>
                  <li>{queue[0]?.exifStripped ? 'تم إزالة بيانات EXIF من الصورة.' : 'لم يتم رفع صورة أو لا توجد بيانات موقع مدمجة.'}</li>
                  <li>الرقم المرجعي المحلي: <strong dir="ltr">{queue[0]?.id?.slice(0, 8) || '—'}</strong></li>
                </ul>
                <div className="row">
                  <button className="btn btn-primary" onClick={() => go('home')}>العودة للرئيسية</button>
                  <button className="btn btn-secondary" onClick={() => go('status')}>عرض البلاغات المحفوظة</button>
                </div>
              </div>
            )}
          </section>
        )}

        {view === 'emergency' && (
          <section aria-label="الطوارئ">
            <div className="section-head">
              <button className="btn btn-ghost" onClick={() => go('home')}>← رجوع</button>
              <h1>وضع الطوارئ</h1>
            </div>
            <div className="danger-panel">
              <h2>لو في خطر دلوقتي: اتصل الأول</h2>
              <p>لو ريحة غاز أو سلك كهرباء مكشوف أو مياه على كهرباء: <strong>ابعد عن المكان واتصل فورًا.</strong> لا تستخدم الكبريت/الولاعة/مفتاح الكهرباء في حالة ريحة غاز.</p>
            </div>
            <div className="contacts-list">
              {EMERGENCY.map((c) => (
                <a key={c.id} className="contact-card emergency" href={`tel:${c.phone}`} aria-label={`اتصال بـ ${c.name} رقم ${c.phone}`}>
                  <div>
                    <div className="contact-name">{c.name}</div>
                    <div className="contact-note">{c.note}</div>
                  </div>
                  <div className="contact-phone" dir="ltr">{c.phone}</div>
                </a>
              ))}
            </div>
            <div className="panel">
              <h2>إرشادات سريعة</h2>
              <ul className="checklist">
                <li><strong>غاز:</strong> اقفل المحبس، افتح الشباك، اخرج، اتصل 129.</li>
                <li><strong>كهرباء:</strong> لا تلمس سلك/مياه، افصل من القاطع لو آمن، اتصل 121.</li>
                <li><strong>صرف/مياه:</strong> ابتعد عن غرف الكهرباء/البيارات، اتصل 175 أو 125.</li>
              </ul>
            </div>
          </section>
        )}

        {view === 'directory' && (
          <section aria-label="دليل الجهات">
            <div className="section-head">
              <button className="btn btn-ghost" onClick={() => go('home')}>← رجوع</button>
              <h1>دليل الجهات والخدمات</h1>
            </div>
            <p className="muted">الأرقام تعمل من الموبايل مباشرة. هذا الدليل محفوظ ويعمل أوفلاين.</p>
            <div className="contacts-list">
              {CONTACTS.map((c) => (
                <a key={c.id} className={`contact-card ${c.emergency ? 'emergency-soft' : ''}`} href={`tel:${c.phone}`} aria-label={`${c.name} ${c.phone}`}>
                  <div>
                    <div className="contact-name">{c.name}</div>
                    <div className="contact-note">{c.note}</div>
                    {c.phones?.length ? <div className="contact-note">بديل: <span dir="ltr">{c.phones.join(' / ')}</span></div> : null}
                  </div>
                  <div className="contact-phone" dir="ltr">{c.phone}</div>
                </a>
              ))}
            </div>
          </section>
        )}

        {view === 'map' && (
          <section aria-label="خريطة وقطاعات دار السلام">
            <div className="section-head">
              <button className="btn btn-ghost" onClick={() => go('home')}>← رجوع</button>
              <h1>قطاعات دار السلام (ملخص)</h1>
            </div>
            <div className="panel">
              <p className="muted">خريطة تفصيلية مجمّعة (PMTiles/H3) تُنتج يوميًا عبر pipeline. هنا ملخص القطاعات الرسمية والنطاق لمنع الالتباس.</p>
              <div className="sectors">
                {SECTORS.map((s) => (
                  <div key={s.id} className="sector-card">
                    <div className="sector-name">{s.name}</div>
                    <div className="sector-meta">تابع لحي/قسم شرطة دار السلام</div>
                  </div>
                ))}
              </div>
            </div>
            <div className="panel warn">
              <h2>تمييز حدودي مهم</h2>
              <ul className="checklist">
                {OUT_OF_SCOPE.map((o) => (
                  <li key={o.area}><strong>{o.area}:</strong> {o.goesTo}</li>
                ))}
              </ul>
            </div>
            <div className="panel">
              <h2>المحاور المرجعية</h2>
              <p>كورنيش النيل — الطريق البطيء — الطريق الدائري — شارع مصر حلوان الزراعي — طريق الفيوم.</p>
            </div>
          </section>
        )}

        {view === 'status' && (
          <section aria-label="البلاغات المحفوظة">
            <div className="section-head">
              <button className="btn btn-ghost" onClick={() => go('home')}>← رجوع</button>
              <h1>البلاغات المحفوظة على جهازك</h1>
            </div>
            <p className="muted">هذه القائمة محلية (Outbox). لا تُعرض للعامة. حالة "معلّق" تعني بانتظار اتصال للإرسال.</p>
            {queue.length === 0 ? <div className="panel">لا يوجد بلاغات محفوظة بعد.</div> : (
              <div className="queue-list">
                {queue.map((r) => (
                  <article key={r.id} className="queue-item">
                    <div className="queue-top">
                      <strong>{categoryLabel(r.category)}</strong>
                      <span className={`badge ${r.status === 'pending' ? 'pending' : 'synced'}`}>{r.status === 'pending' ? 'معلّق (محفوظ محليًا)' : 'تمت المزامنة'}</span>
                    </div>
                    <div className="muted">{SECTORS.find(s => s.id === r.sectorId)?.name || 'قطاع غير محدد'}</div>
                    <div>{r.description || <span className="muted">(بدون وصف مكتوب)</span>}</div>
                    <div className="queue-meta" dir="ltr">{new Date(r.createdAt).toLocaleString('ar-EG')} · {r.id.slice(0, 8)}</div>
                  </article>
                ))}
              </div>
            )}
            <div className="row">
              <button className="btn btn-secondary" onClick={() => void refreshQueue()}>تحديث</button>
              <button className="btn btn-primary" onClick={() => go('report')}>بلاغ جديد</button>
            </div>
          </section>
        )}
      </main>

      <footer className="footer">
        <p>عين الشارع — حي دار السلام. يعمل أوفلاين. لا يطلب بيانات شخصية. للأرقام الرسمية: 121 / 125 / 175 / 129 / 16528.</p>
      </footer>
    </div>
  );
}
