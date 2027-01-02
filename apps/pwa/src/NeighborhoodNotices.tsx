import { useEffect, useMemo, useState } from 'react';
import { SECTORS } from './data';
import {
  OCCASION_SUBTYPES,
  listNeighborhoodNotices,
  submitNeighborhoodNotice,
  type NoticeType,
  type OccasionSubtype,
  type PublicNeighborhoodNotice,
  type SectorCode
} from './social';

type Props = {
  onSpeak?: (text: string) => void;
};

export function NeighborhoodNotices({ onSpeak }: Props) {
  const [items, setItems] = useState<PublicNeighborhoodNotice[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [fromCache, setFromCache] = useState(false);
  const [notice, setNotice] = useState('');

  const [tab, setTab] = useState<NoticeType>('obituary');
  const [sector, setSector] = useState<SectorCode | ''>('');

  const [showForm, setShowForm] = useState(false);
  const [saving, setSaving] = useState(false);
  const [formSector, setFormSector] = useState<SectorCode | ''>('');
  const [formOccasion, setFormOccasion] = useState<OccasionSubtype>('wedding');
  const [formName, setFormName] = useState('');
  const [formMessage, setFormMessage] = useState('');
  const [formVenue, setFormVenue] = useState('');
  const [formEventAt, setFormEventAt] = useState('');

  async function load() {
    setLoading(true);
    setError('');
    const res = await listNeighborhoodNotices();
    setItems(res.items);
    setFromCache(res.fromCache);
    setError(res.error || '');
    setLoading(false);
  }

  useEffect(() => { void load(); }, []);

  const filtered = useMemo(() => {
    return items.filter((n) => {
      if (n.notice_type !== tab) return false;
      if (sector && n.sector_code !== sector) return false;
      return true;
    });
  }, [items, tab, sector]);

  function speak(text: string) {
    if (onSpeak) { onSpeak(text); return; }
    if (!('speechSynthesis' in window)) return;
    window.speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'ar-EG';
    u.rate = 0.95;
    window.speechSynthesis.speak(u);
  }

  function resetForm() {
    setFormName('');
    setFormMessage('');
    setFormVenue('');
    setFormEventAt('');
    setFormOccasion('wedding');
  }

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setNotice('');
    setSaving(true);
    try {
      await submitNeighborhoodNotice({
        sector_code: formSector as SectorCode,
        notice_type: tab,
        occasion_subtype: tab === 'occasion' ? formOccasion : null,
        honoree_name: formName,
        message_ar: formMessage,
        venue_hint: formVenue,
        event_at: formEventAt || undefined
      });
      setNotice('تم استلام الإعلان للمراجعة. لن يظهر للعامة إلا بعد الاعتماد (pending_review).');
      setShowForm(false);
      resetForm();
    } catch (err) {
      setNotice(err instanceof Error ? err.message : 'تعذر الإرسال الآن.');
    } finally {
      setSaving(false);
    }
  }

  const isObituary = tab === 'obituary';

  return (
    <section aria-label="إعلانات الحي" className="panel" style={{ marginTop: 16 }}>
      <div className="section-head" style={{ marginBottom: 8 }}>
        <h2 style={{ margin: 0 }}>إعلانات الحي</h2>
        <button type="button" className="btn btn-secondary" onClick={() => void load()} disabled={loading} style={{ minHeight: 48 }}>
          {loading ? 'جارٍ التحميل...' : 'تحديث'}
        </button>
      </div>
      <p className="muted" style={{ marginTop: 0 }}>
        مساحة محترمة لمواساة أهل الحي والتهنئة بالمناسبات. الإعلانات تُراجع قبل النشر وتظهر داخل دار السلام فقط.
      </p>

      {fromCache && <div className="notice" role="status">أوفلاين/اتصال ضعيف: يتم عرض آخر نسخة محفوظة على الجهاز.</div>}
      {error && <div className="notice" role="status">{error}</div>}
      {notice && <div className="notice" role="status" aria-live="polite">{notice}</div>}

      <div className="row" role="tablist" aria-label="نوع الإعلان" style={{ flexWrap: 'wrap' }}>
        <button
          type="button"
          role="tab"
          aria-selected={isObituary}
          className={`chip ${isObituary ? 'active' : ''}`}
          style={{ minHeight: 48 }}
          onClick={() => { setTab('obituary'); setShowForm(false); setNotice(''); }}
        >
          الوفيات والعزاء
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={!isObituary}
          className={`chip ${!isObituary ? 'active' : ''}`}
          style={{ minHeight: 48 }}
          onClick={() => { setTab('occasion'); setShowForm(false); setNotice(''); }}
        >
          مناسبات وتهاني
        </button>
      </div>

      <div className="row" style={{ alignItems: 'flex-end', marginTop: 12 }}>
        <label style={{ flex: 1, minWidth: 180 }}>
          <div className="field-label">القطاع</div>
          <select className="input" value={sector} onChange={(e) => setSector((e.target.value || '') as SectorCode | '')} aria-label="تصفية حسب القطاع">
            <option value="">كل القطاعات</option>
            {SECTORS.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
          </select>
        </label>
      </div>

      <div className="panel" style={{ marginTop: 12, background: isObituary ? '#f8fafc' : '#f0fdf4', borderColor: isObituary ? '#cbd5e1' : '#86efac' }}>
        <strong>تنبيه خصوصية</strong>
        <ul className="checklist" style={{ marginTop: 6, marginBottom: 0 }}>
          <li>لا تكتب رقم قومي أو رقم شقة أو عنوان منزل.</li>
          <li>اكتب اسم الأسرة/الشخص ومكان عام فقط (مثل المسجد) عند الحاجة.</li>
          <li>كل إعلان يمر بمراجعة قبل النشر.</li>
        </ul>
      </div>

      <div className="row" style={{ marginTop: 14 }}>
        <button type="button" className="btn btn-primary" onClick={() => { setShowForm((v) => !v); setNotice(''); }} style={{ minHeight: 48 }} aria-expanded={showForm}>
          {showForm ? 'إغلاق نموذج الإعلان' : (isObituary ? '＋ إضافة إعلان عزاء للمراجعة' : '＋ إضافة تهنئة للمراجعة')}
        </button>
        <button type="button" className="btn btn-secondary" onClick={() => speak(isObituary ? 'قسم الوفيات والعزاء. يمكنك قراءة إعلانات العزاء المعتمدة أو إرسال إعلان للمراجعة.' : 'قسم المناسبات والتهاني. يمكنك قراءة التهاني المعتمدة أو إرسال تهنئة للمراجعة.')} style={{ minHeight: 48 }}>
          🔊 قراءة مساعدة
        </button>
      </div>

      {showForm && (
        <form className="panel" onSubmit={onSubmit} style={{ marginTop: 14, background: '#f8fafc' }} aria-label={isObituary ? 'إضافة إعلان عزاء' : 'إضافة تهنئة'}>
          <h3 style={{ marginTop: 0 }}>{isObituary ? 'إعلان عزاء (مراجعة قبل النشر)' : 'تهنئة/مناسبة (مراجعة قبل النشر)'}</h3>
          <div className="grid-2">
            <label>
              <div className="field-label">القطاع</div>
              <select className="input" value={formSector} onChange={(e) => setFormSector(e.target.value as SectorCode | '')} required>
                <option value="">اختر القطاع...</option>
                {SECTORS.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
              </select>
            </label>
            {!isObituary && (
              <label>
                <div className="field-label">نوع المناسبة</div>
                <select className="input" value={formOccasion} onChange={(e) => setFormOccasion(e.target.value as OccasionSubtype)}>
                  {OCCASION_SUBTYPES.map((o) => <option key={o.id} value={o.id}>{o.label}</option>)}
                </select>
              </label>
            )}
          </div>
          <label>
            <div className="field-label">{isObituary ? 'اسم المتوفّى/الأسرة' : 'اسم المهنَّأ/الأسرة'}</div>
            <input className="input" value={formName} onChange={(e) => setFormName(e.target.value)} maxLength={120} required placeholder={isObituary ? 'مثال: أسرة المرحوم...' : 'مثال: مبروك لـ...'} />
          </label>
          <label>
            <div className="field-label">{isObituary ? 'ملاحظة/مكان العزاء أو الصلاة (اختياري)' : 'رسالة التهنئة (اختياري)'}</div>
            <textarea className="input" rows={3} value={formMessage} onChange={(e) => setFormMessage(e.target.value)} maxLength={700} placeholder={isObituary ? 'مثال: العزاء بمسجد ... بعد صلاة ...' : 'اكتب تهنئة قصيرة ومحترمة'} />
          </label>
          <label>
            <div className="field-label">{isObituary ? 'المسجد/مكان العزاء (اختياري، مكان عام فقط)' : 'مكان المناسبة (اختياري، مكان عام فقط)'}</div>
            <input className="input" value={formVenue} onChange={(e) => setFormVenue(e.target.value)} maxLength={160} placeholder="مثال: مسجد ..." />
          </label>
          <label>
            <div className="field-label">{isObituary ? 'موعد الصلاة/العزاء (اختياري)' : 'موعد المناسبة (اختياري)'}</div>
            <input className="input" type="datetime-local" value={formEventAt} onChange={(e) => setFormEventAt(e.target.value)} />
          </label>
          <p className="muted small">سيتم إرسال الإعلان للمراجعة فقط. لا يُنشر أي بيانات شخصية حساسة.</p>
          <div className="row">
            <button type="submit" className="btn btn-primary" disabled={saving} style={{ minHeight: 48 }}>{saving ? 'جارٍ الإرسال...' : 'إرسال للمراجعة'}</button>
          </div>
        </form>
      )}

      <div style={{ marginTop: 16 }}>
        <h3>{isObituary ? `إعلانات عزاء معتمدة (${filtered.length})` : `تهاني معتمدة (${filtered.length})`}</h3>
        {(!loading && filtered.length === 0) && (
          <div className="panel" role="status">
            {isObituary ? 'لا توجد إعلانات عزاء معتمدة مطابقة الآن.' : 'لا توجد تهاني معتمدة مطابقة الآن.'}
          </div>
        )}
        <div className="queue-list" aria-live="polite">
          {filtered.map((n) => (
            <article
              key={n.notice_id}
              className="queue-item"
              style={n.notice_type === 'obituary'
                ? { background: '#f8fafc', borderColor: '#cbd5e1' }
                : { background: '#f0fdf4', borderColor: '#86efac' }}
            >
              <div className="queue-top">
                <strong>{n.honoree_name}</strong>
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                  {n.notice_type === 'obituary' ? (
                    <span className="badge" style={{ background: '#e2e8f0', color: '#334155' }}>إعلان عزاء</span>
                  ) : (
                    <span className="badge" style={{ background: '#dcfce7', color: '#166534' }}>
                      {OCCASION_SUBTYPES.find((o) => o.id === n.occasion_subtype)?.label || 'تهنئة'}
                    </span>
                  )}
                </div>
              </div>
              <div className="muted">{SECTORS.find((s) => s.id === n.sector_code)?.name || n.sector_code}</div>
              {n.message_ar && <div style={{ marginTop: 6 }}>{n.message_ar}</div>}
              {(n.venue_hint || n.event_at) && (
                <div className="muted small" style={{ marginTop: 8 }}>
                  {n.venue_hint ? <>المكان: {n.venue_hint}</> : null}
                  {n.venue_hint && n.event_at ? ' · ' : null}
                  {n.event_at ? <>الموعد: <span dir="ltr">{new Date(n.event_at).toLocaleString('ar-EG')}</span></> : null}
                </div>
              )}
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}
