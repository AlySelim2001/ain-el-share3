import { useEffect, useMemo, useState } from 'react';
import { ARTISAN_CONTRIBS, CRISIS, DEMO_REPORTS, PRIORITY_LABELS, SERVICE_LABELS, SECTORS, STATUS_LABELS } from './data';
import { config } from './config';
import { fetchMapsManifest } from './maps';
import type { Priority, Service, Status } from './data';

export default function App() {
  const [sector, setSector] = useState<string>('all');
  const [service, setService] = useState<string>('all');
  const [status, setStatus] = useState<string>('all');
  const [priority, setPriority] = useState<string>('all');
  const [mapsKMin, setMapsKMin] = useState<number | null>(null);

  useEffect(() => {
    void fetchMapsManifest().then((m) => { if (m) setMapsKMin(m.k_anonymity ?? 3); });
  }, []);

  const filtered = useMemo(() => DEMO_REPORTS.filter((r) =>
    (sector === 'all' || r.sector === sector) &&
    (service === 'all' || r.service === service) &&
    (status === 'all' || r.status === status) &&
    (priority === 'all' || r.priority === priority)
  ), [sector, service, status, priority]);

  const kpis = useMemo(() => {
    const total = filtered.reduce((a, b) => a + b.reports, 0);
    const resolved = filtered.filter(r => r.status === 'resolved').reduce((a, b) => a + b.reports, 0);
    const urgent = filtered.filter(r => r.priority === 'urgent').reduce((a, b) => a + b.reports, 0);
    const open = filtered.filter(r => r.status !== 'resolved');
    const avgResp = open.length ? Math.round(open.reduce((a, b) => a + Math.min(b.openHours, b.slaHours), 0) / open.length) : 0;
    const avgStress = filtered.length ? Math.round(filtered.reduce((a, b) => a + b.stress, 0) / filtered.length) : 0;
    const resolutionRate = total ? Math.round((resolved / total) * 100) : 0;
    return { total, resolved, urgent, avgResp, avgStress, resolutionRate };
  }, [filtered]);

  const streetRanking = useMemo(() => [...filtered].sort((a, b) => b.stress - a.stress || b.reports - a.reports), [filtered]);

  function exportCsv() {
    const header = ['الشارع/المجموعة','القطاع','الخدمة','الأولوية','الحالة','بلاغات مجمعة','مبلّغون مستقلون','ساعات مفتوحة','SLA ساعة','مؤشر العبء'];
    const rows = filtered.map(r => [
      r.street, SECTORS.find(s=>s.id===r.sector)?.name || r.sector, SERVICE_LABELS[r.service], PRIORITY_LABELS[r.priority], STATUS_LABELS[r.status],
      r.reports, r.reporters, r.openHours, r.slaHours, r.stress
    ]);
    const csv = [header, ...rows].map(row => row.map(v => `"${String(v).replace(/"/g,'""')}"`).join(',')).join('\n');
    const blob = new Blob(['\ufeff' + csv], { type: 'text/csv;charset=utf-8;' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `dar-el-salam-weekly-report-${new Date().toISOString().slice(0,10)}.csv`;
    a.click();
    URL.revokeObjectURL(a.href);
  }

  return (
    <div className="app">
      <header className="header no-print">
        <div>
          <div className="eyebrow">عين الشارع — لوحة القرار</div>
          <h1>متابعة خدمات دار السلام</h1>
          <p className="sub">تقرير مجمّع للقطاعات الأربعة (عرض تجريبي Demo). لا بيانات شخصية للمبلّغين. k-anonymity ≥ 3.</p>
        </div>
        <div className="header-actions">
          <button className="btn" onClick={exportCsv} aria-label="تصدير التقرير CSV">⬇ تصدير CSV</button>
          <button className="btn primary" onClick={() => window.print()} aria-label="طباعة التقرير الأسبوعي">🖨 طباعة / PDF</button>
        </div>
      </header>

      <main className="container">
        {CRISIS.active && (
          <section className="crisis-banner" aria-label="وضع الأزمات الكبرى">
            <div className="crisis-badge">🚨 وضع أزمة (تجريبي)</div>
            <div className="crisis-grid">
              <div>
                <h2>{CRISIS.title}</h2>
                <p><strong>النطاق:</strong> {CRISIS.sector} (مجمّع H3) · <strong>الحالة:</strong> {CRISIS.status}</p>
                <p><strong>إرشاد سلامة:</strong> {CRISIS.safety}</p>
              </div>
              <div className="crisis-stats">
                <div className="cstat"><span className="n">{CRISIS.affectedAgg}</span><span className="l">تأكيد "متضرر" (مجمّع)</span></div>
                <div className="cstat"><span className="n">{CRISIS.reports2h}</span><span className="l">بلاغات خلال ساعتين</span></div>
                <div className="cstat"><span className="n">{CRISIS.distinctReporters2h}</span><span className="l">مُبلّغون مستقلون</span></div>
              </div>
            </div>
            <div className="crisis-meta">آخر تحديث: {CRISIS.lastUpdate} · k-anonymity: {CRISIS.kOk ? 'متحقق' : 'مخفي'} · لا نقاط فردية</div>
          </section>
        )}

        <section aria-label="مؤشرات الأداء">
          <div className="section-title"><h2>مؤشرات الأداء (KPIs)</h2><span className="pill-demo">{config.demoMode ? 'وضع Demo (بدون اتصال Supabase)' : 'متصل (إعدادات عامة)'} — بيانات مجمّعة · {mapsKMin !== null ? `الخريطة العامة متاحة (k ≥ ${mapsKMin})` : 'الخريطة العامة غير متاحة (fallback)'}</span></div>
          {config.demoMode && <p className="muted small">لم يتم ضبط متغيرات Supabase العامة بعد؛ تُعرض بيانات تجريبية مجمّعة فقط (لا بيانات شخصية).</p>}
          <div className="kpis">
            <div className="kpi"><div className="kpi-n">{kpis.total}</div><div className="kpi-l">إجمالي البلاغات المجمّعة</div></div>
            <div className="kpi"><div className="kpi-n">{kpis.avgResp} س</div><div className="kpi-l">متوسط زمن ضمن SLA (مفتوحة)</div></div>
            <div className="kpi"><div className="kpi-n">{kpis.resolutionRate}%</div><div className="kpi-l">نسبة الحل</div></div>
            <div className="kpi"><div className="kpi-n">{kpis.avgStress}</div><div className="kpi-l">متوسط مؤشر العبء (CSSI)</div></div>
            <div className="kpi urgent"><div className="kpi-n">{kpis.urgent}</div><div className="kpi-l">بلاغات عاجلة مجمّعة</div></div>
          </div>
        </section>

        <section className="panel" aria-label="الفلاتر">
          <div className="section-title"><h2>تصفية فورية</h2></div>
          <div className="filters no-print">
            <label>القطاع<select value={sector} onChange={e=>setSector(e.target.value)}><option value="all">كل القطاعات (دار السلام)</option>{SECTORS.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></label>
            <label>الخدمة<select value={service} onChange={e=>setService(e.target.value)}><option value="all">كل الخدمات</option>{Object.entries(SERVICE_LABELS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
            <label>الحالة<select value={status} onChange={e=>setStatus(e.target.value)}><option value="all">كل الحالات</option>{Object.entries(STATUS_LABELS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
            <label>الأولوية<select value={priority} onChange={e=>setPriority(e.target.value)}><option value="all">كل الأولويات</option>{Object.entries(PRIORITY_LABELS).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select></label>
          </div>
          <div className="filter-summary print-only">القطاع: {sector==='all'?'الكل':SECTORS.find(s=>s.id===sector)?.name} | الخدمة: {service==='all'?'الكل':SERVICE_LABELS[service as Service]} | الحالة: {status==='all'?'الكل':STATUS_LABELS[status as Status]} | الأولوية: {priority==='all'?'الكل':PRIORITY_LABELS[priority as Priority]}</div>
        </section>

        <section className="panel" aria-label="ترتيب الشوارع">
          <div className="section-title"><h2>ترتيب الشوارع/المجموعات حسب الأولوية والعبء</h2><span className="muted">مجمّع — بدون بيانات مبلّغين</span></div>
          <div className="table-wrap">
            <table>
              <thead><tr><th>الشارع/المجموعة</th><th>القطاع</th><th>الخدمة</th><th>الأولوية</th><th>الحالة</th><th>بلاغات</th><th>مبلّغون مستقلون</th><th>SLA</th><th>CSSI</th></tr></thead>
              <tbody>
                {streetRanking.map(r => (
                  <tr key={r.id}>
                    <td>{r.street}</td>
                    <td>{SECTORS.find(s=>s.id===r.sector)?.name}</td>
                    <td>{SERVICE_LABELS[r.service]}</td>
                    <td><span className={`pill p-${r.priority}`}>{PRIORITY_LABELS[r.priority]}</span></td>
                    <td>{STATUS_LABELS[r.status]}</td>
                    <td>{r.reports}</td>
                    <td>{r.reporters} (≥3)</td>
                    <td>{r.openHours}س / {r.slaHours}س</td>
                    <td><span className={`stress ${r.stress>=70?'high':r.stress>=40?'med':'low'}`}>{r.stress}</span></td>
                  </tr>
                ))}
                {streetRanking.length===0 && <tr><td colSpan={9} className="empty">لا توجد صفوف مطابقة (أو بيانات أقل من حد الخصوصية).</td></tr>}
              </tbody>
            </table>
          </div>
        </section>

        <section className="panel" aria-label="مساهمات الحرفيين">
          <div className="section-title"><h2>مساهمات الحرفيين والمقترحات المجتمعية (مجهولة الهوية)</h2></div>
          <div className="table-wrap">
            <table>
              <thead><tr><th>الدور (مجهول)</th><th>القطاع</th><th>المبادرة</th><th>الحالة</th><th>الأثر (مجمّع)</th></tr></thead>
              <tbody>
                {ARTISAN_CONTRIBS.map((c, i) => (
                  <tr key={i}><td>{c.role}</td><td>{c.sector}</td><td>{c.initiative}</td><td>{c.status}</td><td>{c.impact}</td></tr>
                ))}
              </tbody>
            </table>
          </div>
          <p className="muted small">* لا تُعرض أسماء أو أرقام أو عناوين. أي مساهمة فردية تظهر فقط بموافقة صريحة وباسم مستعار (غير مفعّل في هذا العرض).</p>
        </section>
      </main>

      <footer className="footer">
        <div>حي دار السلام — المنطقة الجنوبية، القاهرة. التقرير للمتابعة التشغيلية داخل النطاق فقط.</div>
        <div className="muted small">الخصوصية: لا PII، لا مواقع منازل، تجميع k-anonymity ≥ 3. بيانات الشاشة تجريبية (Demo) لأغراض العرض.</div>
      </footer>
    </div>
  );
}
