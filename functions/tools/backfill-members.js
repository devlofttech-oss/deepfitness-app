/**
 * One-off backfill for member docs created before `createMember` allocated
 * profile fields, plus a resync of the public staff directory:
 *
 *   - `members.memberNumber`  next numbers from `config/counters`, by join date
 *   - `members.referralCode`  FIRSTNAME + member number (e.g. MEERA1042)
 *   - `members.planLabel`     derived from joinedAt → expiryDate when missing
 *   - `staff_directory/{uid}` card for every live trainer/admin; stale cards removed
 *
 * Only missing values are written; existing numbers, codes and labels stay.
 * The planning logic lives in `src/member_rules.ts` and is unit-tested there.
 *
 * Usage (build first so lib/ is current: `npm run build`):
 *   node functions/tools/backfill-members.js --emulator --dry-run
 *   node functions/tools/backfill-members.js --dry-run      # live, read-only
 *   node functions/tools/backfill-members.js                # live, writes
 */

"use strict";

const admin = require("firebase-admin");
const {
  planMemberBackfill,
  planStaffDirectoryBackfill,
} = require("../lib/member_rules.js");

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

const asDocs = (snap) => snap.docs.map((d) => ({ id: d.id, data: d.data() }));

async function commitInBatches(db, items, apply) {
  for (let i = 0; i < items.length; i += BATCH_LIMIT) {
    const batch = db.batch();
    for (const item of items.slice(i, i + BATCH_LIMIT)) apply(batch, item);
    await batch.commit();
  }
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const db = initDb(opts.emulator);
  const stamp = () => admin.firestore.FieldValue.serverTimestamp();

  const members = asDocs(await db.collection("members").get());
  const directory = asDocs(await db.collection("staff_directory").get());
  const countersRef = db.collection("config").doc("counters");

  // Reserve the number range first, so a concurrent createMember can't hand
  // out one of the numbers this run assigns.
  let plan;
  if (opts.dryRun) {
    plan = planMemberBackfill(members, (await countersRef.get()).data()?.memberNumber);
  } else {
    plan = await db.runTransaction(async (tx) => {
      const counters = await tx.get(countersRef);
      const next = planMemberBackfill(members, counters.data()?.memberNumber);
      if (next.counter !== counters.data()?.memberNumber) {
        tx.set(
          countersRef,
          { memberNumber: next.counter, updatedAt: stamp() },
          { merge: true }
        );
      }
      return next;
    });
  }
  const staff = planStaffDirectoryBackfill(members, directory);

  const count = (key) => plan.patches.filter((p) => key in p.patch).length;
  console.log(
    `Scanned ${members.length} members: ${plan.patches.length} to patch ` +
      `(memberNumber ${count("memberNumber")}, referralCode ${count("referralCode")}, ` +
      `planLabel ${count("planLabel")}); counter -> ${plan.counter}.`
  );
  console.log(
    `Staff directory: ${staff.upserts.length} to write, ${staff.removals.length} to remove.`
  );
  for (const p of plan.patches) console.log(`  members/${p.id}`, p.patch);
  for (const u of staff.upserts) console.log(`  staff_directory/${u.id}`, u.card);
  for (const id of staff.removals) console.log(`  staff_directory/${id} (remove)`);

  if (opts.dryRun) return;

  await commitInBatches(db, plan.patches, (batch, p) =>
    batch.update(db.collection("members").doc(p.id), {
      ...p.patch,
      updatedAt: stamp(),
    })
  );
  await commitInBatches(db, staff.upserts, (batch, u) =>
    batch.set(
      db.collection("staff_directory").doc(u.id),
      { ...u.card, updatedAt: stamp() },
      { merge: true }
    )
  );
  await commitInBatches(db, staff.removals, (batch, id) =>
    batch.delete(db.collection("staff_directory").doc(id))
  );
  console.log("Backfill written.");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
