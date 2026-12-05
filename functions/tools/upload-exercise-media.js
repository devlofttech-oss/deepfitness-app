/**
 * Uploads the built exercise media to Firebase Storage.
 *
 * Run it after `scripts/build_exercise_media.py`, then run
 * `import-exercises.js` on the manifest this writes.
 *
 *   node functions/tools/upload-exercise-media.js \
 *     --build "D:/drive d/freelancing/deepfitness app/exercise-media-build"
 *
 * Against the local emulators instead, with the address phones use:
 *
 *   node functions/tools/upload-exercise-media.js --build <dir> \
 *     --emulator --public-host 192.168.1.2
 *
 * Objects go to `exercises/pack/video/<id>.mp4` and
 * `exercises/pack/poster/<id>.webp`, under the `exercises/` path that
 * storage.rules already lets signed-in members read. Each object carries a
 * Firebase download token, so the app can load it from a plain URL; the
 * player and the image cache cannot attach a sign-in header.
 *
 * Re-running is safe and cheap: a file whose bytes are already there is not
 * sent again, and its existing token is kept, so URLs already copied onto
 * members' plans keep working.
 *
 * Writes `<build>/manifest.urls.json` (`manifest.urls.emulator.json` with
 * --emulator): the build manifest with `videoUrl` and `posterUrl` on every
 * entry, and only once every entry has uploaded.
 *
 * Credentials for the real project come from the environment, as for
 * import-exercises.js: `gcloud auth application-default login`, or
 * GOOGLE_APPLICATION_CREDENTIALS pointing at a service account file.
 */

"use strict";

const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const admin = require("firebase-admin");

const PROJECT_ID = "deepfitess-app";
const BUCKET = "deepfitess-app.firebasestorage.app";
const PREFIX = "exercises/pack";
const PARALLEL = 8;

function parseArgs(argv) {
  const args = { dryRun: false, limit: 0, emulator: false, publicHost: "127.0.0.1" };
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a === "--dry-run") args.dryRun = true;
    else if (a === "--build") args.build = argv[++i];
    else if (a === "--limit") args.limit = Number(argv[++i]);
    else if (a === "--emulator") args.emulator = true;
    else if (a === "--public-host") args.publicHost = argv[++i];
    else throw new Error(`unknown argument: ${a}`);
  }
  if (!args.build) throw new Error("--build is required");
  return args;
}

/** The URL the app loads an object from. */
function downloadUrl(objectPath, token, args) {
  const origin = args.emulator
    ? `http://${args.publicHost}:9199`
    : "https://firebasestorage.googleapis.com";
  return (
    `${origin}/v0/b/${BUCKET}/o/${encodeURIComponent(objectPath)}` +
    `?alt=media&token=${token}`
  );
}

function md5Base64(file) {
  return crypto.createHash("md5").update(fs.readFileSync(file)).digest("base64");
}

/**
 * Puts one file at `objectPath` unless the same bytes are already there.
 * Returns its download URL and whether it was sent.
 */
async function put(bucket, localFile, objectPath, contentType, args) {
  const file = bucket.file(objectPath);
  const localHash = md5Base64(localFile);

  // An object already there keeps its token even when its bytes change:
  // its URL has been copied onto members' plans and must keep working.
  let token = "";
  const [exists] = await file.exists();
  if (exists) {
    const [meta] = await file.getMetadata();
    token = String(meta.metadata?.firebaseStorageDownloadTokens ?? "")
      .split(",")[0];
    if (meta.md5Hash === localHash && token) {
      return { url: downloadUrl(objectPath, token, args), sent: false };
    }
  }
  if (!token) token = crypto.randomUUID();
  await bucket.upload(localFile, {
    destination: objectPath,
    resumable: false,
    metadata: {
      contentType,
      // A day, not a year: a re-encoded clip keeps its URL, so caches
      // must come back for it eventually.
      cacheControl: "public, max-age=86400",
      metadata: { firebaseStorageDownloadTokens: token },
    },
  });
  return { url: downloadUrl(objectPath, token, args), sent: true };
}

async function main() {
  const args = parseArgs(process.argv);
  const manifestPath = path.join(args.build, "manifest.json");
  const manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
  const entries = args.limit ? manifest.slice(0, args.limit) : manifest;

  const missing = entries.filter(
    (e) =>
      !fs.existsSync(path.join(args.build, e.video)) ||
      !fs.existsSync(path.join(args.build, e.poster)),
  );
  if (missing.length) {
    throw new Error(
      `${missing.length} entries have no built file, e.g. ${missing[0].id}. ` +
        "Re-run build_exercise_media.py first.",
    );
  }

  console.log(`${entries.length} exercises, ${entries.length * 2} files`);
  console.log(args.emulator ? `emulator, served from ${args.publicHost}` : `bucket ${BUCKET}`);
  if (args.dryRun) {
    console.log("--dry-run: first video would go to", `${PREFIX}/${entries[0].video}`);
    return 0;
  }

  if (args.emulator) {
    process.env.FIREBASE_STORAGE_EMULATOR_HOST ??= "127.0.0.1:9199";
    admin.initializeApp({ projectId: PROJECT_ID, storageBucket: BUCKET });
  } else {
    admin.initializeApp({
      projectId: PROJECT_ID,
      storageBucket: BUCKET,
      credential: admin.credential.applicationDefault(),
    });
  }
  const bucket = admin.storage().bucket();

  const out = [];
  let sent = 0;
  let kept = 0;
  let failed = 0;
  for (let i = 0; i < entries.length; i += PARALLEL) {
    const batch = entries.slice(i, i + PARALLEL);
    const results = await Promise.all(
      batch.map(async (entry) => {
        try {
          const video = await put(
            bucket,
            path.join(args.build, entry.video),
            `${PREFIX}/${entry.video}`,
            "video/mp4",
            args,
          );
          const poster = await put(
            bucket,
            path.join(args.build, entry.poster),
            `${PREFIX}/${entry.poster}`,
            "image/webp",
            args,
          );
          sent += Number(video.sent) + Number(poster.sent);
          kept += Number(!video.sent) + Number(!poster.sent);
          return { ...entry, videoUrl: video.url, posterUrl: poster.url };
        } catch (error) {
          failed++;
          console.error(`  FAILED ${entry.id}: ${error.message}`);
          return null;
        }
      }),
    );
    out.push(...results.filter(Boolean));
    const done = Math.min(i + PARALLEL, entries.length);
    if (done % 80 < PARALLEL || done === entries.length) {
      console.log(`  ${done}/${entries.length}`);
    }
  }

  console.log(`\nsent      : ${sent} files`);
  console.log(`unchanged : ${kept} files`);
  // No manifest unless every entry made it: the import names repeated
  // exercises from the whole set, and a partial set would name them
  // differently from a later complete one. Re-running sends only what is
  // missing.
  if (failed) {
    console.log(`failed    : ${failed} -- run again; no manifest written`);
    return 1;
  }
  const outPath = path.join(
    args.build,
    args.emulator ? "manifest.urls.emulator.json" : "manifest.urls.json",
  );
  fs.writeFileSync(outPath, JSON.stringify(out, null, 2));
  console.log(`manifest  : ${out.length} entries -> ${outPath}`);
  return 0;
}

main()
  .then((code) => process.exit(code))
  .catch((error) => {
    console.error(`\n${error.message}`);
    process.exit(1);
  });
