export type AppConfig = {
  supabaseUrl: string;
  supabaseAnonKey: string;
  r2PublicBaseUrl: string;
  demoMode: boolean;
};

const supabaseUrl = (import.meta.env.VITE_SUPABASE_URL || '').trim();
const supabaseAnonKey = (import.meta.env.VITE_SUPABASE_ANON_KEY || '').trim();
const r2PublicBaseUrl = (import.meta.env.VITE_R2_PUBLIC_BASE_URL || '').trim().replace(/\/$/, '');

export const config: AppConfig = {
  supabaseUrl,
  supabaseAnonKey,
  r2PublicBaseUrl,
  demoMode: !(supabaseUrl && supabaseAnonKey),
};
