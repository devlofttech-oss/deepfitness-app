/**
 * Creates a staff account (admin or trainer) the way onMemberCreate accepts.
 *
 * Do not add staff with "Add user" in the Firebase console: onMemberCreate
 * deletes every Auth user that has no `member_invites` marker, because that
 * is what a self sign-up looks like. This tool writes the marker first.
 *
 *   node functions/tools/create-staff.js --email a@b.co --name "Asha" \
 *     --role admin --password "<at least 8 characters>"
 *
 * Add `--emulator` to target the local Auth and Firestore emulators.
 * Credentials come from the environment (GOOGLE_APPLICATION_CREDENTIALS or
 * `gcloud auth application-default login`), never from the repository.
 */

"use strict";

const admin = require("firebase-admin");

const PROJECT_ID = "deepfitess-app";

function parseArgs(argv) {
  const args = { emulator: false };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--emulator") args.emulator = true;
    else if (a.startsWith("--")) args[a.slice(2)] = argv[++i];
  }
  return args;
}

async function main() {
  const args = parseArgs(process.argv);
  const email = String(args.email ?? "").trim();
  const name = String(args.name ?? "").trim();
  const role = String(args.role ?? "");
  const password = String(args.password ?? "");

  if (!email || !name || password.length < 8 || !["admin", "trainer"].includes(role)) {
    console.error(
      "Usage: --email <email> --name <name> --role admin|trainer --password <8+ chars> [--emulator]"
    );
    process.exit(1);
  }

  if (args.emulator) {
    process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
    process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
  }
  admin.initializeApp({ projectId: PROJECT_ID });
  const db = admin.firestore();
  const now = admin.firestore.FieldValue.serverTimestamp();

  const uid = db.collection("members").doc().id;
  await db.collection("member_invites").doc(uid).set({ createdBy: "tool:create-staff", createdAt: now });
  // The document before the Auth user, so onMemberCreate finds it complete.
  await db.collection("members").doc(uid).set({
    name,
    email,
    phone: null,
    role,
    membershipStatus: "active",
    joinedAt: now,
    notificationsEnabled: true,
    preferredUnit: "kg",
    fcmTokens: [],
    mustChangePassword: false,
    createdAt: now,
    updatedAt: now,
    createdBy: "tool:create-staff",
    deletedAt: null,
  });

  try {
    await admin.auth().createUser({ uid, email, password, displayName: name });
    await admin.auth().setCustomUserClaims(uid, { role });
  } catch (error) {
    await db.collection("members").doc(uid).delete();
    await db.collection("member_invites").doc(uid).delete();
    throw error;
  }

  console.log(`Created ${role} ${email} (${uid}).`);
}

main().catch((error) => {
  console.error(error.message ?? error);
  process.exit(1);
});
