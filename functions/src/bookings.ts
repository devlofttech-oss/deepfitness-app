import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { onDocumentUpdated } from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { promotionCopy } from "./push_copy";

import {
  LAPSED_ACTION_MESSAGE,
  SESSION_CANCELLED_MESSAGE,
  WAITLIST_RENUMBER_CAP,
  assertBookingStaff,
  decideBook,
  isActiveStatus,
  isSessionCancelled,
  memberCanBook,
  renumber,
  rsvpWindowState,
  sessionCounters,
} from "./booking_decision";
import {
  Collections,
  db,
  onCreate,
  onUpdate,
  pushToMember,
  requireSignedIn,
} from "./shared";

/**
 * Promotes the first waitlisted member when a booking is cancelled.
 *
 * Runs in a transaction alongside the session counters, so a cancellation and
 * a fresh booking arriving at the same instant cannot both claim the freed
 * place.
 */
export const onBookingCancelled = onDocumentUpdated(
  `${Collections.bookings}/{bookingId}`,
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;

    // The booking callables cancel and promote in one transaction and mark
    // the row; promoting here as well would hand the same place out twice.
    // Only the old client transaction, which never sets this, needs us.
    if (after.promotionHandled === true) return;

    // Only a booked place frees a slot; a cancelled waitlist entry does not.
    const freedAPlace =
      before.status === "booked" && after.status === "cancelled";
    if (!freedAPlace) return;

    const sessionId = String(after.sessionId ?? "");
    if (!sessionId) return;

    const sessionRef = db.collection(Collections.classSessions).doc(sessionId);

    const promotedId = await db.runTransaction(async (tx) => {
      const session = await tx.get(sessionRef);
      if (!session.exists) return null;
      // Nobody is promoted into a session that will not run.
      if (isSessionCancelled(session.data() ?? {})) return null;

      const waitlist = await tx.get(
        db
          .collection(Collections.bookings)
          .where("sessionId", "==", sessionId)
          .where("status", "==", "waitlisted")
          .orderBy("position")
          .limit(1)
      );

      const data = session.data() ?? {};
      const bookedCount = Number(data.bookedCount ?? 0);
      const waitlistCount = Number(data.waitlistCount ?? 0);

      if (waitlist.empty) {
        // Nobody waiting: the place simply goes back on sale.
        tx.update(sessionRef, {
          bookedCount: Math.max(0, bookedCount - 1),
          ...onUpdate(),
        });
        return null;
      }

      const next = waitlist.docs[0];
      tx.update(next.ref, {
        status: "booked",
        position: 0,
        promotedAt: FieldValue.serverTimestamp(),
        ...onUpdate(),
      });

      // The freed place is handed straight to the promoted member, so
      // bookedCount is unchanged.
      tx.update(sessionRef, {
        waitlistCount: Math.max(0, waitlistCount - 1),
        ...onUpdate(),
      });

      return String(next.data().memberId ?? "");
    });

    if (!promotedId) return;

    const session = await sessionRef.get();
    await pushToMember(
      promotedId,
      promotionCopy(sessionTitle(session.data()), startsAtMillis(session.data())),
      { route: "/classes/bookings", type: "booking_promoted", sessionId },
      { essential: true }
    );
  }
);

// ------------------------------------------------------------- callables
//
// The server owns capacity once the `bookingCallable` flag is on: every
// book, cancel, promotion and renumber happens in one transaction here.
// Pushes are sent only after the transaction commits, because the callback
// runs again on every retry and a push inside it would be sent again.

type Tx = FirebaseFirestore.Transaction;

function sessionIdFrom(data: unknown): string {
  const sessionId = String((data as { sessionId?: unknown })?.sessionId ?? "").trim();
  if (!sessionId) {
    throw new HttpsError("invalid-argument", "Which class session?");
  }
  return sessionId;
}

/** The member's own document decides, read fresh on every call. */
async function assertMemberCanBook(uid: string): Promise<void> {
  const member = await db.collection(Collections.members).doc(uid).get();
  if (!memberCanBook(member.data(), Date.now())) {
    throw new HttpsError("permission-denied", LAPSED_ACTION_MESSAGE);
  }
}

function sessionTitle(data: Record<string, unknown> | undefined): string {
  const title = String(data?.classTitle ?? "").trim();
  return title || "your class";
}

/** A session's start time in ms, or null when it has none. */
function startsAtMillis(data: Record<string, unknown> | undefined): number | null {
  const startsAt = data?.startsAt as { toMillis?: () => number } | undefined;
  return typeof startsAt?.toMillis === "function" ? startsAt.toMillis() : null;
}

export const bookSession = onCall(async (request) => {
  // The member id comes from the token only; a memberId in the payload is
  // ignored, so nobody can book a place in someone else's name.
  const uid = requireSignedIn(request);
  const sessionId = sessionIdFrom(request.data);
  await assertMemberCanBook(uid);

  const sessionRef = db.collection(Collections.classSessions).doc(sessionId);
  const bookingRef = db.collection(Collections.bookings).doc(`${sessionId}_${uid}`);

  const outcome = await db.runTransaction(async (tx) => {
    const session = await tx.get(sessionRef);
    const existing = await tx.get(bookingRef);

    const data = session.data();
    if (!session.exists || !data || data.deletedAt != null) {
      throw new HttpsError("not-found", "That class is no longer scheduled.");
    }
    if (isSessionCancelled(data)) {
      throw new HttpsError("failed-precondition", SESSION_CANCELLED_MESSAGE);
    }
    const windowState = rsvpWindowState(startsAtMillis(data), Timestamp.now().toMillis());
    if (windowState === "not_open_yet") {
      throw new HttpsError(
        "failed-precondition",
        "RSVP opens 24 hours before start."
      );
    }
    if (windowState === "closed") {
      throw new HttpsError(
        "failed-precondition",
        "RSVP closed 15 minutes before start."
      );
    }
    if (existing.exists && isActiveStatus(existing.data()?.status)) {
      throw new HttpsError("already-exists", "You already have a place on this class.");
    }

    const counters = sessionCounters(data);
    const decision = decideBook(counters);

    const classId = typeof data.classId === "string" ? data.classId : "";
    let classData: Record<string, unknown> | undefined;
    if (classId) {
      // Read before any writes so all transaction reads happen up front.
      const classSnap = await tx.get(
        db.collection(Collections.groupClasses).doc(classId)
      );
      classData = classSnap.data();
    }

    const rawDuration = Number(data.durationMins ?? classData?.durationMins ?? 0);
    const summary = {
      startsAt: data.startsAt ?? null,
      classId,
      classTitle: String(data.classTitle ?? classData?.title ?? "").trim(),
      instructor: String(data.instructor ?? classData?.instructor ?? "").trim(),
      durationMins: Number.isFinite(rawDuration) ? Math.max(0, Math.round(rawDuration)) : 0,
      category: String(data.category ?? classData?.category ?? "").trim(),
    };

    // A cancelled row is decided again from today's counters, never
    // restored. promotionHandled is cleared so that, if the flag is turned
    // off later, the old trigger still promotes when this row is cancelled.
    const row = {
      sessionId,
      memberId: uid,
      status: decision.status,
      position: decision.position,
      ...summary,
      promotionHandled: FieldValue.delete(),
      reminderSentAt: FieldValue.delete(),
      promotedAt: FieldValue.delete(),
    };
    if (existing.exists) {
      tx.update(bookingRef, { ...row, ...onUpdate() });
    } else {
      tx.set(bookingRef, {
        sessionId,
        memberId: uid,
        status: decision.status,
        position: decision.position,
        ...summary,
        ...onCreate(uid),
      });
    }

    tx.update(sessionRef, {
      bookedCount: counters.bookedCount + decision.bookedDelta,
      waitlistCount: counters.waitlistCount + decision.waitlistDelta,
      ...onUpdate(),
    });

    return { decision, title: sessionTitle(data) };
  });

  // A waitlist join is not a booking, so it gets no confirmation.
  if (outcome.decision.status === "booked") {
    try {
      await pushToMember(
        uid,
        {
          title: "You're booked",
          body: `Your place in ${outcome.title} is confirmed.`,
        },
        { route: "/classes", type: "booking_confirmed", sessionId },
        { essential: true }
      );
    } catch (error) {
      logger.warn(`Booking confirmation push failed for ${uid}.`, error);
    }
  }

  return {
    status: outcome.decision.status,
    position: outcome.decision.position,
  };
});

/**
 * Cancels one member's row, then promotes or releases and renumbers, all
 * in the caller's transaction. Returns who was promoted, if anyone.
 *
 * Every read happens before the first write, as a transaction requires.
 */
async function releaseInTransaction(
  tx: Tx,
  sessionId: string,
  memberId: string,
  options?: { enforceWindow?: boolean }
): Promise<{ promoted: string | null; title: string }> {
  const sessionRef = db.collection(Collections.classSessions).doc(sessionId);
  const bookingRef = db.collection(Collections.bookings).doc(`${sessionId}_${memberId}`);

  const session = await tx.get(sessionRef);
  const booking = await tx.get(bookingRef);
  const queue = await tx.get(
    db
      .collection(Collections.bookings)
      .where("sessionId", "==", sessionId)
      .where("status", "==", "waitlisted")
      .orderBy("position")
      .limit(WAITLIST_RENUMBER_CAP + 1)
  );

  const title = sessionTitle(session.data());
  const status = booking.data()?.status;
  // Already gone: cancelling twice is not an error.
  if (!booking.exists || !isActiveStatus(status)) {
    return { promoted: null, title };
  }
  if (options?.enforceWindow && session.exists) {
    const windowState = rsvpWindowState(
      startsAtMillis(session.data()),
      Timestamp.now().toMillis()
    );
    if (windowState !== "open") {
      throw new HttpsError(
        "failed-precondition",
        windowState === "not_open_yet"
          ? "RSVP opens 24 hours before start."
          : "RSVP closed 15 minutes before start."
      );
    }
  }
  if (queue.size > WAITLIST_RENUMBER_CAP) {
    throw new HttpsError(
      "failed-precondition",
      "The waitlist is too long to update. Ask the desk for help."
    );
  }

  tx.update(bookingRef, {
    status: "cancelled",
    position: 0,
    promotionHandled: true,
    ...onUpdate(),
  });

  if (!session.exists) return { promoted: null, title };

  const counters = sessionCounters(session.data() ?? {});
  const others = queue.docs.filter((doc) => doc.id !== bookingRef.id);
  let promoted: string | null = null;
  let remaining = others;

  if (status === "booked") {
    if (others.length > 0 && !isSessionCancelled(session.data() ?? {})) {
      // The freed place passes straight to the head of the queue, so
      // bookedCount does not move.
      const head = others[0];
      tx.update(head.ref, {
        status: "booked",
        position: 0,
        promotedAt: FieldValue.serverTimestamp(),
        ...onUpdate(),
      });
      promoted = String(head.data().memberId ?? "") || null;
      remaining = others.slice(1);
    } else {
      tx.update(sessionRef, {
        bookedCount: Math.max(0, counters.bookedCount - 1),
        ...onUpdate(),
      });
    }
  }

  for (const change of renumber(
    remaining.map((doc) => ({ id: doc.id, position: Number(doc.data().position ?? 0) }))
  )) {
    tx.update(db.collection(Collections.bookings).doc(change.id), {
      position: change.position,
      ...onUpdate(),
    });
  }

  // The queue was read whole, so its length is the true count.
  if (status === "waitlisted" || promoted) {
    tx.update(sessionRef, { waitlistCount: remaining.length, ...onUpdate() });
  }

  return { promoted, title };
}

async function pushPromotion(memberId: string, sessionId: string, title: string) {
  try {
    const session = await db.collection(Collections.classSessions).doc(sessionId).get();
    await pushToMember(
      memberId,
      promotionCopy(title, startsAtMillis(session.data())),
      { route: "/classes/bookings", type: "booking_promoted", sessionId },
      { essential: true }
    );
  } catch (error) {
    logger.warn(`Promotion push failed for ${memberId}.`, error);
  }
}

/**
 * Gives one member's place back: cancels their row, promotes the head of
 * the waitlist or frees the place, and renumbers the queue, in one
 * transaction. The promoted member is pushed only after it commits.
 *
 * Shared by cancelBooking, removeMemberFromSession and deleteOwnAccount,
 * so every way a place is given up repairs the session the same way. The
 * row is marked `promotionHandled`, so onBookingCancelled does not promote
 * a second time. A row already cancelled is left as it is.
 */
export async function releaseBooking(
  sessionId: string,
  memberId: string,
  options?: { enforceWindow?: boolean }
): Promise<{ promoted: string | null }> {
  const { promoted, title } = await db.runTransaction((tx) =>
    releaseInTransaction(tx, sessionId, memberId, options)
  );
  if (promoted) await pushPromotion(promoted, sessionId, title);
  return { promoted };
}

export const cancelBooking = onCall(async (request) => {
  const uid = requireSignedIn(request);
  const sessionId = sessionIdFrom(request.data);
  await assertMemberCanBook(uid);

  await releaseBooking(sessionId, uid, { enforceWindow: true });
  return { ok: true };
});

export const removeMemberFromSession = onCall(async (request) => {
  requireSignedIn(request);
  assertBookingStaff(request.auth?.token.role);
  const sessionId = sessionIdFrom(request.data);
  const memberId = String(request.data?.memberId ?? "").trim();
  if (!memberId) throw new HttpsError("invalid-argument", "Which member?");

  await releaseBooking(sessionId, memberId);
  return { ok: true };
});

export const cancelSession = onCall(async (request) => {
  requireSignedIn(request);
  assertBookingStaff(request.auth?.token.role);
  const sessionId = sessionIdFrom(request.data);
  const sessionRef = db.collection(Collections.classSessions).doc(sessionId);

  const result = await db.runTransaction(async (tx) => {
    const session = await tx.get(sessionRef);
    if (!session.exists) {
      throw new HttpsError("not-found", "That session no longer exists.");
    }
    const active = await tx.get(
      db
        .collection(Collections.bookings)
        .where("sessionId", "==", sessionId)
        .where("status", "in", ["booked", "waitlisted"])
    );

    // Nobody is promoted: every row is cancelled and marked handled, so
    // the old trigger does not promote into a session that will not run.
    for (const doc of active.docs) {
      tx.update(doc.ref, {
        status: "cancelled",
        position: 0,
        promotionHandled: true,
        ...onUpdate(),
      });
    }
    tx.update(sessionRef, {
      status: "cancelled",
      bookedCount: 0,
      waitlistCount: 0,
      cancelledAt: FieldValue.serverTimestamp(),
      ...onUpdate(),
    });

    return {
      members: active.docs.map((doc) => String(doc.data().memberId ?? "")),
      title: sessionTitle(session.data()),
    };
  });

  for (const memberId of result.members.filter(Boolean)) {
    try {
      await pushToMember(
        memberId,
        {
          title: "Class cancelled",
          body: `${result.title} has been cancelled. Sorry for the change.`,
        },
        { route: "/classes", type: "session_cancelled", sessionId },
        { essential: true }
      );
    } catch (error) {
      logger.warn(`Session cancelled push failed for ${memberId}.`, error);
    }
  }

  return { cancelled: result.members.length };
});
