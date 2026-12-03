/**
 * Imports the Vital Animations pack into the `exercises` collection.
 *
 * Run it after `scripts/build_exercise_media.py` has produced the manifest
 * and `upload-exercise-media.js` has put the media in Firebase Storage, on
 * the `manifest.urls.json` that wrote, since the URLs are only good once
 * the objects are actually there:
 *
 *   node functions/tools/import-exercises.js \
 *     --manifest "<build>/manifest.urls.json" --dry-run
 *
 * Add `--emulator` to write to the local Firestore emulator instead. A
 * manifest without URLs (media hosted elsewhere) takes `--base-url`.
 *
 * Names are the pack's, in sentence case. Sixty names occur in more than
 * one set (the same movement filmed on the female and male models); those
 * carry the set in brackets, "Dumbbell hammer curl (female)", so a trainer
 * can tell them apart in the plan builder. The muscle group is the pack's
 * target, and any group the library does not have yet is added to the
 * managed list so the dashboard filter and picker offer it.
 *
 * It lives under functions/ so that `require('firebase-admin')` resolves
 * against the Cloud Functions install rather than needing a second copy of
 * the SDK at the repository root. It is excluded from deploys in
 * firebase.json; nothing here runs in production.
 *
 * Credentials come from the environment, never from a key committed to the
 * repository: either GOOGLE_APPLICATION_CREDENTIALS pointing at a service
 * account file, or `gcloud auth application-default login`.
 *
 * Re-running is safe. An exercise that already exists has only its media and
 * its pack metadata refreshed — name, description and the default sets and
 * reps are left alone, because a trainer may have edited them in the
 * dashboard and an import should not undo that.
 */

"use strict";

const fs = require("fs");
const admin = require("firebase-admin");

const PROJECT_ID = "deepfitess-app";
const COLLECTION = "exercises";
const CREATED_BY = "import:vital-animations";

/** "dumbbell hammer curl" -> "Dumbbell hammer curl". */
function sentence(text) {
  const t = String(text ?? "").trim();
  return t ? t[0].toUpperCase() + t.slice(1) : t;
}

/**
 * The model a set is filmed on, as a label for a repeated name. The two
 * female sets use one woman; "200workouts" uses a muscular figure in a red
 * vest; every other set, the male gym set included, uses the same man in a
 * grey t-shirt, which needs no label.
 */
function setLabel(sourceSet) {
  const s = String(sourceSet ?? "").toLowerCase();
  if (s.includes("female")) return "female";
  if (s === "200workouts") return "muscular";
  return "";
}

/**
 * The display name per id. A name used once stays as it is. A repeated
 * name keeps its plain form for one entry, preferring a set with no model
 * label, and the rest take their label; anything still colliding is
 * numbered.
 */
function displayNames(entries) {
  const byName = new Map();
  for (const e of entries) {
    const key = sentence(e.name).toLowerCase();
    if (!byName.has(key)) byName.set(key, []);
    byName.get(key).push(e);
  }
  const names = new Map();
  const taken = new Set();
  // A clash left after the label is the same movement filmed twice on the
  // same model: "Lat pulldown (female 2)", or "Pull up (2)" with no label.
  const claim = (id, base, label = "") => {
    let name = label ? `${base} (${label})` : base;
    for (let n = 2; taken.has(name.toLowerCase()); n++) {
      name = `${base} (${label ? `${label} ` : ""}${n})`;
    }
    taken.add(name.toLowerCase());
    names.set(id, name);
  };
  // Every plain name first, so a labelled variant never takes one.
  const groups = [...byName.values()];
  for (const group of groups) {
    const ordered = [...group].sort(
      (a, b) =>
        Number(setLabel(a.sourceSet) !== "") - Number(setLabel(b.sourceSet) !== "") ||
        String(a.id).localeCompare(String(b.id)),
    );
    claim(ordered[0].id, sentence(ordered[0].name));
    group.splice(0, group.length, ...ordered);
  }
  for (const group of groups) {
    for (const e of group.slice(1)) {
      claim(e.id, sentence(e.name), setLabel(e.sourceSet));
    }
  }
  return names;
}

function parseArgs(argv) {
  const args = { dryRun: false, limit: 0, emulator: false };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--dry-run") args.dryRun = true;
    else if (a === "--manifest") args.manifest = argv[++i];
    else if (a === "--base-url") args.baseUrl = argv[++i];
    else if (a === "--limit") args.limit = Number(argv[++i]);
    else if (a === "--emulator") args.emulator = true;
    else throw new Error(`unknown argument: ${a}`);
  }
  if (!args.manifest) throw new Error("--manifest is required");
  if (args.baseUrl) args.baseUrl = args.baseUrl.replace(/\/+$/, "");
  return args;
}

/** The fields a re-import is allowed to overwrite. */
function mediaFields(entry, baseUrl) {
  const url = (own, file) => {
    if (own) return own;
    if (!baseUrl) throw new Error(`${entry.id} has no URL and no --base-url was given`);
    return `${baseUrl}/${file}`;
  };
  return {
    videoUrl: url(entry.videoUrl, entry.video),
    posterUrl: url(entry.posterUrl, entry.poster),
    bodyPart: entry.bodyPart ?? "",
    equipment: entry.equipment ?? "",
    secondaryMuscles: entry.secondaryMuscles ?? [],
    // Carried even though the Dart model does not read them yet: the pack
    // has them, they are the step-by-step coaching text, and discarding
    // them here would mean re-running the whole import to get them back.
    instructions: entry.instructions ?? [],
    difficulty: entry.difficulty ?? "",
    category: entry.category ?? "",
    source: "vital-animations",
  };
}

/** The rest of the document, written only when creating. */
function createOnlyFields(entry, name) {
  return {
    name,
    // Staff can move an exercise to another group on the dashboard, so the
    // pack's target is only the starting value.
    muscleGroup: sentence(entry.target),
    description: entry.description ?? "",
    photoUrls: [],
    defaultSets: 3,
    defaultReps: 10,
  };
}

async function main() {
  const args = parseArgs(process.argv);

  const manifest = JSON.parse(fs.readFileSync(args.manifest, "utf8"));
  const entries = args.limit ? manifest.slice(0, args.limit) : manifest;
  const names = displayNames(manifest);
  // Fail before writing anything if a URL is missing, or points somewhere
  // the target cannot load from: a phone cannot reach a LAN emulator URL
  // in production, nor production media from the emulator setup.
  for (const e of entries) {
    const { videoUrl, posterUrl } = mediaFields(e, args.baseUrl);
    for (const url of [videoUrl, posterUrl]) {
      const local = /^http:\/\/[^/]+:9199\//.test(url);
      if (args.emulator !== local && !args.baseUrl) {
        throw new Error(
          `${e.id}: ${url} is ${local ? "an emulator" : "a production"} URL, ` +
            `but the target is ${args.emulator ? "the emulator" : "production"}. ` +
            "Upload again with the matching --emulator setting.",
        );
      }
    }
  }
  console.log(`${entries.length} exercises in ${args.manifest}`);
  console.log(args.emulator ? "target: local emulator" : `target: project ${PROJECT_ID}`);

  if (args.dryRun) {
    const sample = entries[0];
    console.log("\n--dry-run, nothing will be written. First document:");
    console.log(
      JSON.stringify(
        {
          _id: sample.id,
          ...createOnlyFields(sample, names.get(sample.id)),
          ...mediaFields(sample, args.baseUrl),
        },
        null,
        2,
      ),
    );
    return 0;
  }

  if (args.emulator) {
    process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
    admin.initializeApp({ projectId: PROJECT_ID });
  } else {
    admin.initializeApp({
      projectId: PROJECT_ID,
      credential: admin.credential.applicationDefault(),
    });
  }
  const db = admin.firestore();
  const { FieldValue } = admin.firestore;

  // Which already exist, so the import refreshes those and creates the rest.
  // getAll takes references in one round trip per chunk rather than 832.
  const existing = new Set();
  for (let i = 0; i < entries.length; i += 300) {
    const refs = entries
      .slice(i, i + 300)
      .map((e) => db.collection(COLLECTION).doc(e.id));
    const snaps = await db.getAll(...refs);
    for (const snap of snaps) if (snap.exists) existing.add(snap.id);
  }
  console.log(`${existing.size} already present, ${entries.length - existing.size} new`);

  const writer = db.bulkWriter();
  let created = 0;
  let refreshed = 0;
  let failed = 0;

  writer.onWriteError((error) => {
    if (error.failedAttempts < 3) return true;
    failed++;
    console.error(`  FAILED ${error.documentRef.id}: ${error.message}`);
    return false;
  });

  for (const entry of entries) {
    const ref = db.collection(COLLECTION).doc(entry.id);
    if (existing.has(entry.id)) {
      refreshed++;
      writer.set(
        ref,
        { ...mediaFields(entry, args.baseUrl), updatedAt: FieldValue.serverTimestamp() },
        { merge: true },
      );
    } else {
      created++;
      writer.set(ref, {
        ...createOnlyFields(entry, names.get(entry.id)),
        ...mediaFields(entry, args.baseUrl),
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        createdBy: CREATED_BY,
        deletedAt: null,
      });
    }
  }

  await writer.close();

  // Groups the pack uses that the managed list lacks, appended after it.
  const groups = await db.collection("muscle_groups").get();
  // Deleted groups count as present, so a re-import does not bring back a
  // group staff removed on purpose.
  const have = new Set(
    groups.docs.map((d) => String(d.data().name ?? "").trim().toLowerCase()),
  );
  let order = Math.max(0, ...groups.docs.map((d) => Number(d.data().sortOrder) || 0));
  const wanted = [...new Set(entries.map((e) => sentence(e.target)).filter(Boolean))].sort();
  let groupsAdded = 0;
  for (const name of wanted) {
    if (have.has(name.toLowerCase())) continue;
    await db.collection("muscle_groups").add({
      name,
      sortOrder: ++order,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      createdBy: CREATED_BY,
      deletedAt: null,
    });
    groupsAdded++;
  }

  console.log(`\ncreated   : ${created}`);
  console.log(`refreshed : ${refreshed}`);
  console.log(`groups    : ${groupsAdded} added`);
  if (failed) {
    console.log(`failed    : ${failed}`);
    return 1;
  }
  return 0;
}

module.exports = { displayNames, sentence };

if (require.main === module) {
  main()
    .then((code) => process.exit(code))
    .catch((error) => {
      console.error(`\n${error.message}`);
      if (/credential|authenticat|default/i.test(error.message)) {
        console.error(
          "\nNo credentials. Either run `gcloud auth application-default login`,\n" +
            "or set GOOGLE_APPLICATION_CREDENTIALS to a service account key path.",
        );
      }
      process.exit(1);
    });
}
