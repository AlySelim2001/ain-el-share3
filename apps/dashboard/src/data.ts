export const SECTORS = [
  { id: 'malaa_north', name: 'الملاءة شمال شارع الفيوم' },
  { id: 'malaa_south', name: 'الملاءة جنوب شارع الفيوم' },
  { id: 'geziret_dar_el_salam', name: 'جزيرة دار السلام' },
  { id: 'hadayek_el_maadi_dar_el_salam', name: 'حدائق المعادي (تابع لدار السلام)' }
] as const;
export type SectorId = typeof SECTORS[number]['id'] | 'all';
export type Service = 'electricity' | 'water' | 'gas' | 'sewage' | 'infra';
export type Status = 'new' | 'in_progress' | 'resolved' | 'escalated';
export type Priority = 'urgent' | 'medium' | 'low';

export const SERVICE_LABELS: Record<Service, string> = { electricity: 'كهرباء', water: 'مياه', gas: 'غاز', sewage: 'صرف صحي', infra: 'بنية تحتية' };
export const STATUS_LABELS: Record<Status, string> = { new: 'جديد', in_progress: 'قيد المتابعة', resolved: 'تم الحل', escalated: 'مُصعّد' };
export const PRIORITY_LABELS: Record<Priority, string> = { urgent: 'عاجل', medium: 'متوسط', low: 'منخفض' };

export type ReportAgg = { id: string; sector: typeof SECTORS[number]['id']; service: Service; status: Status; priority: Priority; reports: number; reporters: number; street: string; openHours: number; slaHours: number; stress: number; };

// No static DEMO reports/crisis defaults. Dashboard reads live aggregated views and shows explicit empty/unavailable states.

export const ARTISAN_CONTRIBS = [
  { role: 'حرفي تشجير', sector: 'الملاءة شمال شارع الفيوم', initiative: 'تشجير أحواض أمام نقطة انتظار', status: 'منفذة', impact: 'تحسن مظهر نقطة مجمعة' },
  { role: 'حرفي دهانات زخرفية', sector: 'جزيرة دار السلام', initiative: 'تجديد مدخل مدرسة (بموافقة الجهة)', status: 'قيد التنفيذ', impact: 'قيد القياس' },
  { role: 'حرفي نجارة', sector: 'الملاءة جنوب شارع الفيوم', initiative: 'إصلاح مقاعد عامة بممر آمن', status: 'مقبول', impact: 'مجدول' },
  { role: 'مبادرة تنظيف مجتمعية', sector: 'حدائق المعادي (تابع لدار السلام)', initiative: 'حملة نظافة شارع مجمعة', status: 'منفذة', impact: 'انخفاض بلاغات نظافة (مجمّع)' }
];
