import type { AuthorityContact } from './types';

export const SECTORS = [
  { id: 'malaa_north', name: 'الملاءة شمال شارع الفيوم' },
  { id: 'malaa_south', name: 'الملاءة جنوب شارع الفيوم' },
  { id: 'geziret_dar_el_salam', name: 'جزيرة دار السلام (من مصر حلوان الزراعي حتى شارع الفتح)' },
  { id: 'hadayek_el_maadi_dar_el_salam', name: 'قطاع حدائق المعادي التابع لدار السلام فقط' }
] as const;

export const OUT_OF_SCOPE = [
  { area: 'جنوب خط شارع 164 / سور مترو حلوان / حسنين الدسوقي / أحمد زكي', goesTo: 'حي/قسم المعادي (خارج نطاق دار السلام)' },
  { area: 'شرق المترو (أحمد زكي، 77، فايدة كامل، البساتين، منشية السادات، عزبة جبريل، العيسوية)', goesTo: 'حي/قسم البساتين (خارج النطاق)' },
  { area: 'شياخة أثر النبي', goesTo: 'حي مصر القديمة (خارج النطاق)' }
];

export const CONTACTS: AuthorityContact[] = [
  { id: 'elec', name: 'طوارئ الكهرباء', phone: '121', service: 'electricity', note: 'أعطال كهرباء/إنارة تغذية/خطر سلك مكشوف.', emergency: true },
  { id: 'water', name: 'شركة مياه الشرب', phone: '125', service: 'water_sewage', note: 'انقطاع مياه، ضعف مياه، كسر ماسورة.', emergency: true },
  { id: 'sewage', name: 'الصرف الصحي', phone: '175', service: 'water_sewage', note: 'طفح صرف، انسداد، بالوعة.', emergency: true },
  { id: 'gas', name: 'طوارئ الغاز الطبيعي', phone: '129', service: 'gas', note: 'لو شمّيت ريحة غاز: اقفل المحبس، افتح الشباك، ما تشعلش نار، واتصل فورًا.', emergency: true },
  { id: 'gas-bill', name: 'استعلام غاز (بتروتريد)', phone: '17169', service: 'gas', note: 'استعلام/فاتورة (غير طارئ).', emergency: false },
  { id: 'gas-egypt', name: 'غاز مصر', phone: '19220', service: 'gas', note: 'خدمة/استعلام. (فرع مصر حلوان/المعادي: 02-25195273 — اختر حسب فاتورة الجمهوري).', emergency: false },
  { id: 'gas-town', name: 'تاون جاس', phone: '19129', service: 'gas', note: 'خدمة/استعلام (غير طارئ). اختر حسب فاتورة الجمهوري.', emergency: false },
  { id: 'gov', name: 'منظومة الشكاوى الحكومية الموحدة', phone: '16528', service: 'gov', note: 'تصعيد بعد محاولة الجهة المختصة — قناة تصعيد حكومية موحدة (غير طارئ).', emergency: false },
  { id: 'ops', name: 'غرفة عمليات محافظة القاهرة', phone: '23912136', phones: ['23907141'], service: 'gov', note: 'متابعة محلية/تصعيد.', emergency: false },
  { id: 'district', name: 'رئاسة حي دار السلام (مكتب)', phone: '0225272350', service: 'roads_infra', note: '26 طريق مصر حلوان الزراعي — نظافة/إشغالات/رصف داخل القطاعات الأربعة.', emergency: false }
];

export const CATEGORIES = [
  { id: 'electricity' as const, label: 'كهرباء', hint: 'انقطاع، سلك مكشوف، عمود إنارة', icon: '⚡', color: '#b45309' },
  { id: 'water_sewage' as const, label: 'مياه وصرف', hint: 'مياه ضعيفة، طفح صرف، كسر ماسورة', icon: '💧', color: '#0369a1' },
  { id: 'gas' as const, label: 'غاز', hint: 'ريحة غاز، ضعف، مشكلة عداد', icon: '🔥', color: '#c2410c' },
  { id: 'roads_infra' as const, label: 'شارع وبنية تحتية', hint: 'حفرة، تراكم قمامة، إنارة شارع', icon: '🛣️', color: '#166534' }
];
