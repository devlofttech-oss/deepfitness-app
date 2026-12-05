import assert from "node:assert/strict";
import { test } from "node:test";

import { PERSONAL_COLLECTIONS, memberTombstone } from "./account_deletion";

test("the tombstone clears every personal field and suspends", () => {
  const t = memberTombstone("NOW");
  assert.equal(t.name, "");
  assert.equal(t.email, "");
  for (const k of ["phone", "photoUrl", "gender", "age", "goal", "heightCm", "currentWeight"]) {
    assert.equal(t[k], null, k);
  }
  assert.deepEqual(t.fcmTokens, []);
  assert.equal(t.notificationsEnabled, false);
  assert.equal(t.membershipStatus, "suspended");
  assert.equal(t.deletedAt, "NOW");
});

test("the tombstone leaves membership dates alone", () => {
  const t = memberTombstone("NOW");
  assert.ok(!("expiryDate" in t));
  assert.ok(!("joinedAt" in t));
});

test("shared library collections are never in the delete list", () => {
  for (const shared of ["exercises", "workout_plans", "group_classes", "class_sessions", "events", "members", "bookings"]) {
    assert.ok(!(PERSONAL_COLLECTIONS as readonly string[]).includes(shared), shared);
  }
});
