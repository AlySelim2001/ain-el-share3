import { config } from './config';

export type MapsManifest = {
  district?: string;
  generated_at?: string;
  k_anonymity?: number;
  h3_resolution?: number;
  files?: Record<string, string>;
};

/** Public read URL for an aggregated map asset inside ain-el-share3-maps. */
export function mapsAssetUrl(fileName: string): string | null {
  if (!config.mapsBaseUrl) return null;
  return `${config.mapsBaseUrl}/${fileName.replace(/^\/+/, '')}`;
}

/** Graceful fallback: never throws; returns null when maps are unavailable. */
export async function fetchMapsManifest(timeoutMs = 4000): Promise<MapsManifest | null> {
  const url = mapsAssetUrl('dar-el-salam/latest/manifest.json');
  if (!url) return null;
  const controller = new AbortController();
  const timer = window.setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(url, { signal: controller.signal, cache: 'no-cache' });
    if (!res.ok) return null;
    const data: unknown = await res.json();
    if (!data || typeof data !== 'object') return null;
    return data as MapsManifest;
  } catch {
    return null;
  } finally {
    window.clearTimeout(timer);
  }
}
