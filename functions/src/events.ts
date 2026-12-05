import { logger } from "firebase-functions";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";

import { changedEventFields } from "./event_rules";
import { Collections, db, pushToMember } from "./shared";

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
