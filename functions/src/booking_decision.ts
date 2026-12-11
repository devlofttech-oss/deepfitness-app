// Pure booking rules, kept free of Firestore so they can be tested alone.
// A port of lib/features/group_classes/domain/booking_decision.dart: the
// Dart tests and these must describe the same algorithm.
import { HttpsError } from "firebase-functions/v2/https";

export type BookingStatus = "booked" | "waitlisted" | "cancelled";

/** The most waitlisted rows a single transaction will renumber. */
export const WAITLIST_RENUMBER_CAP = 50;

/** Sent to a lapsed member; the same words as AppConstants.lapsedActionMessage. */
export const LAPSED_ACTION_MESSAGE =
  "Your membership has lapsed. Renew at Deep Fitness Mysore to continue.";

export const SESSION_CANCELLED_MESSAGE = "That class was cancelled.";

export interface SessionCounters {
  capacity: number;
  bookedCount: number;
  waitlistCount: number;
}

export interface BookDecision {
  status: "booked" | "waitlisted";
  /** Queue place, 1-based; zero for a confirmed booking. */
  position: number;
  bookedDelta: number;
  waitlistDelta: number;
}

/** Reads the counters from a session document, defaulting what is missing. */
export function sessionCounters(data: Record<string, unknown>): SessionCounters {
  const int = (value: unknown) =>
    typeof value === "number" && Number.isFinite(value) ? Math.trunc(value) : 0;
  return {
    capacity: int(data.capacity),
    bookedCount: int(data.bookedCount),
    waitlistCount: int(data.waitlistCount),
  };
}

/**
 * Room left books; otherwise the member joins the end of the queue.
 *
 * Also the rule for rebooking a cancelled row: it is decided again from the
 * current counters, never restored to what it was.
 */
export function decideBook(session: SessionCounters): BookDecision {
  if (session.bookedCount < session.capacity) {
    return { status: "booked", position: 0, bookedDelta: 1, waitlistDelta: 0 };
  }
  return {
    status: "waitlisted",
    position: session.waitlistCount + 1,
    bookedDelta: 0,
    waitlistDelta: 1,
  };
}

/**
 * What a cancellation moves by itself.
 *
 * A booked place moves no counter here: the promotion step either hands it
 * on (count unchanged) or releases it. Leaving the queue frees a queue slot.
 */
export function decideCancel(status: BookingStatus): {
  bookedDelta: number;
  waitlistDelta: number;
} {
  return { bookedDelta: 0, waitlistDelta: status === "waitlisted" ? -1 : 0 };
}

/** Whether a booking holds a place or a queue slot. */
export function isActiveStatus(status: unknown): status is "booked" | "waitlisted" {
  return status === "booked" || status === "waitlisted";
}

/** A session with no `status` field is scheduled. */
export function isSessionCancelled(data: Record<string, unknown>): boolean {
  return data.status === "cancelled";
}

/**
 * Closes the gaps in a queue: positions become 1..n in their current order.
 * Returns only the rows whose position changes.
 */
export function renumber(
  queue: { id: string; position: number }[]
): { id: string; position: number }[] {
  return [...queue]
    .sort((a, b) => a.position - b.position)
    .map((row, index) => ({ id: row.id, position: index + 1, was: row.position }))
    .filter((row) => row.position !== row.was)
    .map(({ id, position }) => ({ id, position }));
}

/**
 * The booking lapse rule. Stricter than the security rules' isActiveMember:
 * a missing member document cannot book, and an expiry already past counts
 * even before the nightly job flips the status.
 */
export function memberCanBook(
  member: Record<string, unknown> | undefined,
  nowMs: number
): boolean {
  if (!member) return false;
  if (member.membershipStatus !== "active") return false;
  const expiry = member.expiryDate as { toMillis?: () => number } | null | undefined;
  if (expiry == null) return true;
  if (typeof expiry.toMillis !== "function") return false;
  return expiry.toMillis() > nowMs;
}

/** RSVP window boundaries relative to class `startsAt`. */
export const RSVP_OPEN_BEFORE_MS = 24 * 60 * 60 * 1000;
export const RSVP_CLOSE_BEFORE_MS = 15 * 60 * 1000;

export type RsvpWindowState = "open" | "not_open_yet" | "closed";

/**
 * Evaluates whether [nowMs] lies inside `[startsAt - 24h, startsAt - 15m]`.
 *
 * Mirrored in `lib/core/models/event.dart` (`rsvpWindowStatus`).
 */
export function rsvpWindowState(
  startsAtMs: number | null | undefined,
  nowMs: number
): RsvpWindowState {
  if (startsAtMs == null || !Number.isFinite(startsAtMs)) return "closed";
  if (nowMs < startsAtMs - RSVP_OPEN_BEFORE_MS) return "not_open_yet";
  if (nowMs > startsAtMs - RSVP_CLOSE_BEFORE_MS) return "closed";
  return "open";
}

/** Staff-only callables call this before any read. */
export function assertBookingStaff(role: unknown): void {
  if (role !== "trainer" && role !== "admin") {
    throw new HttpsError("permission-denied", "You do not have access to that.");
  }
}
