// Approximate reference geometry for Dar El Salam, Cairo (display & boundary guidance only).
// NOT a cadastral/legal boundary: official district verification remains with the authorities.
export type LngLat = [number, number];

export type SectorGeometry = {
  id: string;
  name: string;
  shortName: string;
  color: string;
  coordinates: LngLat[]; // closed ring [lng, lat]
  labelAt: LngLat;
};

export const MAP_CENTER: LngLat = [31.2372, 29.9873];
export const MAP_ZOOM = 14;
export const OSM_TILES = ['https://tile.openstreetmap.org/{z}/{x}/{y}.png'];
export const OSM_ATTRIBUTION = '© OpenStreetMap contributors';

export const SECTOR_GEOMETRIES: SectorGeometry[] = [
  {
    id: 'malaa_north',
    name: 'الملاءة شمال شارع الفيوم',
    shortName: 'الملاءة شمال الفيوم',
    color: '#0f766e',
    coordinates: [
      [31.2245, 29.9968], [31.2740, 29.9970], [31.2742, 30.0085],
      [31.2248, 30.0080], [31.2245, 29.9968]
    ],
    labelAt: [31.2490, 30.0026]
  },
  {
    id: 'malaa_south',
    name: 'الملاءة جنوب شارع الفيوم',
    shortName: 'الملاءة جنوب الفيوم',
    color: '#0369a1',
    coordinates: [
      [31.2245, 29.9845], [31.2555, 29.9848], [31.2555, 29.9968],
      [31.2245, 29.9968], [31.2245, 29.9845]
    ],
    labelAt: [31.2395, 29.9906]
  },
  {
    id: 'geziret_dar_el_salam',
    name: 'جزيرة دار السلام (من مصر حلوان الزراعي حتى شارع الفتح)',
    shortName: 'جزيرة دار السلام',
    color: '#7c3aed',
    coordinates: [
      [31.2248, 29.9760], [31.2555, 29.9762], [31.2555, 29.9848],
      [31.2248, 29.9845], [31.2248, 29.9760]
    ],
    labelAt: [31.2390, 29.9803]
  },
  {
    id: 'hadayek_el_maadi_dar_el_salam',
    name: 'حدائق المعادي — التابع لدار السلام فقط (شمال شارع 164 وغرب المترو)',
    shortName: 'حدائق المعادي (دار السلام)',
    color: '#b45309',
    coordinates: [
      [31.2555, 29.9690], [31.2740, 29.9690], [31.2740, 29.9968],
      [31.2555, 29.9968], [31.2555, 29.9690]
    ],
    labelAt: [31.2648, 29.9828]
  }
];

export const MAIN_AXES: { name: string; coordinates: LngLat[] }[] = [
  { name: 'كورنيش النيل', coordinates: [[31.2242, 29.9680], [31.2240, 29.9870], [31.2246, 30.0090]] },
  { name: 'الطريق البطيء', coordinates: [[31.2352, 29.9680], [31.2358, 29.9873], [31.2365, 30.0090]] },
  { name: 'الطريق الدائري', coordinates: [[31.2785, 29.9660], [31.2792, 29.9873], [31.2800, 30.0090]] },
  { name: 'طريق مصر حلوان الزراعي', coordinates: [[31.2553, 30.0090], [31.2556, 29.9873], [31.2559, 29.9680]] },
  { name: 'طريق الفيوم', coordinates: [[31.2235, 29.9968], [31.2480, 29.9971], [31.2745, 29.9976]] }
];

export const SECTOR_BY_ID: Record<string, SectorGeometry> = Object.fromEntries(
  SECTOR_GEOMETRIES.map((s) => [s.id, s])
);

/** Outer residential boundary of Dar El Salam (union of the 4 sectors). Approximate, for display/geofencing only. */
export const DAR_EL_SALAM_BOUNDARY: LngLat[] = [
  [31.2245, 29.9760], // bottom-left (sector 3 SW)
  [31.2555, 29.9760], // east to sector 4 junction
  [31.2555, 29.9690], // south along sector 4 west edge
  [31.2742, 29.9690], // sector 4 SE
  [31.2742, 30.0085], // NE corner
  [31.2245, 30.0085], // NW corner
  [31.2245, 29.9760]  // close
];

/** Tight bounding box for the residential boundary, with a very small edge padding for UX. */
export const DAR_EL_SALAM_MAX_BOUNDS: [[number, number], [number, number]] = [
  [31.2215, 29.9660], // SW (lng, lat) padded
  [31.2772, 30.0115]  // NE padded
];

/** Bounds used by fitBounds to re-center on Dar El Salam. */
export const DAR_EL_SALAM_FIT_BOUNDS: [[number, number], [number, number]] = [
  [31.2245, 29.9690],
  [31.2742, 30.0085]
];

export const MIN_ZOOM = 13.5;
export const MAX_ZOOM = 19;

export function pointInRing(lng: number, lat: number, ring: LngLat[]): boolean {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [xi, yi] = ring[i];
    const [xj, yj] = ring[j];
    const intersect = (yi > lat) !== (yj > lat) &&
      lng < ((xj - xi) * (lat - yi)) / (yj - yi) + xi;
    if (intersect) inside = !inside;
  }
  return inside;
}

export type BoundaryCheck = {
  inScope: boolean;
  sectorId: string | null;
  sectorName: string | null;
  message: string;
  warning: string | null;
};

/** Checks whether a picked coordinate falls in the 4 Dar El Salam sectors or a neighboring district. */
export function classifyBoundary(lng: number, lat: number): BoundaryCheck {
  const hit = SECTOR_GEOMETRIES.find((s) => pointInRing(lng, lat, s.coordinates));
  if (hit) {
    return {
      inScope: true,
      sectorId: hit.id,
      sectorName: hit.shortName,
      message: `داخل نطاق دار السلام التقريبي: ${hit.shortName}. تأكد من القطاع الفعلي قبل الإرسال.`,
      warning: null
    };
  }
  let warning = 'الموقع خارج القطاعات الأربعة التابعة لدار السلام؛ يرجى اختيار قطاع داخل النطاق أو الاتصال بالجهة المختصة.';
  if (lng > 31.2745) {
    warning = 'تنبيه حدودي: شرق خط مترو حلوان (أحمد زكي / 77 / فايدة كامل / البساتين) يتبع حي البساتين وليس دار السلام.';
  } else if (lat < 29.9690) {
    warning = 'تنبيه حدودي: جنوب شارع 164 / سور مترو حلوان يتبع حي المعادي وليس دار السلام.';
  } else if (lat < 29.9760 && lng < 31.2400) {
    warning = 'تنبيه حدودي: شياخة أثر النبي قد تتبع حي مصر القديمة. تحقق من العنوان قبل الإرسال.';
  } else if (lng < 31.2230 || lat > 30.0090) {
    warning = 'تنبيه حدودي: النقطة خارج النطاق الجغرافي التقريبي لحي دار السلام.';
  }
  return {
    inScope: false,
    sectorId: null,
    sectorName: null,
    message: 'موقع خارج نطاق الخدمة التقريبي لدار السلام.',
    warning
  };
}
