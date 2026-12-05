// Pure helpers for sending one notification to many members' devices.
// Kept free of Firebase so the batching can be tested alone.

/** FCM accepts at most this many messages in one batch call. */
export const FCM_BATCH_SIZE = 500;

/** One device, and the member it belongs to. */
export interface TokenTarget {
  token: string;
  memberId: string;
}

/** Error codes that mean a token will never deliver again. */
export const STALE_TOKEN_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument",
]);

/**
 * Splits targets into batches of at most `size`, dropping empty and
 * duplicate tokens. A token signed in for two members is kept for each,
 * because each member's own list has to be pruned if it is stale.
 */
export function chunkTargets(
  targets: TokenTarget[],
  size: number = FCM_BATCH_SIZE
): TokenTarget[][] {
  const seen = new Set<string>();
  const unique = targets.filter((target) => {
    const key = `${target.memberId}\u0000${target.token}`;
    if (!target.token || seen.has(key)) return false;
    seen.add(key);
    return true;
  });

  const batches: TokenTarget[][] = [];
  for (let start = 0; start < unique.length; start += size) {
    batches.push(unique.slice(start, start + size));
  }
  return batches;
}

/**
 * Pairs the stale results of one batch back to the members whose lists
 * they came from: memberId -> tokens to remove. `errorCodes` is in the same
 * order as the batch, undefined where the send succeeded.
 */
export function staleTokensByMember(
  batch: TokenTarget[],
  errorCodes: (string | undefined)[]
): Map<string, string[]> {
  const stale = new Map<string, string[]>();
  batch.forEach((target, index) => {
    const code = errorCodes[index];
    if (code && STALE_TOKEN_CODES.has(code)) {
      stale.set(target.memberId, [...(stale.get(target.memberId) ?? []), target.token]);
    }
  });
  return stale;
}
