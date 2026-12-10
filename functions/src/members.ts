import { FieldValue, type Query } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import * as functionsV1 from "firebase-functions/v1";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import {
  DELETE_BATCH,
  PERSONAL_COLLECTIONS,
  memberTombstone,
} from "./account_deletion";
import { isActiveStatus } from "./booking_decision";
import { releaseBooking } from "./bookings";

import {
  buildReferralCode,
  derivePlanLabel,
  isProvisionedAccount,
  nextMemberNumber,
  parseLoginUpdate,
  parseMemberBodyProfile,
  sameStaffCard,
  staffCardFrom,
} from "./member_rules";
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
import {
  removeLeaderboardEntriesForMember,
  statsFromDoc,
  syncLeaderboardForMember,
} from "./stats";
import { istMonthKey } from "./stats_rules";

/**
 * Completes an admin-created account, and removes any other.
 *
 * Members are created only by an admin, through createMember (or a staff
 * tool), which writes `member_invites/{uid}` before the Auth user exists.
 * Any other new Auth user is a self sign-up — the Auth REST API accepts one
 * with nothing but the public API key — and is deleted here, before it is
 * given a claim or a document.
 *
 * Firebase console "Add user" counts as a self sign-up too: create staff
 * with `functions/tools/create-staff.js` instead.
 */
export const onMemberCreate = functionsV1.auth.user().onCreate(async (user) => {
  const ref = db.collection(Collections.members).doc(user.uid);

  const [invite, existingMember] = await Promise.all([
    db.collection(Collections.memberInvites).doc(user.uid).get(),
    ref.get(),
  ]);
  if (!isProvisionedAccount({ hasInvite: invite.exists, hasMemberDoc: existingMember.exists })) {
    logger.warn(
      `Deleted self-registered account ${user.uid}: members are created by an admin only.`
    );
    await auth.deleteUser(user.uid).catch((error: { code?: string }) => {
      if (error.code !== "auth/user-not-found") throw error;
    });
    return;
  }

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
        notificationPrefs: { reminders: true, announcements: true, leaderboard: true },
        preferredUnit: "kg",
        themeMode: "dark",
        showOnLeaderboard: false,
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
    if (!data.notificationPrefs || typeof data.notificationPrefs !== "object") {
      const fallback = data.notificationsEnabled !== false;
      defaults.notificationPrefs = {
        reminders: fallback,
        announcements: fallback,
        leaderboard: fallback,
      };
    }
    if (!Array.isArray(data.fcmTokens)) defaults.fcmTokens = [];
    if (!data.preferredUnit) defaults.preferredUnit = "kg";
    if (!data.themeMode) defaults.themeMode = "dark";
    if (data.showOnLeaderboard === undefined) defaults.showOnLeaderboard = false;
    if (Object.keys(defaults).length > 0) {
      tx.set(ref, { ...defaults, ...onUpdate() }, { merge: true });
    }
  });

  // Read fresh, not from the event: the event carries the user as created,
  // and createMember or create-staff may have set the role since. Setting
  // "member" over a staff tool's "admin" would demote the new admin.
  const current = await auth.getUser(user.uid);
  const claims = (current.customClaims ?? {}) as { role?: Role };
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
 * Creates a member account and returns the invite text. Admin only: no
 * member, and no trainer, can create an account.
 *
 * The invite marker is written before the Auth user, under a uid chosen
 * here, so onMemberCreate can tell this account from a self sign-up.
 */
export const createMember = onCall(async (request) => {
  const trainerId = requireRole(request, "admin");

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

  const body = parseMemberBodyProfile({
    goal: request.data?.goal,
    heightCm: request.data?.heightCm,
    weight: request.data?.weight,
    preferredUnit: request.data?.preferredUnit,
  });
  if (!body.ok) {
    throw new HttpsError("invalid-argument", body.message);
  }

  const uid = db.collection(Collections.members).doc().id;
  const inviteRef = db.collection(Collections.memberInvites).doc(uid);
  await inviteRef.set({ createdBy: trainerId, createdAt: FieldValue.serverTimestamp() });

  let user;
  try {
    user = await auth.createUser({
      uid,
      displayName: name,
      email,
      phoneNumber: phone,
      password,
    });
  } catch (error) {
    await inviteRef.delete().catch(() => undefined);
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

  const countersRef = db.collection(Collections.config).doc("counters");
  const memberNumber = await db.runTransaction(async (tx) => {
    const snap = await tx.get(countersRef);
    const allocated = nextMemberNumber(snap.data()?.memberNumber);
    tx.set(countersRef, { memberNumber: allocated, ...onUpdate() }, { merge: true });
    return allocated;
  });

  const referralCode = buildReferralCode(name, memberNumber);
  const planLabel = derivePlanLabel(request.data?.planLabel, null, null);
  const { goal, heightCm, weightKg, preferredUnit } = body.profile;
  const member = {
    name,
    email: email ?? "",
    phone: phone ?? null,
    role: "member" as const,
    membershipStatus: "active" as const,
    joinedAt: FieldValue.serverTimestamp(),
    memberNumber,
    planLabel,
    referralCode,
    goal,
    gender: request.data?.gender ? String(request.data.gender) : null,
    age: request.data?.age == null ? null : Number(request.data.age),
    heightCm,
    currentWeight: weightKg,
    trainerId,
    trainerName,
    emergencyContact: null,
    notificationsEnabled: true,
    notificationPrefs: { reminders: true, announcements: true, leaderboard: true },
    preferredUnit,
    themeMode: "dark",
    showOnLeaderboard: false,
    // Height, weight, and goal were entered by the admin, so the app
    // skips the body screen and opens on Home after the password change.
    profileCompletedAt: FieldValue.serverTimestamp(),
    fcmTokens: [],
    // The admin chose this password and it is in the invite text, so the
    // app makes the member replace it at first sign-in. Phone-only
    // accounts sign in by code and have no password to replace.
    mustChangePassword: Boolean(email),
    ...onCreate(trainerId),
  };

  await db.collection(Collections.members).doc(user.uid).set(member, { merge: true });

  await db.collection(Collections.measurements).add({
    memberId: user.uid,
    weight: weightKg,
    notes: "Joining weight",
    measuredAt: FieldValue.serverTimestamp(),
    ...onCreate(trainerId),
  });

  const signInWith = email ?? phone;
  const inviteText = [
    `Hi ${name}, welcome to Deep Fitness!`,
    "",
    "Your account is ready. Download the app and sign in with:",
    `  ${signInWith}`,
    `  Password: ${password}`,
    "",
    "Your height, weight, and goal are already on your profile.",
    "Change your password after your first sign-in.",
    `See you at the gym — ${trainerName}`,
  ].join("\n");

  return {
    member: {
      id: user.uid,
      memberNumber,
      planLabel,
      referralCode,
      name,
      email: email ?? "",
      phone: phone ?? null,
      goal: member.goal,
      heightCm: member.heightCm,
      weight: weightKg,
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
 * Lets an admin change a member's sign-in email and/or password.
 *
 * Passwords are never stored or returned: Firebase Auth keeps only a hash,
 * so the admin sees the new password only while setting it. A new password
 * signs the member out on every device, and by default asks them to choose
 * their own at next sign-in (`mustChangePassword`).
 */
export const updateMemberLogin = onCall(async (request) => {
  const adminUid = requireRole(request, "admin");
  const parsed = parseLoginUpdate(request.data);
  if (!parsed.ok) throw new HttpsError("invalid-argument", parsed.message);
  const { uid, email, password, requirePasswordChange } = parsed.update;

  if (uid === adminUid) {
    throw new HttpsError(
      "failed-precondition",
      "Change your own sign-in from your account, not from the member list."
    );
  }

  const ref = db.collection(Collections.members).doc(uid);
  const snap = await ref.get();
  const member = snap.data();
  if (!snap.exists || !member || member.deletedAt != null) {
    throw new HttpsError("not-found", "That member no longer exists.");
  }
  if (member.role !== "member") {
    throw new HttpsError(
      "failed-precondition",
      "Only member logins can be changed here."
    );
  }

  try {
    await auth.updateUser(uid, {
      ...(email ? { email } : {}),
      ...(password ? { password } : {}),
    });
  } catch (error) {
    const code = (error as { code?: string }).code;
    if (code === "auth/email-already-exists") {
      throw new HttpsError("already-exists", "Another account already uses that email.");
    }
    if (code === "auth/invalid-email") {
      throw new HttpsError("invalid-argument", "Enter a valid email address.");
    }
    if (code === "auth/invalid-password") {
      throw new HttpsError("invalid-argument", "Choose a password of at least six characters.");
    }
    if (code === "auth/user-not-found") {
      throw new HttpsError("not-found", "This member has no sign-in account.");
    }
    throw error;
  }

  if (password) {
    // Old sessions end: the member signs in again with the new password.
    await auth.revokeRefreshTokens(uid);
  }

  await ref.update({
    ...(email ? { email } : {}),
    ...(password ? { mustChangePassword: requirePasswordChange } : {}),
    updatedBy: adminUid,
    ...onUpdate(),
  });

  // Which parts changed, never the values.
  logger.info(`Login updated for ${uid} by ${adminUid}.`, {
    email: Boolean(email),
    password: Boolean(password),
  });
  return { updated: true, email: email ?? null };
});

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
  await db.collection(Collections.memberStats).doc(uid).delete();
  counts.leaderboard_entries = await removeLeaderboardEntriesForMember(uid);
  await db.collection(Collections.staffDirectory).doc(uid).delete();

  try {
    // Loaded here, not at the top: the Storage client is heavy, and every
    // function's cold start (and the deploy's 10 s load check) pays for
    // a top-level import.
    const { getStorage } = await import("firebase-admin/storage");
    await getStorage()
      .bucket()
      .deleteFiles({ prefix: `members/${uid}/` });
  } catch (error) {
    // No photo is not a failure; anything else is logged and the account
    // is still closed, since the photo is unreachable once the user is.
    logger.warn(`Member storage removal for ${uid} failed.`, error);
  }

  await db
    .collection(Collections.members)
    .doc(uid)
    .set(
      { ...memberTombstone(FieldValue.serverTimestamp()), ...onUpdate() },
      { merge: true }
    );
  await db.collection(Collections.memberInvites).doc(uid).delete();

  await auth.deleteUser(uid).catch((error: { code?: string }) => {
    if (error.code !== "auth/user-not-found") throw error;
  });

  logger.info(`Account ${uid} deleted.`, counts);
  return { deleted: true };
});

/**
 * Keeps `staff_directory/{uid}` mirrored from trainer/admin `members/{uid}`
 * documents, and keeps leaderboard entries synchronized with `name`,
 * `trainerName`, and `showOnLeaderboard`.
 */
export const onMemberProfileChanged = onDocumentWritten(
  `${Collections.members}/{uid}`,
  async (event) => {
    const uid = event.params.uid;
    const before = event.data?.before.data();
    const after = event.data?.after.data();

    const prevCard = staffCardFrom(before);
    const nextCard = staffCardFrom(after);
    const staffRef = db.collection(Collections.staffDirectory).doc(uid);

    if (nextCard) {
      if (!sameStaffCard(prevCard, nextCard)) {
        await staffRef.set({ ...nextCard, ...onUpdate() }, { merge: true });
      }
    } else if (prevCard) {
      await staffRef.delete().catch((error: { code?: string }) => {
        logger.warn(`Staff directory delete failed for ${uid}.`, error);
      });
    }

    if (!after || after.deletedAt != null || after.showOnLeaderboard !== true) {
      if (before?.showOnLeaderboard === true) {
        await removeLeaderboardEntriesForMember(uid);
      }
      return;
    }

    const displayChanged =
      before?.showOnLeaderboard !== true ||
      before?.name !== after.name ||
      before?.trainerName !== after.trainerName;
    if (!displayChanged) return;

    const statsSnap = await db.collection(Collections.memberStats).doc(uid).get();
    if (!statsSnap.exists) return;

    const stats = statsFromDoc(statsSnap.data(), istMonthKey(Date.now()));
    await syncLeaderboardForMember({
      memberId: uid,
      memberData: after,
      stats,
    });
  }
);
