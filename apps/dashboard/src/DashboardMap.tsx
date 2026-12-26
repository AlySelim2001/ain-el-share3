import { useEffect, useMemo, useRef, useState } from 'react';
import * as maplibregl from 'maplibre-gl';
import 'maplibre-gl/dist/maplibre-gl.css';
import { MAP_CENTER, MAP_ZOOM, OSM_ATTRIBUTION, OSM_TILES, SECTOR_GEOMETRIES } from './geo';

export type MapPoint = {
  id: string;
  sectorId: string;
  label: string;
  priority: 'urgent' | 'medium' | 'low';
  stress: number;
  reports: number;
};

type Props = {
  points: MapPoint[];
  sourceLabel: string;
};

const EMPTY_FC = { type: 'FeatureCollection' as const, features: [] as any[] };

function colorFor(priority: MapPoint['priority']): string {
  if (priority === 'urgent') return '#dc2626';
  if (priority === 'medium') return '#d97706';
  return '#16a34a';
}

function radiusFor(stress: number, reports: number): number {
  const base = 10 + Math.min(30, Math.max(0, stress) * 0.35);
  const bump = Math.min(18, Math.sqrt(Math.max(1, reports)) * 2.2);
  return base + bump;
}

/** Spread multiple points within the same sector into a small deterministic ring so circles don't fully overlap. */
function offsetForIndex(index: number, total: number): [number, number] {
  if (total <= 1) return [0, 0];
  const angle = (index / total) * Math.PI * 2;
  const r = 0.0065; // ~700m visual separation, display-only
  return [Math.cos(angle) * r, Math.sin(angle) * r * 0.85];
}

export default function DashboardMap({ points, sourceLabel }: Props) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<maplibregl.Map | null>(null);
  const [ready, setReady] = useState(false);
  const [exporting, setExporting] = useState(false);
  const [exportNote, setExportNote] = useState('');

  const pointsGeoJson = useMemo(() => {
    const bySector = new Map<string, MapPoint[]>();
    for (const p of points) {
      const arr = bySector.get(p.sectorId) || [];
      arr.push(p);
      bySector.set(p.sectorId, arr);
    }
    const features: any[] = [];
    for (const [sectorId, items] of bySector) {
      const sector = SECTOR_GEOMETRIES.find((s) => s.id === sectorId);
      const center = sector?.labelAt || MAP_CENTER;
      items.forEach((p, i) => {
        const [dx, dy] = offsetForIndex(i, items.length);
        features.push({
          type: 'Feature',
          properties: {
            id: p.id,
            label: p.label,
            sector: sector?.shortName || sectorId,
            priority: p.priority,
            priorityLabel: p.priority === 'urgent' ? 'عاجل' : p.priority === 'medium' ? 'متوسط' : 'منخفض',
            stress: p.stress,
            reports: p.reports,
            color: colorFor(p.priority),
            radius: radiusFor(p.stress, p.reports)
          },
          geometry: { type: 'Point', coordinates: [center[0] + dx, center[1] + dy] }
        });
      });
    }
    return { type: 'FeatureCollection' as const, features };
  }, [points]);

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;
    const map = new maplibregl.Map({
      container: containerRef.current,
      style: {
        version: 8,
        sources: {},
        layers: [{ id: 'bg', type: 'background', paint: { 'background-color': '#e8e5dc' } }]
      },
      center: MAP_CENTER,
      zoom: MAP_ZOOM,
      attributionControl: { compact: false },
      // MapLibre GL v6 context attribute required for canvas.toDataURL/toBlob PNG export.
      canvasContextAttributes: { preserveDrawingBuffer: true }
    });
    mapRef.current = map;

    map.on('load', () => {
      map.addSource('osm', {
        type: 'raster',
        tiles: OSM_TILES,
        tileSize: 256,
        attribution: OSM_ATTRIBUTION
      });
      map.addLayer({ id: 'osm-tiles', type: 'raster', source: 'osm' });

      map.addSource('sectors', {
        type: 'geojson',
        data: {
          type: 'FeatureCollection',
          features: SECTOR_GEOMETRIES.map((s) => ({
            type: 'Feature',
            properties: { id: s.id, name: s.shortName, color: s.color },
            geometry: { type: 'Polygon', coordinates: [s.coordinates] }
          }))
        }
      });
      map.addLayer({
        id: 'sector-fill',
        type: 'fill',
        source: 'sectors',
        paint: { 'fill-color': ['get', 'color'], 'fill-opacity': 0.10 }
      });
      map.addLayer({
        id: 'sector-line',
        type: 'line',
        source: 'sectors',
        paint: { 'line-color': ['get', 'color'], 'line-width': 2.5, 'line-dasharray': [2, 1] }
      });

      // DOM labels (no glyph/font dependency under CSP)
      for (const s of SECTOR_GEOMETRIES) {
        const el = document.createElement('div');
        el.className = 'map-sector-label';
        el.textContent = s.shortName;
        el.style.borderColor = s.color;
        new maplibregl.Marker({ element: el, anchor: 'center' }).setLngLat(s.labelAt).addTo(map);
      }

      map.addSource('priority-points', { type: 'geojson', data: EMPTY_FC });
      map.addLayer({
        id: 'priority-circles',
        type: 'circle',
        source: 'priority-points',
        paint: {
          'circle-color': ['get', 'color'],
          'circle-opacity': 0.35,
          'circle-stroke-color': ['get', 'color'],
          'circle-stroke-width': 2,
          'circle-radius': ['get', 'radius']
        }
      });
      map.addLayer({
        id: 'priority-circles-inner',
        type: 'circle',
        source: 'priority-points',
        paint: {
          'circle-color': ['get', 'color'],
          'circle-opacity': 0.75,
          'circle-radius': 5
        }
      });

      map.on('click', 'priority-circles', (e: any) => {
        const f = e.features?.[0];
        if (!f) return;
        const p = f.properties || {};
        // Build popup DOM with textContent only (CSP-safe, no HTML injection from data).
        const box = document.createElement('div');
        box.dir = 'rtl';
        box.style.cssText = 'font-family:Tahoma,Arial,sans-serif;font-size:12px;line-height:1.6';
        const title = document.createElement('strong');
        title.textContent = String(p.label || '');
        box.appendChild(title);
        for (const line of [
          `القطاع: ${String(p.sector || '')}`,
          `الأولوية: ${String(p.priorityLabel || '')}`,
          `CSSI/العبء: ${String(p.stress ?? '')}`,
          `بلاغات مجمّعة: ${String(p.reports ?? '')}`
        ]) {
          const row = document.createElement('div');
          row.textContent = line;
          box.appendChild(row);
        }
        new maplibregl.Popup({ closeButton: true, maxWidth: '260px' })
          .setLngLat((f.geometry as any).coordinates)
          .setDOMContent(box)
          .addTo(map);
      });
      map.on('mouseenter', 'priority-circles', () => { map.getCanvas().style.cursor = 'pointer'; });
      map.on('mouseleave', 'priority-circles', () => { map.getCanvas().style.cursor = ''; });

      setReady(true);
    });

    return () => {
      map.remove();
      mapRef.current = null;
      setReady(false);
    };
  }, []);

  useEffect(() => {
    const map = mapRef.current;
    if (!ready || !map) return;
    const src = map.getSource('priority-points') as maplibregl.GeoJSONSource | undefined;
    src?.setData(pointsGeoJson as any);
  }, [ready, pointsGeoJson]);

  async function exportPng() {
    const map = mapRef.current;
    if (!map) return;
    setExporting(true);
    setExportNote('');
    try {
      // Ensure the latest frame is rendered before reading the WebGL buffer.
      map.triggerRepaint();
      await new Promise<void>((resolve) => {
        map.once('idle', () => resolve());
        // Fallback in case idle doesn't fire promptly.
        window.setTimeout(() => resolve(), 700);
      });
      const canvas = map.getCanvas();
      const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/png'));
      if (!blob) throw new Error('تعذر إنشاء الصورة');
      const a = document.createElement('a');
      const stamp = new Date().toISOString().slice(0, 10);
      a.href = URL.createObjectURL(blob);
      a.download = `dar-el-salam-map-${stamp}.png`;
      a.click();
      URL.revokeObjectURL(a.href);
      setExportNote('تم تنزيل لقطة الخريطة (PNG).');
    } catch {
      // Last-resort fallback: open the data URL in a new tab so the user can save it manually.
      try {
        const dataUrl = mapRef.current?.getCanvas().toDataURL('image/png');
        if (dataUrl) {
          const w = window.open(dataUrl, '_blank');
          if (!w) setExportNote('تعذر تنزيل الملف تلقائيًا؛ اسمح بالنوافذ المنبثقة أو جرّب مرة أخرى.');
          else setExportNote('فُتحت اللقطة في تبويب جديد — احفظها يدويًا.');
        } else {
          setExportNote('تعذر تصدير لقطة الخريطة على هذا المتصفح.');
        }
      } catch {
        setExportNote('تعذر تصدير لقطة الخريطة. جرّب الطباعة/التقاط شاشة.');
      }
    } finally {
      setExporting(false);
    }
  }

  return (
    <div className="map-shell">
      <div className="map-toolbar no-print">
        <div className="legend" aria-label="مفتاح ألوان الأولوية">
          <span><span className="dot urgent" />عاجل: أحمر</span>
          <span><span className="dot medium" />متوسط: كهرماني</span>
          <span><span className="dot low" />منخفض: أخضر</span>
        </div>
        <div style={{ display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
          <button type="button" className="btn" onClick={() => void exportPng()} disabled={!ready || exporting}
            aria-label="تصدير لقطة الخريطة للتقرير الأسبوعي">
            {exporting ? 'جارٍ التصدير…' : '📷 تصدير لقطة الخريطة للتقرير الأسبوعي (PNG)'}
          </button>
        </div>
      </div>
      <div className="map-frame" style={{ height: 440 }} aria-label="خريطة أولويات دار السلام">
        <div ref={containerRef} className="map-canvas" />
      </div>
      <div className="map-status-row">
        <span className="muted small">مصدر الطبقة: {sourceLabel} · التجميع على مستوى القطاع/المجموعة (بدون نقاط فردية). الخريطة مقفلة على حدود دار السلام السكنية.</span>
        {exportNote && <span className="muted small" role="status">{exportNote}</span>}
      </div>
    </div>
  );
}
