import { FieldValue, type Query } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import * as functionsV1 from "firebase-functions/v1";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import {
  DELETE_BATCH,
  PERSONAL_COLLECTIONS,
  memberTombstone,
} from "./account_deletion";
import { isActiveStatus } from "./booking_decision";
import { releaseBooking } from "./bookings";

import {
  auth,
  Collections,
  db,
  onCreate,
  onUpdate,
  requireRole,
  requireSignedIn,
  type Role,
} from "./shared";

/**
 * Creates the member document and sets the default role claim.
 *
 * The role is a custom claim and never a field the client can write, so this
 * is the only place a brand-new account gets one.
 */
export const onMemberCreate = functionsV1.auth.user().onCreate(async (user) => {
  const ref = db.collection(Collections.members).doc(user.uid);

  // The client may write name/phone/email first (it cannot write the
  // protected fields), so this runs in a transaction: a document written a
  // moment earlier is completed, never overwritten.
  await db.runTransaction(async (tx) => {
    const existing = await tx.get(ref);

    if (!existing.exists) {
      tx.set(ref, {
        name: user.displayName ?? "",
        email: user.email ?? "",
        phone: user.phoneNumber ?? null,
        photoUrl: user.photoURL ?? null,
        role: "member",
        membershipStatus: "active",
        joinedAt: FieldValue.serverTimestamp(),
        notificationsEnabled: true,
        preferredUnit: "kg",
        fcmTokens: [],
        ...onCreate(user.uid),
      });
      return;
    }

    const data = existing.data() ?? {};
    const defaults: Record<string, unknown> = {};
    if (!data.membershipStatus) defaults.membershipStatus = "active";
    if (!data.role) defaults.role = "member";
    if (!data.joinedAt) defaults.joinedAt = FieldValue.serverTimestamp();
    if (!data.createdAt) defaults.createdAt = FieldValue.serverTimestamp();
    if (data.createdBy === undefined) defaults.createdBy = user.uid;
    if (data.deletedAt === undefined) defaults.deletedAt = null;
    if (data.notificationsEnabled === undefined) {
      defaults.notificationsEnabled = true;
    }
    if (!Array.isArray(data.fcmTokens)) defaults.fcmTokens = [];
    if (!data.preferredUnit) defaults.preferredUnit = "kg";
    if (Object.keys(defaults).length > 0) {
      tx.set(ref, { ...defaults, ...onUpdate() }, { merge: true });
    }
  });

  const claims = (user.customClaims ?? {}) as { role?: Role };
  if (!claims.role) {
    await auth.setCustomUserClaims(user.uid, { role: "member" });
  }
});

/**
 * Sets a custom claim. The only way a role ever changes.
 */
export const setUserRole = onCall(async (request) => {
  requireRole(request, "admin");

  const uid = String(request.data?.uid ?? "");
  const role = String(request.data?.role ?? "") as Role;

  if (!uid) {
    throw new HttpsError("invalid-argument", "Pass the user's uid.");
  }
  if (!["member", "trainer", "admin"].includes(role)) {
    throw new HttpsError("invalid-argument", "That is not a known role.");
  }

  await auth.setCustomUserClaims(uid, { role });

  // Mirrored onto the document for the UI only; the claim stays the authority.
  await db
    .collection(Collections.members)
    .doc(uid)
    .set({ role, ...onUpdate() }, { merge: true });

  // Forces the next client token refresh to pick up the new claim.
  await auth.revokeRefreshTokens(uid);

  return { uid, role };
});

/**
 * Creates a member account on a trainer's behalf and returns the invite text.
 *
 * Privileged: the client has no business creating another user's auth record,
 * so this never runs on the device.
 */
export const createMember = onCall(async (request) => {
  const trainerId = requireRole(request, "trainer", "admin");

  const name = String(request.data?.name ?? "").trim();
  const email = request.data?.email
    ? String(request.data.email).trim()
    : undefined;
  const phone = request.data?.phone
    ? String(request.data.phone).trim()
    : undefined;
  const password = String(request.data?.password ?? "");

  if (!name) {
    throw new HttpsError("invalid-argument", "A name is required.");
  }
  if (!email && !phone) {
    throw new HttpsError(
      "invalid-argument",
      "Give the member an email address or a phone number."
    );
  }
  if (password.length < 6) {
    throw new HttpsError(
      "invalid-argument",
      "Choose a password of at least six characters."
    );
  }

  let user;
  try {
    user = await auth.createUser({
      displayName: name,
      email,
      phoneNumber: phone,
      password,
    });
  } catch (error) {
    const code = (error as { code?: string }).code;
    if (
      code === "auth/email-already-exists" ||
      code === "auth/phone-number-already-exists"
    ) {
      throw new HttpsError(
        "already-exists",
        "An account already uses those details."
      );
    }
    throw new HttpsError("internal", "Could not create that member.");
  }

  await auth.setCustomUserClaims(user.uid, { role: "member" });

  const trainerDoc = await db
    .collection(Collections.members)
    .doc(trainerId)
    .get();
  const trainerName = String(trainerDoc.data()?.name ?? "your trainer");

  const weight = Number(request.data?.weight ?? 0);
  const member = {
    name,
    email: email ?? "",
    phone: phone ?? null,
    role: "member" as const,
    membershipStatus: "active" as const,
    joinedAt: FieldValue.serverTimestamp(),
    goal: String(request.data?.goal ?? "Fitness"),
    gender: request.data?.gender ? String(request.data.gender) : null,
    age: request.data?.age == null ? null : Number(request.data.age),
    heightCm: Number(request.data?.heightCm ?? 0),
    currentWeight: weight,
    trainerId,
    trainerName,
    notificationsEnabled: true,
    preferredUnit: "kg",
    fcmTokens: [],
    ...onCreate(trainerId),
  };

  await db.collection(Collections.members).doc(user.uid).set(member);

  if (weight > 0) {
    await db.collection("measurements").add({
      memberId: user.uid,
      weight,
      notes: "Joining weight",
      measuredAt: FieldValue.serverTimestamp(),
      ...onCreate(trainerId),
    });
  }

  const signInWith = email ?? phone;
  const inviteText = [
    `Hi ${name}, welcome to Deep Fitness!`,
    "",
    "Your account is ready. Download the app and sign in with:",
    `  ${signInWith}`,
    `  Password: ${password}`,
    "",
    "Change your password after your first sign-in.",
    `See you at the gym — ${trainerName}`,
  ].join("\n");

  return {
    member: {
      id: user.uid,
      name,
      email: email ?? "",
      phone: phone ?? null,
      goal: member.goal,
      heightCm: member.heightCm,
      weight,
      trainerName,
    },
    inviteText,
  };
});

/** Deletes everything a query matches, a batch at a time. */
async function deleteAll(query: Query): Promise<number> {
  let deleted = 0;
  for (;;) {
    const page = await query.limit(DELETE_BATCH).get();
    if (page.empty) return deleted;
    const batch = db.batch();
    for (const doc of page.docs) batch.delete(doc.ref);
    await batch.commit();
    deleted += page.size;
  }
}

/**
 * Deletes the caller's own account and personal data, at once.
 *
 * Takes no arguments: the only uid is the caller's, from the token, so it
 * can never delete anyone else. The order matters:
 *
 * 1. Refresh tokens are revoked, so no new ID token is issued.
 * 2. Every booking gives its place back through releaseBooking (the
 *    waitlist is promoted and renumbered, the promoted member pushed after
 *    commit), and only then is the row deleted. A raw delete of an active
 *    row would leave a place taken by nobody.
 * 3. The member's other rows go: logs, assigned plans with their progress,
 *    measurements, RSVPs, inbox, video reports.
 * 4. The profile photo is removed from Storage.
 * 5. The member document is overwritten (see memberTombstone), not deleted.
 * 6. The Auth user is deleted, which frees the email to register again.
 *
 * Re-running after a failure part-way is safe: every step skips what is
 * already gone. Staff accounts are not closed this way, so the gym cannot
 * lose its last admin from a phone.
 */
export const deleteOwnAccount = onCall(async (request) => {
  const uid = requireSignedIn(request);
  const role = request.auth?.token.role;
  if (role === "admin" || role === "trainer") {
    throw new HttpsError(
      "failed-precondition",
      "Staff accounts are closed by an admin from the dashboard."
    );
  }

  await auth.revokeRefreshTokens(uid).catch((error: { code?: string }) => {
    if (error.code !== "auth/user-not-found") throw error;
  });

  const bookings = await db
    .collection(Collections.bookings)
    .where("memberId", "==", uid)
    .get();
  for (const doc of bookings.docs) {
    const data = doc.data();
    const sessionId = String(data.sessionId ?? "");
    if (isActiveStatus(data.status) && sessionId) {
      await releaseBooking(sessionId, uid);
      // Never the only write to an active row: if the release did not
      // take (a row under an unexpected id), stop rather than leave a
      // place held by nobody.
      const after = await doc.ref.get();
      if (after.exists && isActiveStatus(after.data()?.status)) {
        logger.error(`Booking ${doc.id} did not release; account not deleted.`);
        throw new HttpsError(
          "internal",
          "Could not give back a class place. Nothing else was deleted; try again."
        );
      }
    }
    await doc.ref.delete();
  }

  const plans = await db
    .collection(Collections.assignedPlans)
    .where("memberId", "==", uid)
    .get();
  for (const plan of plans.docs) {
    // Takes the progress subcollection with it.
    await db.recursiveDelete(plan.ref);
  }

  const counts: Record<string, number> = {
    bookings: bookings.size,
    assigned_plans: plans.size,
  };
  for (const name of PERSONAL_COLLECTIONS) {
    counts[name] = await deleteAll(
      db.collection(name).where("memberId", "==", uid)
    );
  }

  try {
    // Loaded here, not at the top: the Storage client is heavy, and every
    // function's cold start (and the deploy's 10 s load check) pays for
    // a top-level import.
    const { getStorage } = await import("firebase-admin/storage");
    await getStorage()
      .bucket()
      .deleteFiles({ prefix: `members/${uid}/profile/` });
  } catch (error) {
    // No photo is not a failure; anything else is logged and the account
    // is still closed, since the photo is unreachable once the user is.
    logger.warn(`Profile photo removal for ${uid} failed.`, error);
  }

  await db
    .collection(Collections.members)
    .doc(uid)
    .set(
      { ...memberTombstone(FieldValue.serverTimestamp()), ...onUpdate() },
      { merge: true }
    );

  await auth.deleteUser(uid).catch((error: { code?: string }) => {
    if (error.code !== "auth/user-not-found") throw error;
  });

  logger.info(`Account ${uid} deleted.`, counts);
  return { deleted: true };
});
