// The words members read in pushes and in their in-app inbox, kept pure so
// the copy and its date handling can be tested without Firebase.
//
// Times are India time: the gym is in Mysore, and a member abroad still
// needs the time the class starts at the gym.

import { IST_OFFSET_MS } from "./stats_rules";

/** A push's visible text. */
export interface PushCopy {
  title: string;
  body: string;
}

const MONTHS = [
  "January", "February", "March", "April", "May", "June",
  "July", "August", "September", "October", "November", "December",
];

const WEEKDAYS = [
  "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
];

function ist(ms: number): Date {
  return new Date(ms + IST_OFFSET_MS);
}

/** `5:30 AM` in India time. */
export function istTime12(ms: number): string {
  const d = ist(ms);
  const h = d.getUTCHours();
  const hour = h % 12 === 0 ? 12 : h % 12;
  const minute = String(d.getUTCMinutes()).padStart(2, "0");
  return `${hour}:${minute} ${h < 12 ? "AM" : "PM"}`;
}

/** `18 December` in India time. */
export function istDayMonth(ms: number): string {
  const d = ist(ms);
  return `${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]}`;
}

/** `Saturday 21 December` in India time. */
export function istWeekdayDayMonth(ms: number): string {
  return `${WEEKDAYS[ist(ms).getUTCDay()]} ${istDayMonth(ms)}`;
}

/** Whole India calendar days from `fromMs` to `toMs` (0 = same day). */
function istDaysApart(fromMs: number, toMs: number): number {
  const day = (ms: number) => {
    const d = ist(ms);
    return Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate());
  };
  return Math.round((day(toMs) - day(fromMs)) / 86_400_000);
}

/** "today", "tomorrow" or "on Saturday 21 December". */
export function istDayPhrase(startsAtMs: number, nowMs: number): string {
  const days = istDaysApart(nowMs, startsAtMs);
  if (days <= 0) return "today";
  if (days === 1) return "tomorrow";
  return `on ${istWeekdayDayMonth(startsAtMs)}`;
}

/** A waitlisted member has been moved into the class. */
export function promotionCopy(classTitle: string, startsAtMs: number | null): PushCopy {
  const when = startsAtMs == null ? "" : ` on ${istDayMonth(startsAtMs)}`;
  return {
    title: "You are in the class",
    body: `A slot opened in ${classTitle}${when}. You were moved off the waitlist.`,
  };
}

/** Reminder before a class the member booked. */
export function classReminderCopy(params: {
  classTitle: string;
  instructor: string;
  startsAtMs: number;
  nowMs: number;
}): PushCopy {
  const { classTitle, instructor, startsAtMs, nowMs } = params;
  const coach = instructor.trim() ? ` with ${instructor.trim()}` : "";
  return {
    title: `Class ${istDayPhrase(startsAtMs, nowMs)} at ${istTime12(startsAtMs)}`,
    body:
      `${classTitle}${coach}. Can't make it? Cancel so someone on the ` +
      "waitlist gets your place.",
  };
}

/** Warning that an active membership is about to end. */
export function membershipExpiryCopy(daysLeft: number, planLabel: unknown): PushCopy {
  const days = Math.max(1, Math.ceil(daysLeft));
  const label = typeof planLabel === "string" ? planLabel.trim().toLowerCase() : "";
  const plan = label ? `your ${label} plan` : "your membership";
  return {
    title: "Membership renews soon",
    body:
      `${days} day${days === 1 ? "" : "s"} left on ${plan}. ` +
      "Renew at the front desk any time.",
  };
}

/** An event has passed the filling-up threshold. */
export function eventFillingUpCopy(params: {
  eventTitle: string;
  going: number;
  capacity: number;
  startsAtMs: number | null;
}): PushCopy {
  const { eventTitle, going, capacity, startsAtMs } = params;
  const when =
    startsAtMs == null
      ? ""
      : ` ${istWeekdayDayMonth(startsAtMs)}, ${istTime12(startsAtMs)}.`;
  return {
    title: `${eventTitle} is filling up`,
    body: `${going} of ${capacity} places gone.${when}`,
  };
}
