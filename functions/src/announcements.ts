import { FieldValue } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import {
  ALL_MEMBERS_TOPIC,
  Collections,
  db,
  messaging,
  onCreate,
  pushToMembers,
  requireRole,
} from "./shared";

/**
 * `members` is the old name for `active` and `trainers` the old staff
 * audience; both stay accepted so dashboards not yet updated keep working.
 */
const audiences = [
  "all",
  "active",
  "lapsed",
  "session",
  "event",
  "manual",
  "members",
  "trainers",
] as const;
type Audience = (typeof audiences)[number];

/** The most members a hand-picked send may name. */
export const MANUAL_AUDIENCE_CAP = 200;

/**
 * Sends an announcement.
 *
 * Audience `all` is one send to the `members-all` topic plus one document
 * in `announcements`, the world-readable mirror every member's notices list
 * shows. Every other audience is personal: it goes to each member's own
 * devices in batches and to their own inbox (`notifications`), and is never
 * written to `announcements`, which any signed-in member can read.
 */
export const sendAnnouncement = onCall(async (request) => {
  const senderId = requireRole(request, "admin");

  const title = String(request.data?.title ?? "").trim();
  const body = String(request.data?.body ?? "").trim();
  const audience = String(request.data?.audience ?? "all") as Audience;
  const deepLink = request.data?.deepLink ? String(request.data.deepLink) : null;

  if (!title || !body) {
    throw new HttpsError("invalid-argument", "Give it a title and a body.");
  }
  if (!audiences.includes(audience)) {
    throw new HttpsError("invalid-argument", "That is not a known audience.");
  }

  const route = deepLink ?? "/notices";
  const senderDoc = await db.collection(Collections.members).doc(senderId).get();
  const sentBy = String(senderDoc.data()?.name || senderDoc.data()?.email || senderId);

  // The dashboard's record of what was sent, for every audience. Segment
  // sends never reach `announcements` (members can read that), so without
  // this they would leave no trace staff can review. Written after the
  // send, with what it reached; a failure here does not fail the send.
  const record = async (stats: Record<string, unknown>) => {
    try {
      await db.collection(Collections.announcementLog).add({
        title,
        body,
        audience,
        sessionId: audience === "session" ? request.data?.sessionId ?? null : null,
        eventId: audience === "event" ? request.data?.eventId ?? null : null,
        sentBy,
        sentById: senderId,
        sentAt: FieldValue.serverTimestamp(),
        deliveryStats: stats,
        ...onCreate(senderId),
      });
    } catch (error) {
      logger.error("Could not record an announcement send.", error);
    }
  };

  if (audience === "all") {
    // Mirror first: if the send fails the announcement is still on record,
    // which is easier to reconcile than a push nobody can trace.
    const ref = await db.collection(Collections.announcements).add({
      title,
      body,
      audience,
      deepLink,
      sentBy,
      sentAt: FieldValue.serverTimestamp(),
      ...onCreate(senderId),
    });

    // One topic send. It cannot report stale tokens; those are pruned by
    // the next personal send to that member.
    let topicSent = true;
    try {
      await messaging.send({
        topic: ALL_MEMBERS_TOPIC,
        notification: { title, body },
        data: { announcementId: ref.id, route, type: "announcement" },
      });
    } catch (error) {
      topicSent = false;
      logger.error("Topic send for an announcement failed.", error);
    }
    await record({ announcementId: ref.id, topicSent });
    return { announcementId: ref.id, recipients: null, delivered: null, topicSent };
  }

  const recipients = await membersFor(audience, request.data ?? {});
  const delivered = await pushToMembers(
    recipients,
    { title, body },
    { route, type: "announcement", sourceId: `announcement:${audience}` },
    { category: "announcements" }
  );

  await record({ recipients: recipients.length, delivered });
  return { announcementId: null, recipients: recipients.length, delivered };
});

function requiredId(data: Record<string, unknown>, field: string): string {
  const value = String(data[field] ?? "").trim();
  if (!value) {
    throw new HttpsError("invalid-argument", `Choose which ${field.replace("Id", "")}.`);
  }
  return value;
}

/**
 * The member ids an audience covers. Soft-deleted members are never
 * recipients.
 */
async function membersFor(
  audience: Exclude<Audience, "all">,
  data: Record<string, unknown>
): Promise<string[]> {
  const members = db.collection(Collections.members).where("deletedAt", "==", null);

  switch (audience) {
    case "active":
    case "members": {
      const snapshot = await members.where("membershipStatus", "==", "active").get();
      return snapshot.docs.map((doc) => doc.id);
    }
    case "lapsed": {
      const snapshot = await members.where("membershipStatus", "==", "lapsed").get();
      return snapshot.docs.map((doc) => doc.id);
    }
    case "trainers": {
      const snapshot = await members.where("role", "in", ["trainer", "admin"]).get();
      return snapshot.docs.map((doc) => doc.id);
    }
    case "session": {
      const sessionId = requiredId(data, "sessionId");
      const snapshot = await db
        .collection(Collections.bookings)
        .where("sessionId", "==", sessionId)
        .where("status", "==", "booked")
        .get();
      return snapshot.docs.map((doc) => String(doc.data().memberId ?? ""));
    }
    case "event": {
      const eventId = requiredId(data, "eventId");
      const snapshot = await db
        .collection(Collections.eventRsvps)
        .where("eventId", "==", eventId)
        .get();
      return snapshot.docs.map((doc) => String(doc.data().memberId ?? ""));
    }
    case "manual": {
      const raw = Array.isArray(data.memberIds) ? data.memberIds : [];
      const ids = [...new Set(raw.map((id) => String(id).trim()).filter(Boolean))];
      if (ids.length === 0) {
        throw new HttpsError("invalid-argument", "Pick at least one member.");
      }
      if (ids.length > MANUAL_AUDIENCE_CAP) {
        throw new HttpsError(
          "invalid-argument",
          `Pick at most ${MANUAL_AUDIENCE_CAP} members.`
        );
      }
      // Only real, non-deleted members: a stray id gets nothing.
      const docs = await db.getAll(
        ...ids.map((id) => db.collection(Collections.members).doc(id))
      );
      return docs
        .filter((doc) => doc.exists && doc.data()?.deletedAt == null)
        .map((doc) => doc.id);
    }
  }
}
