import { timingSafeEqual } from "node:crypto";
import { FieldValue, Timestamp, type Query } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import * as functionsV1 from "firebase-functions/v1";
import { defineSecret } from "firebase-functions/params";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { HttpsError, onCall, onRequest } from "firebase-functions/v2/https";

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

const erpSyncSecret = defineSecret("ERP_SYNC_SECRET");

interface ProvisionMemberInput {
  actorId: string;
  actorName: string;
  name: string;
  email?: string;
  phone?: string;
  password: string;
  goal: unknown;
  heightCm: unknown;
  weight: unknown;
  preferredUnit: unknown;
  planLabel?: unknown;
  expiryDate?: Date | null;
  gender?: string | null;
  age?: number | null;
  photoUrl?: string | null;
  emergencyContact?: { name: string; relationship: string; phone: string } | null;
  erpGymId?: string | null;
  erpMemberId?: string | null;
}

async function provisionMemberAccount(input: ProvisionMemberInput) {
  const name = input.name.trim();
  const email = input.email?.trim() || undefined;
  const phone = input.phone?.trim() || undefined;
  const password = input.password;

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
    goal: input.goal,
    heightCm: input.heightCm,
    weight: input.weight,
    preferredUnit: input.preferredUnit,
  });
  if (!body.ok) {
    throw new HttpsError("invalid-argument", body.message);
  }

  const uid = db.collection(Collections.members).doc().id;
  const inviteRef = db.collection(Collections.memberInvites).doc(uid);
  await inviteRef.set({
    createdBy: input.actorId,
    createdAt: FieldValue.serverTimestamp(),
  });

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

  const countersRef = db.collection(Collections.config).doc("counters");
  const memberNumber = await db.runTransaction(async (tx) => {
    const snap = await tx.get(countersRef);
    const allocated = nextMemberNumber(snap.data()?.memberNumber);
    tx.set(countersRef, { memberNumber: allocated, ...onUpdate() }, { merge: true });
    return allocated;
  });

  const referralCode = buildReferralCode(name, memberNumber);
  const planLabel = derivePlanLabel(input.planLabel, null, null);
  const { goal, heightCm, weightKg, preferredUnit } = body.profile;
  const member: Record<string, unknown> = {
    name,
    email: email ?? "",
    phone: phone ?? null,
    role: "member" as const,
    membershipStatus: "active" as const,
    joinedAt: FieldValue.serverTimestamp(),
    ...(input.expiryDate ? { expiryDate: Timestamp.fromDate(input.expiryDate) } : {}),
    ...(input.photoUrl ? { photoUrl: input.photoUrl } : {}),
    memberNumber,
    planLabel,
    referralCode,
    goal,
    gender: input.gender ? String(input.gender) : null,
    age: input.age == null ? null : Number(input.age),
    heightCm,
    currentWeight: weightKg,
    trainerId: input.actorId,
    trainerName: input.actorName,
    emergencyContact: input.emergencyContact ?? null,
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
    ...(input.erpGymId ? { erpGymId: input.erpGymId } : {}),
    ...(input.erpMemberId ? { erpMemberId: input.erpMemberId } : {}),
    ...onCreate(input.actorId),
  };

  await db.collection(Collections.members).doc(user.uid).set(member, { merge: true });

  await db.collection(Collections.measurements).add({
    memberId: user.uid,
    weight: weightKg,
    notes: "Joining weight",
    measuredAt: FieldValue.serverTimestamp(),
    ...onCreate(input.actorId),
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
    `See you at the gym — ${input.actorName}`,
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
      goal,
      heightCm,
      weight: weightKg,
      trainerName: input.actorName,
    },
    inviteText,
  };
}

/**
 * Creates a member account and returns the invite text. Admin only: no
 * member, and no trainer, can create an account.
 *
 * The invite marker is written before the Auth user, under a uid chosen
 * here, so onMemberCreate can tell this account from a self sign-up.
 */
export const createMember = onCall(async (request) => {
  const trainerId = requireRole(request, "admin");
  const trainerDoc = await db
    .collection(Collections.members)
    .doc(trainerId)
    .get();
  const trainerName = String(trainerDoc.data()?.name ?? "your trainer");

  return provisionMemberAccount({
    actorId: trainerId,
    actorName: trainerName,
    name: String(request.data?.name ?? ""),
    email: request.data?.email ? String(request.data.email) : undefined,
    phone: request.data?.phone ? String(request.data.phone) : undefined,
    password: String(request.data?.password ?? ""),
    goal: request.data?.goal,
    heightCm: request.data?.heightCm,
    weight: request.data?.weight,
    preferredUnit: request.data?.preferredUnit,
    planLabel: request.data?.planLabel,
    gender: request.data?.gender ? String(request.data.gender) : null,
    age: request.data?.age == null ? null : Number(request.data.age),
  });
});

function normalizeOptionalE164(raw: unknown): string | undefined {
  const trimmed = typeof raw === "string" ? raw.trim() : "";
  if (!trimmed) return undefined;
  const cleaned = trimmed.replace(/[\s\-()]/g, "");
  if (/^\+[1-9]\d{6,14}$/.test(cleaned)) return cleaned;
  if (/^\d{10}$/.test(cleaned)) return `+91${cleaned}`;
  if (/^0\d{10}$/.test(cleaned)) return `+91${cleaned.slice(1)}`;
  throw new HttpsError(
    "invalid-argument",
    "Enter a valid 10-digit mobile number or +country format."
  );
}

function parseOptionalExpiryDate(raw: unknown): Date | null {
  if (typeof raw !== "string" || !raw.trim()) return null;
  const parsed = new Date(raw.trim());
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

function secretsMatch(provided: string, expected: string): boolean {
  const a = Buffer.from(provided);
  const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}

/**
 * Provisions a Deep Fitness app member account when an admin creates a member
 * in the ERP portal. Protected by `ERP_SYNC_SECRET` via `x-erp-sync-secret`.
 */
export const syncErpMember = onRequest(
  { secrets: [erpSyncSecret] },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "Method not allowed" });
      return;
    }

    const expected = erpSyncSecret.value();
    const provided = req.header("x-erp-sync-secret") ?? "";
    if (!expected || !provided || !secretsMatch(provided, expected)) {
      res.status(401).json({ error: "Unauthorized" });
      return;
    }

    const body =
      req.body && typeof req.body === "object"
        ? (req.body as Record<string, unknown>)
        : {};

    try {
      const phone = normalizeOptionalE164(body.phone);
      const expiryDate = parseOptionalExpiryDate(body.expiryDate);
      const rawEmergency =
        typeof body.emergencyContact === "string" && body.emergencyContact.trim()
          ? {
              name: body.emergencyContact.trim(),
              relationship: "",
              phone: "",
            }
          : null;

      const result = await provisionMemberAccount({
        actorId: String(body.actorId ?? "erp-admin"),
        actorName: String(body.actorName ?? "Deep Fitness Admin"),
        name: String(body.name ?? ""),
        email: body.email ? String(body.email) : undefined,
        phone,
        password: String(body.password ?? ""),
        goal: body.goal,
        heightCm: body.heightCm,
        weight: body.weight,
        preferredUnit: body.preferredUnit ?? "kg",
        planLabel: body.planLabel,
        expiryDate,
        gender: body.gender ? String(body.gender) : null,
        photoUrl: body.photoUrl ? String(body.photoUrl) : null,
        emergencyContact: rawEmergency,
        erpGymId: body.erpGymId ? String(body.erpGymId) : null,
        erpMemberId: body.erpMemberId ? String(body.erpMemberId) : null,
      });

      res.status(200).json({ ok: true, ...result });
    } catch (err) {
      if (err instanceof HttpsError) {
        const status =
          err.code === "already-exists"
            ? 409
            : err.code === "invalid-argument"
              ? 400
              : 500;
        res.status(status).json({ error: err.message, code: err.code });
        return;
      }
      logger.error("syncErpMember failed", err);
      res.status(500).json({ error: "Could not sync member to app." });
    }
  }
);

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

async function purgeMemberDataAndAuth(uid: string): Promise<Record<string, number>> {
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

  return counts;
}

/**
 * Deletes the caller's own account and personal data, at once.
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

  const counts = await purgeMemberDataAndAuth(uid);
  logger.info(`Account ${uid} deleted.`, counts);
  return { deleted: true };
});

/**
 * Allows an admin to permanently delete a member account and all of its
 * personal data from the dashboard.
 */
export const deleteMember = onCall(async (request) => {
  const adminUid = requireRole(request, "admin");
  const uid = String(request.data?.uid ?? "").trim();
  if (!uid) {
    throw new HttpsError("invalid-argument", "Pass the member's uid.");
  }
  if (uid === adminUid) {
    throw new HttpsError(
      "failed-precondition",
      "You cannot delete your own account from the member list."
    );
  }

  const snap = await db.collection(Collections.members).doc(uid).get();
  const member = snap.data();
  if (!snap.exists || !member || member.deletedAt != null) {
    throw new HttpsError("not-found", "That member no longer exists.");
  }
  if (member.role !== "member") {
    throw new HttpsError(
      "failed-precondition",
      "Only member accounts can be deleted here."
    );
  }

  const counts = await purgeMemberDataAndAuth(uid);
  logger.info(`Member ${uid} deleted by admin ${adminUid}.`, counts);
  return { deleted: true, uid };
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
