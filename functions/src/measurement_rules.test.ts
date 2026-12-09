import assert from "node:assert/strict";
import test from "node:test";
import { pickLatestWeight } from "./measurement_rules";

test("pickLatestWeight ignores backdated entries when a newer one exists", () => {
  const latest = pickLatestWeight([
    { id: "a", weight: 74, measuredAtMs: 1_700_000_000_000 },
    { id: "b", weight: 78, measuredAtMs: 1_690_000_000_000 },
  ]);
  assert.equal(latest, 74);
});

test("pickLatestWeight skips soft-deleted and invalid entries", () => {
  const latest = pickLatestWeight([
    { id: "deleted", weight: 80, measuredAtMs: 1_800_000_000_000, deletedAtMs: 1 },
    { id: "zero", weight: 0, measuredAtMs: 1_750_000_000_000 },
    { id: "valid", weight: 71.5, measuredAtMs: 1_700_000_000_000 },
  ]);
  assert.equal(latest, 71.5);
});

test("pickLatestWeight breaks identical measuredAt ties by createdAt then id", () => {
  const latest = pickLatestWeight([
    { id: "a", weight: 70, measuredAtMs: 1000, createdAtMs: 100 },
    { id: "b", weight: 71, measuredAtMs: 1000, createdAtMs: 200 },
  ]);
  assert.equal(latest, 71);
});

test("pickLatestWeight returns null when no valid entries remain", () => {
  assert.equal(pickLatestWeight([]), null);
  assert.equal(
    pickLatestWeight([{ id: "d", weight: 70, measuredAtMs: 1000, deletedAtMs: 1 }]),
    null,
  );
});
