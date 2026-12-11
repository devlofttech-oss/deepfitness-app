// Run with `npm test`. The same cases as test/booking_test.dart: the Dart
// client transaction and this port must agree while both exist.
import { test } from "node:test";
import assert from "node:assert/strict";

import {
  assertBookingStaff,
  decideBook,
  decideCancel,
  isSessionCancelled,
  memberCanBook,
  renumber,
  RSVP_CLOSE_BEFORE_MS,
  RSVP_OPEN_BEFORE_MS,
  rsvpWindowState,
  sessionCounters,
} from "./booking_decision";

const session = (bookedCount: number, waitlistCount = 0, capacity = 2) => ({
  capacity,
  bookedCount,
  waitlistCount,
});

test("room left confirms the booking", () => {
  assert.deepEqual(decideBook(session(0)), {
    status: "booked",
    position: 0,
    bookedDelta: 1,
    waitlistDelta: 0,
  });
});

test("the last place still confirms", () => {
  assert.equal(decideBook(session(1)).status, "booked");
});

test("the next member is waitlisted at position 1", () => {
  assert.deepEqual(decideBook(session(2)), {
    status: "waitlisted",
    position: 1,
    bookedDelta: 0,
    waitlistDelta: 1,
  });
  assert.equal(decideBook(session(2, 3)).position, 4);
});

test("a cancelled booking is decided again from the current counters", () => {
  // The member once had a place; the session has filled since.
  assert.equal(decideBook(session(2, 0)).status, "waitlisted");
});

test("cancelling a booked place moves no counter by itself", () => {
  assert.deepEqual(decideCancel("booked"), { bookedDelta: 0, waitlistDelta: 0 });
});

test("leaving the waitlist frees a queue slot", () => {
  assert.deepEqual(decideCancel("waitlisted"), { bookedDelta: 0, waitlistDelta: -1 });
});

test("renumber closes the gaps", () => {
  assert.deepEqual(
    renumber([
      { id: "a", position: 1 },
      { id: "d", position: 4 },
      { id: "b", position: 2 },
    ]),
    [{ id: "d", position: 3 }]
  );
  assert.deepEqual(
    renumber([
      { id: "b", position: 2 },
      { id: "c", position: 3 },
    ]),
    [
      { id: "b", position: 1 },
      { id: "c", position: 2 },
    ]
  );
});

test("missing counters read as zero and a missing status is scheduled", () => {
  assert.deepEqual(sessionCounters({}), { capacity: 0, bookedCount: 0, waitlistCount: 0 });
  assert.equal(isSessionCancelled({}), false);
  assert.equal(isSessionCancelled({ status: "cancelled" }), true);
});

test("only trainers and admins pass the staff check", () => {
  assert.throws(() => assertBookingStaff("member"));
  assert.throws(() => assertBookingStaff(undefined));
  assert.doesNotThrow(() => assertBookingStaff("trainer"));
  assert.doesNotThrow(() => assertBookingStaff("admin"));
});

test("the booking lapse rule", () => {
  const now = Date.UTC(2026, 11, 3);
  const at = (ms: number) => ({ toMillis: () => ms });

  assert.equal(memberCanBook(undefined, now), false);
  assert.equal(memberCanBook({ membershipStatus: "lapsed" }, now), false);
  assert.equal(memberCanBook({ membershipStatus: "suspended" }, now), false);
  assert.equal(
    memberCanBook({ membershipStatus: "active", expiryDate: at(now - 1) }, now),
    false
  );
  assert.equal(memberCanBook({ membershipStatus: "active", expiryDate: null }, now), true);
  assert.equal(memberCanBook({ membershipStatus: "active" }, now), true);
  assert.equal(
    memberCanBook({ membershipStatus: "active", expiryDate: at(now + 86_400_000) }, now),
    true
  );
});

test("the bounded RSVP window opens at -24h and closes at -15m", () => {
  const startsAt = Date.UTC(2026, 11, 10, 12, 0, 0);
  assert.equal(rsvpWindowState(null, startsAt), "closed");
  assert.equal(
    rsvpWindowState(startsAt, startsAt - RSVP_OPEN_BEFORE_MS - 1),
    "not_open_yet"
  );
  assert.equal(
    rsvpWindowState(startsAt, startsAt - RSVP_OPEN_BEFORE_MS),
    "open"
  );
  assert.equal(
    rsvpWindowState(startsAt, startsAt - RSVP_CLOSE_BEFORE_MS),
    "open"
  );
  assert.equal(
    rsvpWindowState(startsAt, startsAt - RSVP_CLOSE_BEFORE_MS + 1),
    "closed"
  );
  assert.equal(rsvpWindowState(startsAt, startsAt + 60_000), "closed");
});
