import { useEffect, useState } from 'react';

export type ElderModeState = {
  enabled: boolean;
  fontScale: number; // 1, 1.25, 1.5
  highContrast: boolean;
  voiceAssist: boolean;
};

const STORAGE_KEY = 'ain_elder_mode_v1';

const DEFAULT_STATE: ElderModeState = {
  enabled: false,
  fontScale: 1,
  highContrast: false,
  voiceAssist: false
};

export function loadElderModeState(): ElderModeState {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return DEFAULT_STATE;
    const parsed = JSON.parse(raw) as Partial<ElderModeState>;
    return {
      enabled: !!parsed.enabled,
      fontScale: parsed.fontScale === 1.25 || parsed.fontScale === 1.5 ? parsed.fontScale : 1,
      highContrast: !!parsed.highContrast,
      voiceAssist: !!parsed.voiceAssist
    };
  } catch {
    return DEFAULT_STATE;
  }
}

export function saveElderModeState(state: ElderModeState): void {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    // ignore
  }
}

type Props = {
  onEmergency: () => void;
  onPharmacy: () => void;
  onDirectory: () => void;
  onReport: () => void;
  onSpeak?: (text: string) => void;
  onChange?: (state: ElderModeState) => void;
};

export function ElderModeBar({ onEmergency, onPharmacy, onDirectory, onReport, onSpeak, onChange }: Props) {
  const [state, setState] = useState<ElderModeState>(loadElderModeState);

  useEffect(() => {
    saveElderModeState(state);
    onChange?.(state);
  }, [state, onChange]);

  function update(patch: Partial<ElderModeState>) {
    setState((s) => {
      const next = { ...s, ...patch };
      // If enabling elder mode, set friendly defaults unless already customized.
      if (patch.enabled === true && !s.enabled) {
        next.fontScale = s.fontScale === 1 ? 1.25 : s.fontScale;
      }
      if (patch.enabled === false) {
        next.fontScale = 1;
        next.highContrast = false;
        next.voiceAssist = false;
      }
      return next;
    });
  }

  function speak(text: string) {
    if (onSpeak) { onSpeak(text); return; }
    if (!('speechSynthesis' in window)) return;
    window.speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'ar-EG';
    u.rate = 0.9;
    window.speechSynthesis.speak(u);
  }

  const quickActionStyle: React.CSSProperties = {
    minHeight: 60,
    fontSize: state.enabled ? '1.15rem' : '1rem',
    padding: '14px 16px'
  };

  return (
    <section className="panel elder-bar" aria-label="وضع كبار السن والوصول السريع" style={state.enabled ? { border: '2px solid #0f766e', background: '#f0fdfa' } : undefined}>
      <div className="row between" style={{ alignItems: 'center', marginTop: 0 }}>
        <div>
          <h2 style={{ margin: 0, fontSize: state.enabled ? '1.5rem' : '1.2rem' }}>وضع كبار السن</h2>
          <p className="muted" style={{ margin: '4px 0 0' }}>أزرار أكبر، تباين أوضح، ووصول سريع للخدمات.</p>
        </div>
        <label className="elder-toggle" style={{ display: 'inline-flex', alignItems: 'center', gap: 10, minHeight: 56, fontWeight: 700 }}>
          <input
            type="checkbox"
            checked={state.enabled}
            onChange={(e) => update({ enabled: e.target.checked })}
            aria-label="تفعيل وضع كبار السن"
            style={{ width: 28, height: 28 }}
          />
          {state.enabled ? 'مفعّل' : 'غير مفعّل'}
        </label>
      </div>

      {state.enabled && (
        <div style={{ marginTop: 14 }}>
          <div className="row" style={{ marginTop: 0 }}>
            <button type="button" className={`chip ${state.fontScale === 1.25 ? 'active' : ''}`} onClick={() => update({ fontScale: 1.25 })} aria-pressed={state.fontScale === 1.25} style={{ minHeight: 56 }}>خط كبير</button>
            <button type="button" className={`chip ${state.fontScale === 1.5 ? 'active' : ''}`} onClick={() => update({ fontScale: 1.5 })} aria-pressed={state.fontScale === 1.5} style={{ minHeight: 56 }}>خط أكبر</button>
            <button type="button" className={`chip ${state.highContrast ? 'active' : ''}`} onClick={() => update({ highContrast: !state.highContrast })} aria-pressed={state.highContrast} style={{ minHeight: 56 }}>تباين عالي</button>
            <button type="button" className={`chip ${state.voiceAssist ? 'active' : ''}`} onClick={() => { const next = !state.voiceAssist; update({ voiceAssist: next }); if (next) speak('تم تفعيل المساعدة الصوتية. استخدم الأزرار الكبيرة للوصول السريع.'); }} aria-pressed={state.voiceAssist} style={{ minHeight: 56 }}>🔊 مساعدة صوتية</button>
          </div>

          <div className="grid-2" style={{ marginTop: 14 }} aria-label="وصول سريع">
            <button type="button" className="btn btn-primary" style={{ ...quickActionStyle, background: '#b91c1c' }} onClick={() => { if (state.voiceAssist) speak('فتح أرقام الطوارئ'); onEmergency(); }}>
              🚨 طوارئ / أرقام مهمة
            </button>
            <button type="button" className="btn btn-secondary" style={quickActionStyle} onClick={() => { if (state.voiceAssist) speak('فتح دليل الصيدليات والعيادات'); onPharmacy(); }}>
              💊 صيدلية / عيادة قريبة
            </button>
            <button type="button" className="btn btn-secondary" style={quickActionStyle} onClick={() => { if (state.voiceAssist) speak('فتح دليل الحرفيين والخدمات'); onDirectory(); }}>
              🔧 حرفي / خدمة محلية
            </button>
            <button type="button" className="btn btn-secondary" style={quickActionStyle} onClick={() => { if (state.voiceAssist) speak('فتح نموذج الإبلاغ عن مشكلة'); onReport(); }}>
              📝 بلّغ عن مشكلة
            </button>
          </div>
        </div>
      )}
    </section>
  );
}
