import { strict as assert } from "node:assert";
import { test } from "node:test";

import {
  classReminderCopy,
  eventFillingUpCopy,
  istDayPhrase,
  istTime12,
  membershipExpiryCopy,
  promotionCopy,
} from "./push_copy";

// 2026-12-20 00:00 UTC is 05:30 IST on Sunday 20 December.
const SUN_0530_IST = Date.UTC(2026, 11, 20, 0, 0);
const HOUR = 3_600_000;

test("times read as a 12-hour India clock", () => {
  assert.equal(istTime12(SUN_0530_IST), "5:30 AM");
  assert.equal(istTime12(SUN_0530_IST + 12 * HOUR), "5:30 PM");
  // 18:30 UTC is midnight IST and 06:30 UTC is noon IST.
  assert.equal(istTime12(Date.UTC(2026, 11, 19, 18, 30)), "12:00 AM");
  assert.equal(istTime12(Date.UTC(2026, 11, 20, 6, 30)), "12:00 PM");
});

test("day phrase follows India calendar days, not UTC", () => {
  // 23:00 IST Saturday -> 05:30 IST Sunday is "tomorrow" though it is the
  // same UTC day as neither.
  const satLateIst = Date.UTC(2026, 11, 19, 17, 30);
  assert.equal(istDayPhrase(SUN_0530_IST, satLateIst), "tomorrow");
  assert.equal(istDayPhrase(SUN_0530_IST, SUN_0530_IST - HOUR), "today");
  assert.equal(
    istDayPhrase(SUN_0530_IST, SUN_0530_IST - 3 * 24 * HOUR),
    "on Sunday 20 December"
  );
});

test("class reminder names the class, coach and time", () => {
  const copy = classReminderCopy({
    classTitle: "Cattle Bell",
    instructor: "Coach Vinay",
    startsAtMs: SUN_0530_IST,
    nowMs: SUN_0530_IST - 12 * HOUR,
  });
  assert.equal(copy.title, "Class tomorrow at 5:30 AM");
  assert.match(copy.body, /^Cattle Bell with Coach Vinay\. /);
});

test("class reminder without an instructor drops the 'with'", () => {
  const copy = classReminderCopy({
    classTitle: "Cattle Bell",
    instructor: "  ",
    startsAtMs: SUN_0530_IST,
    nowMs: SUN_0530_IST - HOUR,
  });
  assert.match(copy.body, /^Cattle Bell\. /);
});

test("promotion copy includes the date when known", () => {
  assert.equal(
    promotionCopy("Plate & Floor", SUN_0530_IST).body,
    "A slot opened in Plate & Floor on 20 December. You were moved off the waitlist."
  );
  assert.equal(
    promotionCopy("Plate & Floor", null).body,
    "A slot opened in Plate & Floor. You were moved off the waitlist."
  );
});

test("expiry copy names the plan and pluralises", () => {
  assert.deepEqual(membershipExpiryCopy(7, "Annual"), {
    title: "Membership renews soon",
    body: "7 days left on your annual plan. Renew at the front desk any time.",
  });
  assert.equal(
    membershipExpiryCopy(1, null).body,
    "1 day left on your membership. Renew at the front desk any time."
  );
});

test("filling-up copy shows places and when", () => {
  const sat0700Ist = Date.UTC(2026, 11, 19, 1, 30);
  assert.deepEqual(
    eventFillingUpCopy({
      eventTitle: "Kettlebell Throwdown",
      going: 24,
      capacity: 30,
      startsAtMs: sat0700Ist,
    }),
    {
      title: "Kettlebell Throwdown is filling up",
      body: "24 of 30 places gone. Saturday 19 December, 7:00 AM.",
    }
  );
});
