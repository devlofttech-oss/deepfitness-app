// Pure rules for events, kept free of Firebase so they can be tested alone.

/** Reminder offset when an event does not set one: 24 hours. */
export const DEFAULT_REMINDER_MINUTES = 1440;

/** Allowed offsets: 15 minutes to 7 days, the reminder job's horizon. */
export const MIN_REMINDER_MINUTES = 15;
export const MAX_REMINDER_MINUTES = 10080;

/** How far ahead the reminder job looks for events. */
export const REMINDER_HORIZON_MS = MAX_REMINDER_MINUTES * 60_000;

/** A class session's reminder offset when staff set none: two hours. */
export const DEFAULT_CLASS_REMINDER_MINUTES = 120;

/**
 * A session's reminder offset in minutes: the stored value clamped to the
 * same 15 minutes to 7 days as events, or two hours when it is missing.
 */
export function classReminderMinutes(value: unknown): number {
  const minutes =
    typeof value === "number" && Number.isFinite(value)
      ? Math.round(value)
      : DEFAULT_CLASS_REMINDER_MINUTES;
  return Math.min(MAX_REMINDER_MINUTES, Math.max(MIN_REMINDER_MINUTES, minutes));
}

/** A stored offset, defaulted and clamped into the allowed range. */
export function reminderMinutes(value: unknown): number {
  const minutes =
    typeof value === "number" && Number.isFinite(value)
      ? Math.round(value)
      : DEFAULT_REMINDER_MINUTES;
  return Math.min(MAX_REMINDER_MINUTES, Math.max(MIN_REMINDER_MINUTES, minutes));
}

/**
 * Whether an event's reminder is due at `nowMs`: once the reminder time has
 * passed and until the event starts.
 *
 * A window, not a slice of the schedule, so a late, retried or skipped run
 * still sends on the next tick. Whether it was already sent is the
 * `reminderSentAt` stamp's job, not this function's.
 */
export function reminderDue(
  startsAtMs: number,
  minutesBefore: number,
  nowMs: number
): boolean {
  const remindAtMs = startsAtMs - reminderMinutes(minutesBefore) * 60_000;
  return nowMs >= remindAtMs && nowMs < startsAtMs;
}

/** The event fields whose change is worth telling the members going. */
export const MEMBER_FACING_EVENT_FIELDS = [
  "title",
  "description",
  "startsAt",
  "endsAt",
  "venue",
  "imageUrl",
] as const;

/** Compares Firestore values, including Timestamps, by value. */
function sameValue(a: unknown, b: unknown): boolean {
  const millis = (value: unknown): number | undefined =>
    value !== null &&
    typeof value === "object" &&
    typeof (value as { toMillis?: unknown }).toMillis === "function"
      ? (value as { toMillis: () => number }).toMillis()
      : undefined;

  const ma = millis(a);
  const mb = millis(b);
  if (ma !== undefined || mb !== undefined) return ma === mb;
  return JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
}

/** The member-facing fields that differ between two versions of an event. */
export function changedEventFields(
  before: Record<string, unknown>,
  after: Record<string, unknown>
): string[] {
  return MEMBER_FACING_EVENT_FIELDS.filter(
    (field) => !sameValue(before[field], after[field])
  );
}

/**
 * Whether an event has hit the 80% "filling up" threshold for the first time.
 * Events without a finite positive capacity or already stamped with
 * `fillingUpNotifiedAt` return false.
 */
export function shouldNotifyEventFillingUp(
  rsvpCount: number,
  capacity: unknown,
  alreadyNotifiedAt: unknown
): boolean {
  if (alreadyNotifiedAt != null) return false;
  if (typeof capacity !== "number" || !Number.isFinite(capacity) || capacity <= 0) {
    return false;
  }
  return rsvpCount < capacity && rsvpCount * 10 >= capacity * 8;
}
