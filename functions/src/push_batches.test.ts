// Run with `npm test`.
import { test } from "node:test";
import assert from "node:assert/strict";

import { chunkTargets, staleTokensByMember, type TokenTarget } from "./push_batches";

const targets = (count: number): TokenTarget[] =>
  Array.from({ length: count }, (_, i) => ({ token: `t${i}`, memberId: `m${i % 7}` }));

test("500 tokens make one batch", () => {
  const batches = chunkTargets(targets(500));
  assert.equal(batches.length, 1);
  assert.equal(batches[0].length, 500);
});

test("501 tokens make two batches", () => {
  const batches = chunkTargets(targets(501));
  assert.deepEqual(batches.map((b) => b.length), [500, 1]);
});

test("empty and repeated tokens are dropped", () => {
  const batches = chunkTargets([
    { token: "a", memberId: "m1" },
    { token: "a", memberId: "m1" },
    { token: "", memberId: "m1" },
    { token: "a", memberId: "m2" },
  ]);
  assert.deepEqual(batches, [
    [
      { token: "a", memberId: "m1" },
      { token: "a", memberId: "m2" },
    ],
  ]);
});

test("a stale token is paired back to the right member", () => {
  const batch: TokenTarget[] = [
    { token: "ok", memberId: "m1" },
    { token: "dead", memberId: "m2" },
    { token: "flaky", memberId: "m3" },
    { token: "gone", memberId: "m2" },
  ];
  const stale = staleTokensByMember(batch, [
    undefined,
    "messaging/registration-token-not-registered",
    "messaging/internal-error",
    "messaging/invalid-registration-token",
  ]);
  assert.deepEqual([...stale.entries()], [["m2", ["dead", "gone"]]]);
});
