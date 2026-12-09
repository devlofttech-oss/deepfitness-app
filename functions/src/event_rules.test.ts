// Run with `npm test` (node's built-in runner on the compiled output).
import { test } from "node:test";
import assert from "node:assert/strict";

import {
  changedEventFields,
  classReminderMinutes,
  reminderDue,
  reminderMinutes,
  shouldNotifyEventFillingUp,
} from "./event_rules";

const MINUTE = 60_000;
const start = Date.UTC(2026, 11, 10, 12, 30);

test("the offset defaults to 24 hours and is clamped", () => {
  assert.equal(reminderMinutes(undefined), 1440);
  assert.equal(reminderMinutes("60"), 1440);
  assert.equal(reminderMinutes(5), 15);
  assert.equal(reminderMinutes(99_999), 10080);
  assert.equal(reminderMinutes(90), 90);
});

test("a reminder is not due before its time", () => {
  assert.equal(reminderDue(start, 15, start - 16 * MINUTE), false);
});

test("a reminder is due from its time until the event starts", () => {
  assert.equal(reminderDue(start, 15, start - 15 * MINUTE), true);
  assert.equal(reminderDue(start, 15, start - 1 * MINUTE), true);
});

test("a late run still sends, as long as the event has not started", () => {
  // The 15-minute job ran 14 minutes late: still inside the window.
  assert.equal(reminderDue(start, 60, start - 46 * MINUTE), true);
});

test("nothing is sent once the event has started", () => {
  assert.equal(reminderDue(start, 15, start), false);
  assert.equal(reminderDue(start, 15, start + MINUTE), false);
});

test("only member-facing changes count as an edit", () => {
  const ts = (ms: number) => ({ toMillis: () => ms });
  const before = { title: "Open day", startsAt: ts(start), venue: "Hall" };

  assert.deepEqual(
    changedEventFields(before, { ...before, startsAt: ts(start) }),
    []
  );
  assert.deepEqual(
    changedEventFields(before, { ...before, updatedAt: ts(1) }),
    []
  );
  assert.deepEqual(
    changedEventFields(before, { ...before, startsAt: ts(start + MINUTE) }),
    ["startsAt"]
  );
  assert.deepEqual(
    changedEventFields(before, { ...before, title: "Open house" }),
    ["title"]
  );
});

test("a class session is reminded two hours ahead unless staff set otherwise", () => {
  assert.equal(classReminderMinutes(undefined), 120);
  assert.equal(classReminderMinutes("garbage"), 120);
  assert.equal(classReminderMinutes(30), 30);
  assert.equal(classReminderMinutes(1), 15);
  assert.equal(classReminderMinutes(99999), 10080);
  // Due from two hours before the start until the start, not after.
  const offset = classReminderMinutes(undefined);
  assert.equal(reminderDue(start, offset, start - 121 * MINUTE), false);
  assert.equal(reminderDue(start, offset, start - 120 * MINUTE), true);
  assert.equal(reminderDue(start, offset, start - 1 * MINUTE), true);
  assert.equal(reminderDue(start, offset, start), false);
});

test("rsvpCount and fillingUpNotifiedAt do not count as member-facing edits", () => {
  const before = { title: "Open day", rsvpCount: 5 };
  assert.deepEqual(
    changedEventFields(before, {
      ...before,
      rsvpCount: 24,
      fillingUpNotifiedAt: new Date(),
    }),
    []
  );
});

test("filling-up threshold triggers once at 80 percent when capacity is finite", () => {
  assert.equal(shouldNotifyEventFillingUp(23, 30, null), false);
  assert.equal(shouldNotifyEventFillingUp(24, 30, null), true);
  assert.equal(shouldNotifyEventFillingUp(30, 30, null), false);
  assert.equal(shouldNotifyEventFillingUp(24, 30, new Date()), false);
  assert.equal(shouldNotifyEventFillingUp(24, null, null), false);
});
