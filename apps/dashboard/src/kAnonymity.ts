// K-anonymity minimum threshold for aggregated dashboard display and CSV exports.
// MVP baseline (WCAD-0001 / ADR-0001) mandates k >= 3; the roadmap expansion target
// in ADR-0001 is k >= 5. Keep as a named constant so 3 -> 5 migrates atomically.
export const MIN_K_ANONYMITY = 3;

/**
 * Production k-anonymity guard shared by dashboard exportCsv.
 * Returns only rows whose aggregated report count meets [minK] (default MIN_K_ANONYMITY).
 */
export function applyKAnonymity<T extends { reports: number }>(
  rows: readonly T[],
  minK: number = MIN_K_ANONYMITY,
): T[] {
  return rows.filter((r) => r.reports >= minK);
}
