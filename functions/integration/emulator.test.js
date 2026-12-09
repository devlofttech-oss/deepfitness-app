/**
 * Emulator integration tests: the deployed triggers and callables, run for
 * real against the Auth, Firestore and Functions emulators.
 *
 * Run from functions/:  npm run test:integration
 * (builds lib/, then `firebase emulators:exec` under the offline
 * `demo-deepfitness` project, so nothing can reach the live project.)
 *
 * The pure decisions behind each trigger are unit-tested in src/*.test.ts;
 * these check the wiring: that the trigger fires, reads the right docs and
 * writes the right result.
 */

"use strict";

const assert = require("node:assert/strict");
const { test, before } = require("node:test");
const admin = require("firebase-admin");

const { PERSONAL_COLLECTIONS } = require("../lib/account_deletion.js");

const PROJECT_ID = process.env.GCLOUD_PROJECT || "demo-deepfitness";
assert.ok(
  PROJECT_ID.startsWith("demo-"),
  "Integration tests only run against a demo- project."
);
assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "Firestore emulator not running.");
assert.ok(process.env.FIREBASE_AUTH_EMULATOR_HOST, "Auth emulator not running.");

admin.initializeApp({ projectId: PROJECT_ID });
const db = admin.firestore();
const auth = admin.auth();
const { FieldValue, Timestamp } = admin.firestore;

const FUNCTIONS_HOST =
  process.env.FUNCTIONS_EMULATOR_HOST || "127.0.0.1:5001";
const REGION = "us-central1";

/** Polls [read] until [ok] holds, or fails after [ms]. */
// Generous: the emulator runs triggers one at a time with a cold start
// each, so an earlier test's deletes can queue ahead of this one's trigger.
async function waitFor(label, read, ok = (v) => Boolean(v), ms = 120_000) {
  const deadline = Date.now() + ms;
  let last;
  while (Date.now() < deadline) {
    last = await read();
    if (ok(last)) return last;
    await new Promise((r) => setTimeout(r, 250));
  }
  assert.fail(`Timed out waiting for ${label}; last value: ${JSON.stringify(last)}`);
}

async function userExists(uid) {
  try {
    await auth.getUser(uid);
    return true;
  } catch (error) {
    if (error.code === "auth/user-not-found") return false;
    throw error;
  }
}

/** An admin-provisioned member: invite marker first, as createMember does. */
async function provisionMember(uid, extra = {}) {
  await db.doc(`member_invites/${uid}`).set({ createdAt: FieldValue.serverTimestamp() });
  await auth.createUser({
    uid,
    email: `${uid}@example.test`,
    password: "integration-pass-1",
    displayName: extra.name ?? uid,
  });
  await auth.setCustomUserClaims(uid, { role: "member" });
  await waitFor(`members/${uid}`, async () => (await db.doc(`members/${uid}`).get()).exists);
  if (Object.keys(extra).length > 0) {
    await db.doc(`members/${uid}`).set(extra, { merge: true });
  }
}

async function idTokenFor(uid) {
  const res = await fetch(
    `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email: `${uid}@example.test`,
        password: "integration-pass-1",
        returnSecureToken: true,
      }),
    }
  );
  const body = await res.json();
  assert.ok(body.idToken, `Sign-in failed: ${JSON.stringify(body)}`);
  return body.idToken;
}

async function callAs(uid, name, data = {}) {
  const res = await fetch(`http://${FUNCTIONS_HOST}/${PROJECT_ID}/${REGION}/${name}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${await idTokenFor(uid)}`,
    },
    body: JSON.stringify({ data }),
  });
  return { status: res.status, body: await res.json() };
}

before(async () => {
  // The functions emulator loads lazily; the first trigger can take a while.
  await waitFor(
    "functions emulator",
    async () => {
      try {
        const res = await fetch(`http://${FUNCTIONS_HOST}/`);
        return res.status > 0;
      } catch {
        return false;
      }
    }
  );
});

test("a self sign-up is deleted, an admin-provisioned account is kept", async () => {
  await auth.createUser({ uid: "self-signup", email: "self@example.test" });
  await waitFor("self sign-up removal", () => userExists("self-signup"), (v) => v === false);
  assert.equal((await db.doc("members/self-signup").get()).exists, false);

  await provisionMember("provisioned-1");
  assert.equal(await userExists("provisioned-1"), true);
  const member = (await db.doc("members/provisioned-1").get()).data();
  assert.equal(member.role, "member");
  assert.equal(member.membershipStatus, "active");
});

test("a replayed completion-log trigger does not count the log twice", async () => {
  const memberId = "stats-member";
  await db.doc(`members/${memberId}`).set({
    name: "Stats Member",
    role: "member",
    membershipStatus: "active",
    showOnLeaderboard: false,
    fcmTokens: [],
    deletedAt: null,
  });
  const log = (volumeKg) => ({
    memberId,
    exerciseName: "Squat",
    skipped: false,
    setsDone: 3,
    repsDone: 10,
    volumeKg,
    completedAt: Timestamp.now(),
    deletedAt: null,
  });
  const applied = (id) => async () =>
    (await db.doc(`completion_logs/${id}`).get()).data()?.statsAppliedAt != null;

  await db.doc("completion_logs/log-a").set(log(100));
  await waitFor("log-a applied", applied("log-a"));
  const stats = async () => (await db.doc(`member_stats/${memberId}`).get()).data();
  assert.equal((await stats()).totalVolumeKg, 100);

  // Replay: the same document arriving again, as a retried event delivers
  // it, already carrying its statsAppliedAt.
  const applyOnce = (await db.doc("completion_logs/log-a").get()).data();
  await db.doc("completion_logs/log-a").delete();
  await db.doc("completion_logs/log-a").set(applyOnce);

  // A fresh log is the marker that the replayed trigger has had its turn.
  await db.doc("completion_logs/log-b").set(log(50));
  await waitFor("log-b applied", applied("log-b"));
  await waitFor("totals settled", stats, (s) => s?.totalVolumeKg === 150, 5_000);
  // And it stays there: no late double count of log-a.
  await new Promise((r) => setTimeout(r, 1_500));
  assert.equal((await stats()).totalVolumeKg, 150);
  assert.equal((await stats()).totalSessions, 1);
});

test("deleting an account leaves none of the member's data behind", async () => {
  const uid = "leaving-member";
  await provisionMember(uid, { name: "Leaving Member", phone: "+910000000000" });

  for (const name of PERSONAL_COLLECTIONS) {
    await db.collection(name).add({ memberId: uid, deletedAt: null });
  }
  await db.doc("assigned_plans/leaving-plan").set({
    memberId: uid,
    title: "Plan",
    exercises: [],
    currentIndex: 0,
    status: "active",
    deletedAt: null,
  });
  await db.doc("assigned_plans/leaving-plan/progress/0").set({ memberId: uid });
  await db.doc("bookings/leaving-booking").set({
    memberId: uid,
    sessionId: "",
    status: "cancelled",
  });
  await db.doc(`member_stats/${uid}`).set({ totalSessions: 4 });
  // Somebody else's row must survive.
  await db.doc("notifications/someone-else").set({ memberId: "other", deletedAt: null });

  const res = await callAs(uid, "deleteOwnAccount");
  assert.equal(res.status, 200, JSON.stringify(res.body));

  for (const name of [...PERSONAL_COLLECTIONS, "bookings", "assigned_plans"]) {
    const left = await db.collection(name).where("memberId", "==", uid).get();
    assert.equal(left.size, 0, `${name} still holds ${left.size} row(s)`);
  }
  assert.equal(
    (await db.doc("assigned_plans/leaving-plan/progress/0").get()).exists,
    false
  );
  assert.equal((await db.doc(`member_stats/${uid}`).get()).exists, false);
  assert.equal((await db.doc(`member_invites/${uid}`).get()).exists, false);
  assert.equal(await userExists(uid), false);

  const tombstone = (await db.doc(`members/${uid}`).get()).data();
  assert.equal(tombstone.name, "");
  assert.equal(tombstone.email, "");
  assert.equal(tombstone.phone, null);
  assert.equal(tombstone.membershipStatus, "suspended");
  assert.notEqual(tombstone.deletedAt, null);

  assert.equal((await db.doc("notifications/someone-else").get()).exists, true);
});

test("a plan assignment files a reminders push and links the coach as trainer", async () => {
  const memberId = "coached-member";
  await db.doc("members/coach-vinay").set({
    name: "Coach Vinay",
    role: "trainer",
    phone: "+919999999999",
    deletedAt: null,
  });
  await db.doc(`members/${memberId}`).set({
    name: "Coached Member",
    role: "member",
    membershipStatus: "active",
    trainerId: "admin-who-created",
    trainerName: "Owner",
    // Opted out of reminders: the inbox row is still written, the push is
    // not (shouldDeliverPush, unit-tested in notification_prefs.test.ts).
    notificationsEnabled: true,
    notificationPrefs: { reminders: false, announcements: true, leaderboard: true },
    fcmTokens: [],
    deletedAt: null,
  });

  await db.doc("assigned_plans/coached-plan").set({
    memberId,
    title: "Strength Block",
    weeks: 4,
    exercises: [],
    currentIndex: 0,
    status: "active",
    assignedBy: "admin-who-created",
    assignedByName: "Coach Vinay",
    coachId: "coach-vinay",
    deletedAt: null,
  });

  const row = await waitFor("plan_assigned inbox row", async () => {
    const snap = await db
      .collection("notifications")
      .where("memberId", "==", memberId)
      .where("type", "==", "plan_assigned")
      .get();
    return snap.docs[0]?.data();
  });
  assert.equal(row.category, "reminders");
  assert.equal(row.title, "Coach Vinay assigned a plan");

  const member = await waitFor(
    "trainer link",
    async () => (await db.doc(`members/${memberId}`).get()).data(),
    (m) => m?.trainerId === "coach-vinay"
  );
  assert.equal(member.trainerName, "Coach Vinay");
});
