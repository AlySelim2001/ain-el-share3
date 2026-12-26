export type AppConfig = {
  supabaseUrl: string;
  supabaseAnonKey: string;
  mapsBaseUrl: string;
  demoMode: boolean;
};

const supabaseUrl = (import.meta.env.VITE_SUPABASE_URL || '').trim().replace(/\/+$/, '');
const supabaseAnonKey = (import.meta.env.VITE_SUPABASE_ANON_KEY || '').trim();
const mapsBucket = 'ain-el-share3-maps';
const explicitMapsBaseUrl = (import.meta.env.VITE_MAPS_BASE_URL || '').trim().replace(/\/+$/, '');
// Derive the public read URL from VITE_SUPABASE_URL when VITE_MAPS_BASE_URL is not set.
const derivedMapsBaseUrl = supabaseUrl
  ? `${supabaseUrl}/storage/v1/object/public/${mapsBucket}`
  : '';

export const config: AppConfig = {
  supabaseUrl,
  supabaseAnonKey,
  mapsBaseUrl: explicitMapsBaseUrl || derivedMapsBaseUrl,
  demoMode: !(supabaseUrl && supabaseAnonKey),
};
