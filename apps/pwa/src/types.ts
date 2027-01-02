export type ServiceCategory =
  "electricity" | "water_sewage" | "gas" | "roads_infra";
export type ViewMode = "standard" | "simple" | "high-contrast" | "large-text";
export type AppView =
  "home" | "report" | "emergency" | "directory" | "map" | "status" | "local";

export interface ReportDraft {
  id?: string;
  category: ServiceCategory | null;
  description: string;
  voiceNoteName?: string;
  imageDataUrl?: string;
  imageName?: string;
  imagePHash?: string;
  sectorId: string;
  locationMode: "gps" | "manual";
  lat?: number;
  lng?: number;
  landmark: string;
  createdAt?: string;
}

/**
 * Offline Outbox lifecycle (offline-outbox-qa skill):
 * queued -> syncing -> synced
 *              \----> failed_retryable (auto-retries with exponential backoff;
 *                                 409/unique-violation conflicts resolve as synced)
 */
export type OutboxStatus = "queued" | "syncing" | "synced" | "failed_retryable";

export type SyncFailureKind = "retryable" | "fatal" | "conflict";

export interface OutboxReport extends ReportDraft {
  id: string; // client-generated UUIDv7 (idempotent server key)
  createdAt: string;
  status: OutboxStatus;
  exifStripped: boolean;
  /** Number of failed sync attempts (drives exponential backoff). */
  syncAttempts?: number;
  /** ISO timestamp after which the next automatic retry is allowed. */
  nextRetryAt?: string;
  /** Machine-readable failure classification (retryable/fatal/conflict). */
  failureKind?: SyncFailureKind;
  /** Human-readable Arabic error surfaced in the UI. */
  syncError?: string;
  /** Technical detail for the last sync attempt (never shown raw to users). */
  lastError?: string;
}

export interface AuthorityContact {
  id: string;
  name: string;
  phone: string;
  phones?: string[];
  service: ServiceCategory | "all" | "gov";
  note: string;
  emergency?: boolean;
}
