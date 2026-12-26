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
export const DEMO_REPORTS: ReportAgg[] = [
  { id: 'A1', sector: 'malaa_north', service: 'electricity', status: 'in_progress', priority: 'urgent', reports: 18, reporters: 12, street: 'مجموعة شوارع الملاءة الشمالية أ', openHours: 30, slaHours: 24, stress: 74 },
  { id: 'A2', sector: 'malaa_north', service: 'water', status: 'new', priority: 'medium', reports: 7, reporters: 5, street: 'محور قرب طريق الفيوم', openHours: 10, slaHours: 24, stress: 46 },
  { id: 'A3', sector: 'malaa_north', service: 'sewage', status: 'escalated', priority: 'urgent', reports: 14, reporters: 11, street: 'شارع جانبي قرب مصر حلوان الزراعي', openHours: 52, slaHours: 24, stress: 81 },
  { id: 'B1', sector: 'malaa_south', service: 'sewage', status: 'in_progress', priority: 'urgent', reports: 21, reporters: 16, street: 'الملاءة الجنوبية قرب سوق الملاءة', openHours: 36, slaHours: 24, stress: 88 },
  { id: 'B2', sector: 'malaa_south', service: 'gas', status: 'in_progress', priority: 'urgent', reports: 5, reporters: 4, street: 'مجموعة الملاءة الجنوبية ب', openHours: 3, slaHours: 4, stress: 69 },
  { id: 'B3', sector: 'malaa_south', service: 'infra', status: 'new', priority: 'low', reports: 6, reporters: 4, street: 'ممر سكني جنوب الفيوم', openHours: 72, slaHours: 168, stress: 28 },
  { id: 'C1', sector: 'geziret_dar_el_salam', service: 'water', status: 'in_progress', priority: 'medium', reports: 9, reporters: 7, street: 'جزيرة دار السلام (مجموعة أ)', openHours: 20, slaHours: 24, stress: 52 },
  { id: 'C2', sector: 'geziret_dar_el_salam', service: 'electricity', status: 'resolved', priority: 'low', reports: 4, reporters: 3, street: 'جزيرة دار السلام (مجموعة ب)', openHours: 0, slaHours: 24, stress: 18 },
  { id: 'D1', sector: 'hadayek_el_maadi_dar_el_salam', service: 'electricity', status: 'in_progress', priority: 'medium', reports: 11, reporters: 8, street: 'حدائق المعادي (دار السلام) أ', openHours: 18, slaHours: 24, stress: 57 },
  { id: 'D2', sector: 'hadayek_el_maadi_dar_el_salam', service: 'infra', status: 'new', priority: 'low', reports: 5, reporters: 4, street: 'محور قرب الطريق الدائري', openHours: 96, slaHours: 168, stress: 31 }
];

export const CRISIS = {
  active: true,
  title: 'أزمة خدمة — صرف صحي (نطاق مجمّع)',
  sector: 'الملاءة جنوب شارع الفيوم',
  status: 'جارٍ الاحتواء',
  affectedAgg: 67,
  reports2h: 23,
  distinctReporters2h: 16,
  safety: 'تجنب ملامسة مياه الصرف، أبعد الأطفال، لا تفتح البالوعات. اتصل 175 للطوارئ.',
  lastUpdate: '2026-04-06 18:40 (تجريبي)',
  kOk: true
};

export const ARTISAN_CONTRIBS = [
  { role: 'حرفي تشجير', sector: 'الملاءة شمال شارع الفيوم', initiative: 'تشجير أحواض أمام نقطة انتظار', status: 'منفذة', impact: 'تحسن مظهر نقطة مجمعة' },
  { role: 'حرفي دهانات زخرفية', sector: 'جزيرة دار السلام', initiative: 'تجديد مدخل مدرسة (بموافقة الجهة)', status: 'قيد التنفيذ', impact: 'قيد القياس' },
  { role: 'حرفي نجارة', sector: 'الملاءة جنوب شارع الفيوم', initiative: 'إصلاح مقاعد عامة بممر آمن', status: 'مقبول', impact: 'مجدول' },
  { role: 'مبادرة تنظيف مجتمعية', sector: 'حدائق المعادي (تابع لدار السلام)', initiative: 'حملة نظافة شارع مجمعة', status: 'منفذة', impact: 'انخفاض بلاغات نظافة (مجمّع)' }
];
