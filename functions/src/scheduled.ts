import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { logger } from "firebase-functions";

import { classReminderCopy, membershipExpiryCopy } from "./push_copy";

import {
  REMINDER_HORIZON_MS,
  classReminderMinutes,
  reminderDue,
} from "./event_rules";
import {
  Collections,
  db,
  daysFromNow,
  onUpdate,
  pushToMember,
} from "./shared";

const TIMEZONE = "Asia/Kolkata";

/**
 * Membership-expiry warnings. Class and event reminders have their own
 * offset per session or event, so they run every 15 minutes below.
 *
 * None of these writes a document that would re-trigger this function — the
 * usual cause of a surprise bill.
 */
export const dailyReminders = onSchedule(
  { schedule: "every day 07:00", timeZone: TIMEZONE },
  async () => {
    // Independent jobs: one failing must not stop the others.
    for (const job of [() => warnExpiringMemberships()]) {
      try {
        await job();
      } catch (error) {
        logger.error("A daily reminder job failed.", error);
      }
    }
  }
);

/**
 * Marks memberships whose expiry has passed as lapsed.
 *
 * Its own function so the reminders above can never stop it running. A lapse
 * is a state on the document, not a sign-out: the member keeps read access to
 * their own history.
 */
export const lapseExpiredMemberships = onSchedule(
  { schedule: "every day 00:30", timeZone: TIMEZONE },
  async () => {
    const expired = await db
      .collection(Collections.members)
      .where("membershipStatus", "==", "active")
      .where("expiryDate", "<=", Timestamp.now())
      .get();

    for (const doc of expired.docs) {
      await doc.ref.update({ membershipStatus: "lapsed", ...onUpdate() });
      try {
        // Essential: it arrives even with notifications off.
        await pushToMember(
          doc.id,
          {
            title: "Your membership has lapsed",
            body: "Renew at the front desk to get back to training.",
          },
          { route: "/renew", type: "membership_lapsed" },
          { essential: true }
        );
      } catch (error) {
        logger.warn(`Lapse push failed for ${doc.id}.`, error);
      }
    }

    logger.info(`Lapsed ${expired.size} memberships.`);
  }
);

/**
 * Class reminders, at the offset each session sets (default two hours).
 *
 * The same shape as `eventReminders`: a 15-minute poll, any run after the
 * reminder time and before the start sends, and each booking is claimed
 * with a `reminderSentAt` stamp in a transaction so two runs cannot both
 * push. Only `booked` places are reminded; a waitlisted member is not yet
 * in the class. A cancelled or deleted session sends nothing.
 */
export const classReminders = onSchedule(
  { schedule: "every 15 minutes", timeZone: TIMEZONE },
  async () => {
    const nowMs = Date.now();
    const sessions = await db
      .collection(Collections.classSessions)
      .where("startsAt", ">", Timestamp.fromMillis(nowMs))
      .where("startsAt", "<=", Timestamp.fromMillis(nowMs + REMINDER_HORIZON_MS))
      .get();

    let sent = 0;
    for (const session of sessions.docs) {
      const data = session.data();
      if (data.deletedAt != null || data.status === "cancelled") continue;

      const startsAt = data.startsAt as Timestamp | undefined;
      if (!startsAt) continue;
      const offset = classReminderMinutes(data.reminderMinutesBefore);
      if (!reminderDue(startsAt.toMillis(), offset, nowMs)) continue;

      const bookings = await db
        .collection(Collections.bookings)
        .where("sessionId", "==", session.id)
        .where("status", "==", "booked")
        .get();

      const title = String(data.classTitle || "Your class");
      for (const booking of bookings.docs) {
        try {
          const claimed = await db.runTransaction(async (tx) => {
            const fresh = await tx.get(booking.ref);
            const current = fresh.data();
            if (
              !fresh.exists ||
              current?.status !== "booked" ||
              current?.reminderSentAt != null
            ) {
              return false;
            }
            tx.update(booking.ref, {
              reminderSentAt: FieldValue.serverTimestamp(),
            });
            return true;
          });
          if (!claimed) continue;

          await pushToMember(
            String(booking.data().memberId ?? ""),
            classReminderCopy({
              classTitle: title,
              instructor: String(data.instructor ?? ""),
              startsAtMs: startsAt.toMillis(),
              nowMs,
            }),
            { route: "/classes", type: "class_reminder", sessionId: session.id },
            { category: "reminders" }
          );
          sent += 1;
        } catch (error) {
          logger.warn(`Class reminder failed for ${booking.id}.`, error);
        }
      }
    }

    logger.info(`Class reminders: ${sent} sent across ${sessions.size} sessions.`);
  }
);

/**
 * Event reminders, at the offset each event sets (default 24 hours).
 *
 * Runs every 15 minutes, but the poll interval is not the eligibility
 * window: an RSVP is reminded on any run after its reminder time and before
 * the event starts, so a late or skipped run still sends on the next tick.
 *
 * Each send is claimed first: a transaction stamps `reminderSentAt` on the
 * RSVP, and only the run that wrote the stamp pushes. Two overlapping runs
 * cannot both send. The stamp is written even when the member has turned
 * pushes off, so turning them back on never produces a stale reminder.
 */
export const eventReminders = onSchedule(
  { schedule: "every 15 minutes", timeZone: TIMEZONE },
  async () => {
    const nowMs = Date.now();
    const events = await db
      .collection(Collections.events)
      .where("startsAt", ">", Timestamp.fromMillis(nowMs))
      .where("startsAt", "<=", Timestamp.fromMillis(nowMs + REMINDER_HORIZON_MS))
      .get();

    let sent = 0;
    for (const event of events.docs) {
      const data = event.data();
      // A missing deletedAt is not a deletion, so this is checked here
      // rather than with an equality filter that would hide those events.
      if (data.deletedAt != null) continue;

      const startsAt = data.startsAt as Timestamp | undefined;
      if (!startsAt) continue;
      if (!reminderDue(startsAt.toMillis(), data.reminderMinutesBefore, nowMs)) {
        continue;
      }

      const rsvps = await db
        .collection(Collections.eventRsvps)
        .where("eventId", "==", event.id)
        .get();

      const title = String(data.title ?? "A gym event");
      // The time actually left, which a late run makes shorter than the offset.
      const minutesLeft = Math.max(
        1,
        Math.round((startsAt.toMillis() - nowMs) / 60_000)
      );
      for (const rsvp of rsvps.docs) {
        try {
          const claimed = await db.runTransaction(async (tx) => {
            const fresh = await tx.get(rsvp.ref);
            if (!fresh.exists || fresh.data()?.reminderSentAt != null) {
              return false;
            }
            tx.update(rsvp.ref, { reminderSentAt: FieldValue.serverTimestamp() });
            return true;
          });
          if (!claimed) continue;

          await pushToMember(
            String(rsvp.data().memberId ?? ""),
            {
              title: "Coming up at the gym",
              body: `${title} starts ${describeOffset(minutesLeft)}.`,
            },
            { route: `/events/${event.id}`, type: "event_reminder", eventId: event.id },
            { category: "reminders" }
          );
          sent += 1;
        } catch (error) {
          logger.warn(`Event reminder failed for ${rsvp.id}.`, error);
        }
      }
    }

    logger.info(`Event reminders: ${sent} sent across ${events.size} events.`);
  }
);

/** "in 2 hours", "tomorrow", "in 3 days": how far off the event is. */
function describeOffset(minutes: number): string {
  if (minutes < 60) return `in ${minutes} minutes`;
  if (minutes < 1440) {
    const hours = Math.round(minutes / 60);
    return `in ${hours} hour${hours === 1 ? "" : "s"}`;
  }
  if (minutes < 2880) return "tomorrow";
  return `in ${Math.round(minutes / 1440)} days`;
}

/** Active memberships ending within the next week. */
async function warnExpiringMemberships() {
  const now = Timestamp.now();
  const expiring = await db
    .collection(Collections.members)
    .where("membershipStatus", "==", "active")
    .where("expiryDate", ">", now)
    .where("expiryDate", "<=", daysFromNow(7))
    .get();

  for (const doc of expiring.docs) {
    const expiry = doc.data().expiryDate as Timestamp | undefined;
    if (!expiry) continue;
    const days = Math.ceil((expiry.toMillis() - now.toMillis()) / 86_400_000);
    await pushToMember(
      doc.id,
      membershipExpiryCopy(days, doc.data().planLabel),
      { route: "/membership-card", type: "membership_expiry" },
      { category: "reminders" }
    );
  }

  logger.info(`Warned ${expiring.size} expiring memberships.`);
}

/** Nudges members with no completion log in the last 10 days. */
export const inactivityNudge = onSchedule(
  { schedule: "every monday 09:00", timeZone: TIMEZONE },
  async () => {
    const cutoff = daysFromNow(-10);

    const members = await db
      .collection(Collections.members)
      .where("role", "==", "member")
      .where("membershipStatus", "==", "active")
      .get();

    let nudged = 0;
    for (const member of members.docs) {
      const recent = await db
        .collection(Collections.completionLogs)
        .where("memberId", "==", member.id)
        .where("completedAt", ">=", cutoff)
        .limit(1)
        .get();

      if (!recent.empty) continue;

      await pushToMember(
        member.id,
        {
          title: "We have missed you",
          body: "It has been a while. Your plan is waiting whenever you are.",
        },
        { route: "/plan", type: "inactivity" },
        { category: "reminders" }
      );
      nudged += 1;
    }

    logger.info(`Nudged ${nudged} inactive members.`);
  }
);
