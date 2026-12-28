import { useEffect, useRef, useState } from 'react';
import * as maplibregl from 'maplibre-gl';
import 'maplibre-gl/dist/maplibre-gl.css';
import { config } from './config';
// PMTiles config: prefer VITE_PMTILES_URL env, fall back to default Supabase path
const PMTILES_URL = import.meta.env.VITE_PMTILES_URL || `${config.mapsBaseUrl}/dar-el-salam/latest`;
import {
  classifyBoundary,
  clampToDarElSalam,
  DAR_EL_SALAM_BOUNDARY,
  DAR_EL_SALAM_FIT_BOUNDS,
  DAR_EL_SALAM_MAX_BOUNDS,
  MAIN_AXES,
  MAP_CENTER,
  MAP_ZOOM,
  MAX_ZOOM,
  MIN_ZOOM,
  OSM_ATTRIBUTION,
  OSM_TILES,
  pointInDarElSalam,
  SECTOR_GEOMETRIES,
  type BoundaryCheck
} from './geo';

type Props = {
  picked?: { lat: number; lng: number } | null;
  onPick?: (loc: { lat: number; lng: number; boundary: BoundaryCheck }) => void;
  onGpsMessage?: (message: string) => void;
  showLayers?: boolean;
  height?: number;
};

const EMPTY_FC = { type: 'FeatureCollection' as const, features: [] };

export default function DarElSalamMap({
  picked,
  onPick,
  onGpsMessage,
  showLayers = true,
  height = 440
}: Props) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<maplibregl.Map | null>(null);
  const markerRef = useRef<maplibregl.Marker | null>(null);
  const labelMarkersRef = useRef<maplibregl.Marker[]>([]);
  const onPickRef = useRef(onPick);
  onPickRef.current = onPick;

  const [ready, setReady] = useState(false);
  const [is3D, setIs3D] = useState(false);
  const [showSectors, setShowSectors] = useState(true);
  const [showAxes, setShowAxes] = useState(true);
  const [showAggregates, setShowAggregates] = useState(true);
  const [aggregatesStatus, setAggregatesStatus] = useState<'loading' | 'live' | 'fallback'>('loading');
  const [boundary, setBoundary] = useState<BoundaryCheck | null>(null);

  function emitPick(lat: number, lng: number) {
    const rawCheck = classifyBoundary(lng, lat);
    let finalLat = lat;
    let finalLng = lng;
    let check = rawCheck;

    if (!pointInDarElSalam(lng, lat)) {
      const [clampedLng, clampedLat] = clampToDarElSalam(lng, lat);
      finalLat = Number(clampedLat.toFixed(5));
      finalLng = Number(clampedLng.toFixed(5));
      markerRef.current?.setLngLat([finalLng, finalLat]);
      // Keep the out-of-scope warning, but point at the nearest in-bounds location.
      check = {
        ...rawCheck,
        warning: (rawCheck.warning || 'الموقع خارج حدود دار السلام.') +
          ' تم إرجاع الدبوس إلى أقرب نقطة داخل حدود دار السلام السكنية.'
      };
      onGpsMessage?.(check.warning || check.message);
    } else {
      setBoundary(check);
    }

    setBoundary(check);
    onPickRef.current?.({ lat: finalLat, lng: finalLng, boundary: classifyBoundary(finalLng, finalLat) });
  }

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;

    const map = new maplibregl.Map({
      container: containerRef.current,
      style: {
        version: 8,
        sources: {},
        layers: [
          { id: 'background', type: 'background', paint: { 'background-color': '#aeb7b0' } }
        ]
      },
      center: MAP_CENTER,
      zoom: MAP_ZOOM,
      minZoom: MIN_ZOOM,
      maxZoom: MAX_ZOOM,
      maxBounds: DAR_EL_SALAM_MAX_BOUNDS,
      attributionControl: { compact: false }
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
        paint: { 'fill-color': ['get', 'color'], 'fill-opacity': 0.18 }
      });
      map.addLayer({
        id: 'sector-line',
        type: 'line',
        source: 'sectors',
        paint: { 'line-color': ['get', 'color'], 'line-width': 3, 'line-dasharray': [2, 1] }
      });

      map.addSource('axes', {
        type: 'geojson',
        data: {
          type: 'FeatureCollection',
          features: MAIN_AXES.map((a, i) => ({
            type: 'Feature',
            properties: { name: a.name, index: i },
            geometry: { type: 'LineString', coordinates: a.coordinates }
          }))
        }
      });
      map.addLayer({
        id: 'axes-line',
        type: 'line',
        source: 'axes',
        paint: { 'line-color': '#1d4ed8', 'line-width': 3, 'line-opacity': 0.85 }
      });

      map.addSource('aggregates', { type: 'geojson', data: EMPTY_FC });
      map.addLayer({
        id: 'aggregates-fill',
        type: 'fill',
        source: 'aggregates',
        paint: { 'fill-color': '#dc2626', 'fill-opacity': 0.28 }
      });
      map.addLayer({
        id: 'aggregates-line',
        type: 'line',
        source: 'aggregates',
        paint: { 'line-color': '#dc2626', 'line-width': 2 }
      });

      // Inverted mask: dim everything outside Dar El Salam residential boundary.
      const worldRing: [number, number][] = [
        [-180, -85], [180, -85], [180, 85], [-180, 85], [-180, -85]
      ];
      map.addSource('outside-mask', {
        type: 'geojson',
        data: {
          type: 'Feature',
          properties: {},
          geometry: {
            type: 'Polygon',
            coordinates: [worldRing, DAR_EL_SALAM_BOUNDARY as [number, number][]]
          }
        } as any
      });
      map.addLayer({
        id: 'outside-mask-fill',
        type: 'fill',
        source: 'outside-mask',
        paint: { 'fill-color': '#1f2937', 'fill-opacity': 0.45 }
      });
      map.addLayer({
        id: 'dar-el-salam-boundary-line',
        type: 'line',
        source: 'outside-mask',
        paint: { 'line-color': '#0f766e', 'line-width': 4, 'line-opacity': 0.95 }
      });

      // DOM markers avoid external font/glyph endpoints under strict CSP.
      const labels: maplibregl.Marker[] = [];
      for (const s of SECTOR_GEOMETRIES) {
        const el = document.createElement('div');
        el.className = 'map-sector-label';
        el.textContent = s.shortName;
        el.style.borderColor = s.color;
        labels.push(new maplibregl.Marker({ element: el, anchor: 'center' }).setLngLat(s.labelAt).addTo(map));
      }
      labelMarkersRef.current = labels;

      const initial = picked && pointInDarElSalam(picked.lng, picked.lat)
        ? [picked.lng, picked.lat] as [number, number]
        : MAP_CENTER;
      const marker = new maplibregl.Marker({ draggable: true, color: '#b91c1c' })
        .setLngLat(initial)
        .addTo(map);
      markerRef.current = marker;
      marker.on('dragend', () => {
        const { lng, lat } = marker.getLngLat();
        emitPick(lat, lng);
      });
      map.on('click', (e: maplibregl.MapMouseEvent) => {
        marker.setLngLat(e.lngLat);
        emitPick(e.lngLat.lat, e.lngLat.lng);
      });

      // Keep view anchored to Dar El Salam on load.
      map.fitBounds(DAR_EL_SALAM_FIT_BOUNDS, { padding: 20, duration: 0, maxZoom: 15 });

      setReady(true);
      void loadAggregates();
    });

    map.on('error', () => {
      // Tile/network errors are surfaced via the explicit fallback notice, not thrown.
    });

    return () => {
      labelMarkersRef.current = [];
      markerRef.current = null;
      map.remove();
      mapRef.current = null;
      setReady(false);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  async function loadAggregates() {
    const base = PMTILES_URL;
    if (!base) {
      setAggregatesStatus('fallback');
      return;
    }
    try {
      // Try loading from PMTiles manifest first
      const manifestRes = await fetch(`${base}/manifest.json`, { cache: 'no-cache' });
      if (!manifestRes.ok) throw new Error('pmtiles manifest unavailable');
      const manifest = (await manifestRes.json()) as { files?: { geojson?: string } };
      const geoName = manifest?.files?.geojson || 'dar_el_salam_h3_aggregates.geojson';
      const geoRes = await fetch(`${base}/${geoName}`, { cache: 'no-cache' });
      if (!geoRes.ok) throw new Error('geojson unavailable');
      const geojson = await geoRes.json();
      const source = mapRef.current?.getSource('aggregates') as maplibregl.GeoJSONSource | undefined;
      source?.setData(geojson);
      setAggregatesStatus('live');
    } catch {
      // Fallback: try direct Supabase GeoJSON loading (original behavior)
      try {
        const baseSupa = config.mapsBaseUrl;
        if (!baseSupa) throw new Error('no supabase url');
        const latest = `${baseSupa}/dar-el-salam/latest`;
        const manifestRes = await fetch(`${latest}/manifest.json`, { cache: 'no-cache' });
        if (!manifestRes.ok) throw new Error('manifest unavailable');
        const manifest = (await manifestRes.json()) as { files?: { geojson?: string } };
        const geoName = manifest?.files?.geojson || 'dar_el_salam_h3_aggregates.geojson';
        const geoRes = await fetch(`${latest}/${geoName}`, { cache: 'no-cache' });
        if (!geoRes.ok) throw new Error('geojson unavailable');
        const geojson = await geoRes.json();
        const source = mapRef.current?.getSource('aggregates') as maplibregl.GeoJSONSource | undefined;
        source?.setData(geojson);
        setAggregatesStatus('live');
      } catch {
        setAggregatesStatus('fallback');
      }
    }
  }

  useEffect(() => {
    if (!ready || !picked || !markerRef.current) return;
    const cur = markerRef.current.getLngLat();
    if (Math.abs(cur.lat - picked.lat) > 1e-6 || Math.abs(cur.lng - picked.lng) > 1e-6) {
      markerRef.current.setLngLat([picked.lng, picked.lat]);
      setBoundary(classifyBoundary(picked.lng, picked.lat));
    }
  }, [picked, ready]);

  useEffect(() => {
    const map = mapRef.current;
    if (!ready || !map) return;
    map.setLayoutProperty('sector-fill', 'visibility', showSectors ? 'visible' : 'none');
    map.setLayoutProperty('sector-line', 'visibility', showSectors ? 'visible' : 'none');
    map.setLayoutProperty('axes-line', 'visibility', showAxes ? 'visible' : 'none');
    map.setLayoutProperty('aggregates-fill', 'visibility', showAggregates ? 'visible' : 'none');
    map.setLayoutProperty('aggregates-line', 'visibility', showAggregates ? 'visible' : 'none');
    labelMarkersRef.current.forEach((m) => {
      m.getElement().style.display = showSectors ? '' : 'none';
    });
  }, [ready, showSectors, showAxes, showAggregates]);

  function toggle3D() {
    const next = !is3D;
    setIs3D(next);
    const reduced = typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    mapRef.current?.easeTo({
      pitch: next ? 52 : 0,
      bearing: next ? -18 : 0,
      duration: reduced ? 0 : 450,
    });
  }

  function recenter() {
    mapRef.current?.fitBounds(DAR_EL_SALAM_FIT_BOUNDS, { padding: 24, duration: 500, maxZoom: 15 });
  }

  function locateMe() {
    if (!navigator.onLine) {
      onGpsMessage?.('أنت أوفلاين حاليًا؛ لا يمكن تحديد موقع GPS. اسحب الدبوس على الخريطة أو اختر القطاع يدويًا.');
      return;
    }
    if (!navigator.geolocation) {
      onGpsMessage?.('هذا الجهاز لا يدعم تحديد الموقع. اسحب الدبوس على الخريطة أو اختر القطاع يدويًا.');
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const lat = Number(pos.coords.latitude.toFixed(5));
        const lng = Number(pos.coords.longitude.toFixed(5));
        const inside = pointInDarElSalam(lng, lat);
        const [finalLng, finalLat] = inside ? [lng, lat] : clampToDarElSalam(lng, lat);
        markerRef.current?.setLngLat([finalLng, finalLat]);
        mapRef.current?.flyTo({ center: [finalLng, finalLat], zoom: 15 });
        emitPick(finalLat, finalLng);
        if (inside) {
          onGpsMessage?.(`تم تحديد موقعك داخل دار السلام (${finalLat}, ${finalLng}). راجع القطاع قبل الإرسال.`);
        } else {
          // emitPick already shows the boundary warning; keep it explicit.
          onGpsMessage?.(classifyBoundary(lng, lat).warning || 'موقعك خارج حدود دار السلام. تم إرجاع الدبوس لأقرب نقطة داخل الحي.');
        }
      },
      (err) => {
        const msg = err.code === err.PERMISSION_DENIED
          ? 'رُفض إذن الموقع من المتصفح. اسمح بالموقع للصفحة أو اسحب الدبوس يدويًا على الخريطة.'
          : err.code === err.TIMEOUT
            ? 'انتهت مهلة تحديد الموقع. حاول مرة أخرى أو اختر الموقع بالدبوس على الخريطة.'
            : 'تعذر تحديد الموقع الآن. اختر القطاع والموقع يدويًا على الخريطة.';
        onGpsMessage?.(msg);
      },
      { enableHighAccuracy: true, timeout: 10000, maximumAge: 60000 }
    );
  }

  return (
    <div className="map-shell">
      {showLayers && (
        <div className="map-controls" role="group" aria-label="طبقات الخريطة وأدوات الموقع">
          <button type="button" className={`chip ${is3D ? 'active' : ''}`} aria-pressed={is3D} onClick={toggle3D} aria-label="\u062a\u0628\u062f\u064a\u0644 \u0627\u0644\u0639\u0631\u0636 \u062b\u0644\u0627\u062b\u064a \u0627\u0644\u0623\u0628\u0639\u0627\u062f">{is3D ? '2D \u0645\u0633\u0637\u0651\u062d' : '3D \u0645\u0646\u0638\u0648\u0631'}</button>
          <button type="button" className="chip" onClick={recenter} aria-label="إعادة التمركز على دار السلام">⤢ إعادة التمركز على دار السلام</button>
          <button type="button" className={`chip ${showSectors ? 'active' : ''}`} aria-pressed={showSectors}
            onClick={() => setShowSectors((v) => !v)}>القطاعات الأربعة</button>
          <button type="button" className={`chip ${showAxes ? 'active' : ''}`} aria-pressed={showAxes}
            onClick={() => setShowAxes((v) => !v)}>المحاور الخمسة</button>
          <button type="button" className={`chip ${showAggregates ? 'active' : ''}`} aria-pressed={showAggregates}
            onClick={() => setShowAggregates((v) => !v)}>النقاط المجمّعة</button>
          <button type="button" className="btn btn-secondary" onClick={locateMe}>📍 موقعي الحالي (GPS)</button>
        </div>
      )}
      <div className="map-frame" style={{ height }}>
        <div ref={containerRef} className="map-canvas" role="application" aria-label="خريطة تفاعلية لحي دار السلام — انقر أو اسحب الدبوس لتحديد الموقع" />
      </div>
      <div className="map-status-row">
        <span className={`map-pill ${aggregatesStatus === 'live' ? 'live' : 'fallback'}`}>
          {aggregatesStatus === 'loading' && 'جارٍ تحميل الخريطة المجمّعة الحية...'}
          {aggregatesStatus === 'live' && 'نقاط مجمّعة حية من Supabase Storage (k ≥ 3)'}
          {aggregatesStatus === 'fallback' && 'أوفلاين / تعذر التحميل: القطاعات والمحاور تعمل محليًا (Fallback)'}
        </span>
        <span className="map-attribution">{OSM_ATTRIBUTION} · حدود تقريبية للعرض</span>
      </div>
      {boundary && (
        <div className={`boundary-result ${boundary.inScope ? 'ok' : 'warn'}`} role="status">
          {boundary.inScope ? '✅ ' : '⚠️ '}
          {boundary.warning || boundary.message}
          {boundary.inScope && (
            <span className="muted small"> · الإحداثيات: {picked?.lat ?? '—'}, {picked?.lng ?? '—'}</span>
          )}
        </div>
      )}
    </div>
  );
}
