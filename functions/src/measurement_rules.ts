// Pure selection helpers for measurement -> currentWeight syncing. Kept pure
// so edge cases (backdated entries, deleted entries, ties) can be unit-tested
// without the emulator.

export interface MeasurementSample {
  id: string;
  weight?: number | null;
  measuredAtMs?: number | null;
  createdAtMs?: number | null;
  deletedAtMs?: number | null;
}

/**
 * Picks the latest non-deleted valid weight entry, returning its `weight` in kg
 * or `null` when none remain. Backdated entries lose to newer `measuredAt`
 * timestamps; exact ties break by `createdAtMs` descending, then `id`.
 */
export function pickLatestWeight(
  entries: readonly MeasurementSample[],
): number | null {
  let best: MeasurementSample | null = null;
  for (const entry of entries) {
    if (entry.deletedAtMs != null) continue;
    const weight = entry.weight;
    if (typeof weight !== "number" || !Number.isFinite(weight) || weight <= 0) {
      continue;
    }
    if (!best) {
      best = entry;
      continue;
    }
    const bestMeasured = best.measuredAtMs ?? 0;
    const entryMeasured = entry.measuredAtMs ?? 0;
    if (entryMeasured > bestMeasured) {
      best = entry;
      continue;
    }
    if (entryMeasured === bestMeasured) {
      const bestCreated = best.createdAtMs ?? 0;
      const entryCreated = entry.createdAtMs ?? 0;
      if (
        entryCreated > bestCreated ||
        (entryCreated === bestCreated && entry.id > best.id)
      ) {
        best = entry;
      }
    }
  }
  return best?.weight ?? null;
}
