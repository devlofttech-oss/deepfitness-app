/**
 * Backfills denormalized session metadata (`startsAt`, `classId`, `classTitle`,
 * `instructor`, `durationMins`, `category`) onto existing `bookings` docs so
 * My Bookings renders without extra session/class reads.
 *
 * Usage:
 *   node functions/tools/backfill-bookings.js --emulator --dry-run
 *   node functions/tools/backfill-bookings.js --emulator
 */

"use strict";

const admin = require("firebase-admin");

const PROJECT_ID = "deepfitess-app";
const BATCH_LIMIT = 400;

function parseArgs(argv) {
  return {
    emulator: argv.includes("--emulator"),
    dryRun: argv.includes("--dry-run"),
  };
}

function initDb(useEmulator) {
  if (useEmulator && !process.env.FIRESTORE_EMULATOR_HOST) {
    process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
  }
  if (!admin.apps.length) {
    admin.initializeApp({ projectId: PROJECT_ID });
  }
  return admin.firestore();
}

async function fetchById(db, collectionName, ids) {
  const map = new Map();
  const list = [...ids].filter(Boolean);
  for (let i = 0; i < list.length; i += 100) {
    const refs = list.slice(i, i + 100).map((id) => db.collection(collectionName).doc(id));
    const snaps = await db.getAll(...refs);
    for (const snap of snaps) {
      if (snap.exists) map.set(snap.id, snap.data());
    }
  }
  return map;
}

function sameValue(a, b) {
  if (a === b) return true;
  if (a && b && typeof a.toMillis === "function" && typeof b.toMillis === "function") {
    return a.toMillis() === b.toMillis();
  }
  return (a ?? null) === (b ?? null);
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const db = initDb(opts.emulator);

  const bookingsSnap = await db.collection("bookings").get();
  const sessionIds = new Set();
  for (const doc of bookingsSnap.docs) {
    const sid = doc.data().sessionId;
    if (typeof sid === "string" && sid) sessionIds.add(sid);
  }

  const sessions = await fetchById(db, "class_sessions", sessionIds);
  const classIds = new Set();
  for (const s of sessions.values()) {
    if (typeof s.classId === "string" && s.classId) classIds.add(s.classId);
  }
  const classes = await fetchById(db, "group_classes", classIds);

  const updates = [];
  let missingSession = 0;

  for (const doc of bookingsSnap.docs) {
    const data = doc.data();
    const session = sessions.get(data.sessionId);
    if (!session) {
      missingSession += 1;
      continue;
    }
    const classId = typeof session.classId === "string" ? session.classId : "";
    const groupClass = classId ? classes.get(classId) : undefined;
    const rawDuration = Number(session.durationMins ?? groupClass?.durationMins ?? 0);

    const next = {
      startsAt: session.startsAt ?? null,
      classId,
      classTitle: String(session.classTitle ?? groupClass?.title ?? "").trim(),
      instructor: String(session.instructor ?? groupClass?.instructor ?? "").trim(),
      durationMins: Number.isFinite(rawDuration) ? Math.max(0, Math.round(rawDuration)) : 0,
      category: String(session.category ?? groupClass?.category ?? "").trim(),
    };

    const dirty = Object.entries(next).some(
      ([k, v]) => !sameValue(data[k], v)
    );
    if (dirty) {
      updates.push({ ref: doc.ref, data: next });
    }
  }

  console.log(
    `Scanned ${bookingsSnap.size} bookings: ${updates.length} need backfill, ` +
      `${missingSession} missing session.`
  );

  if (opts.dryRun || updates.length === 0) {
    return;
  }

  for (let i = 0; i < updates.length; i += BATCH_LIMIT) {
    const batch = db.batch();
    for (const item of updates.slice(i, i + BATCH_LIMIT)) {
      batch.update(item.ref, {
        ...item.data,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
  console.log(`Updated ${updates.length} booking documents.`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
