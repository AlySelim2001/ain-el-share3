export type ServiceCategory = 'electricity' | 'water_sewage' | 'gas' | 'roads_infra';
export type ViewMode = 'standard' | 'simple' | 'high-contrast' | 'large-text';
export type AppView = 'home' | 'report' | 'emergency' | 'directory' | 'map' | 'status';

export interface ReportDraft {
  id?: string;
  category: ServiceCategory | null;
  description: string;
  voiceNoteName?: string;
  imageDataUrl?: string;
  imageName?: string;
  imagePHash?: string;
  sectorId: string;
  locationMode: 'gps' | 'manual';
  lat?: number;
  lng?: number;
  landmark: string;
  createdAt?: string;
  status?: 'pending' | 'sending' | 'synced' | 'failed';
}

export interface OutboxReport extends ReportDraft {
  id: string;
  createdAt: string;
  status: 'pending' | 'sending' | 'synced' | 'failed';
  exifStripped: boolean;
  syncError?: string;
}

export interface AuthorityContact {
  id: string;
  name: string;
  phone: string;
  phones?: string[];
  service: ServiceCategory | 'all' | 'gov';
  note: string;
  emergency?: boolean;
}
