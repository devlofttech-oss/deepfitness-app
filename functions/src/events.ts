import { FieldValue } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import {
  onDocumentCreated,
  onDocumentDeleted,
  onDocumentUpdated,
} from "firebase-functions/v2/firestore";

import {
  changedEventFields,
  shouldNotifyEventFillingUp,
} from "./event_rules";
import { eventFillingUpCopy } from "./push_copy";
import { Collections, db, pushToMember, pushToMembers } from "./shared";

/**
 * Tells everyone going when an event's details change.
 *
 * Only member-facing fields count (title, description, times, venue,
 * image); an audit stamp or a soft delete does not. Essential: it is sent
 * even to members who have turned notifications off, because a changed
 * time or place is something they must not miss. Writes nothing back to
 * the event, so it cannot re-trigger itself.
 */
export const onEventUpdated = onDocumentUpdated(
  `${Collections.events}/{eventId}`,
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (after.deletedAt != null) return;

    const changed = changedEventFields(before, after);
    if (changed.length === 0) return;

    const eventId = event.params.eventId;
    const rsvps = await db
      .collection(Collections.eventRsvps)
      .where("eventId", "==", eventId)
      .get();
    if (rsvps.empty) return;

    const title = String(after.title ?? "An event you are going to");
    const timeChanged = changed.includes("startsAt") || changed.includes("endsAt");

    let sent = 0;
    for (const rsvp of rsvps.docs) {
      try {
        sent += await pushToMember(
          String(rsvp.data().memberId ?? ""),
          {
            title: `${title} was updated`,
            body: timeChanged
              ? "The time has changed. Open the event to see the details."
              : "The details have changed. Open the event to see what is new.",
          },
          { route: `/events/${eventId}`, type: "event_updated", eventId },
          { essential: true }
        );
      } catch (error) {
        logger.warn(`Event update push failed for ${rsvp.id}.`, error);
      }
    }

    logger.info(
      `Event ${eventId} changed (${changed.join(", ")}): ${sent} pushes.`
    );
  }
);

async function syncEventRsvpCount(eventId: string): Promise<void> {
  if (!eventId) return;
  const eventRef = db.collection(Collections.events).doc(eventId);
  const eventSnap = await eventRef.get();
  const eventData = eventSnap.data();
  if (!eventSnap.exists || !eventData || eventData.deletedAt != null) return;

  // Count from the source of truth rather than using FieldValue.increment so
  // retried deliveries remain idempotent. Updating `rsvpCount` alone never
  // triggers `onEventUpdated` because it is omitted from MEMBER_FACING_EVENT_FIELDS.
  const agg = await db
    .collection(Collections.eventRsvps)
    .where("eventId", "==", eventId)
    .count()
    .get();
  const rsvpCount = agg.data().count;

  // Claim the one-off "filling up" push inside the transaction, so two RSVPs
  // landing together cannot both send it.
  const claimed = await db.runTransaction(async (tx) => {
    const fresh = await tx.get(eventRef);
    const current = fresh.data();
    if (!fresh.exists || !current || current.deletedAt != null) return false;

    const update: Record<string, unknown> = {
      rsvpCount,
      updatedAt: FieldValue.serverTimestamp(),
    };
    const notify = shouldNotifyEventFillingUp(
      rsvpCount,
      current.capacity,
      current.fillingUpNotifiedAt
    );
    if (notify) update.fillingUpNotifiedAt = FieldValue.serverTimestamp();
    tx.update(eventRef, update);
    return notify;
  });

  if (claimed) await pushEventFillingUp(eventId, eventData, rsvpCount);
}

/**
 * Tells active members who have not RSVP'd yet that an event is nearly
 * full. Sent once per event, under the announcements category, so members
 * who have turned gym news off are not pushed (it still lands in the inbox).
 */
async function pushEventFillingUp(
  eventId: string,
  eventData: Record<string, unknown>,
  going: number
): Promise<void> {
  try {
    const [members, rsvps] = await Promise.all([
      db
        .collection(Collections.members)
        .where("deletedAt", "==", null)
        .where("membershipStatus", "==", "active")
        .get(),
      db.collection(Collections.eventRsvps).where("eventId", "==", eventId).get(),
    ]);
    const goingIds = new Set(rsvps.docs.map((doc) => String(doc.data().memberId ?? "")));
    const recipients = members.docs
      .map((doc) => doc.id)
      .filter((id) => !goingIds.has(id));
    if (recipients.length === 0) return;

    const startsAt = eventData.startsAt as { toMillis?: () => number } | undefined;
    const delivered = await pushToMembers(
      recipients,
      eventFillingUpCopy({
        eventTitle: String(eventData.title || "An event"),
        going,
        capacity: Number(eventData.capacity),
        startsAtMs: typeof startsAt?.toMillis === "function" ? startsAt.toMillis() : null,
      }),
      { route: `/events/${eventId}`, type: "event_filling_up", eventId },
      { category: "announcements" }
    );
    logger.info(
      `Event ${eventId} filling up: ${recipients.length} members, ${delivered} devices.`
    );
  } catch (error) {
    logger.warn(`Filling-up push failed for event ${eventId}.`, error);
  }
}

/** Keeps `events/{eventId}.rsvpCount` accurate when a member RSVPs. */
export const onEventRsvpCreated = onDocumentCreated(
  `${Collections.eventRsvps}/{rsvpId}`,
  async (event) => {
    const eventId = event.data?.data()?.eventId;
    if (typeof eventId !== "string" || !eventId) return;
    await syncEventRsvpCount(eventId);
  }
);

/** Keeps `events/{eventId}.rsvpCount` accurate when an RSVP is withdrawn. */
export const onEventRsvpDeleted = onDocumentDeleted(
  `${Collections.eventRsvps}/{rsvpId}`,
  async (event) => {
    const eventId = event.data?.data()?.eventId;
    if (typeof eventId !== "string" || !eventId) return;
    await syncEventRsvpCount(eventId);
  }
);
