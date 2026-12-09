/**
 * One-off backfill script: replays existing `completion_logs` and past
 * confirmed `bookings` to populate `member_stats/{uid}`, log flags, and
 * current/all-time `leaderboards` entries.
 *
 * Run `npm run build` inside `functions/` first so `lib/` is current:
 *   node functions/tools/backfill-stats.js --dry-run
 *   node functions/tools/backfill-stats.js --emulator
 */

"use strict";

const admin = require("firebase-admin");
const { BADGE_CATALOGUE } = require("../lib/badges");
const { leaderboardDisplayName } = require("../lib/member_rules");
const {
  applyCompletionLogToStats,
  emptyMemberStats,
  evaluateClassBadges,
  istHour,
  istMonthKey,
} = require("../lib/stats_rules");

const PROJECT_ID = "deepfitess-app";

function parseArgs(argv) {
  const args = { emulator: false, dryRun: false };
  for (let i = 2; i < argv.length; i++) {
    if (argv[i] === "--emulator") args.emulator = true;
    else if (argv[i] === "--dry-run") args.dryRun = true;
  }
  return args;
}

function toMillis(val, fallback = 0) {
  if (val && typeof val.toMillis === "function") return val.toMillis();
  if (val instanceof Date) return val.getTime();
  if (typeof val === "number" && Number.isFinite(val)) return val;
  return fallback;
}

async function main() {
  const args = parseArgs(process.argv);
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
  const { Timestamp, FieldValue } = admin.firestore;
  const nowMs = Date.now();
  const currentMonthKey = istMonthKey(nowMs);

  const [membersSnap, exercisesSnap, logsSnap, bookingsSnap] = await Promise.all([
    db.collection("members").where("deletedAt", "==", null).get(),
    db.collection("exercises").get(),
    db.collection("completion_logs").orderBy("completedAt", "asc").get(),
    db.collection("bookings").where("status", "==", "booked").get(),
  ]);

  const muscleByExercise = new Map();
  for (const doc of exercisesSnap.docs) {
    muscleByExercise.set(doc.id, String(doc.data().muscleGroup ?? ""));
  }

  const logsByMember = new Map();
  for (const doc of logsSnap.docs) {
    const data = doc.data();
    const uid = String(data.memberId ?? "");
    if (!uid) continue;
    if (!logsByMember.has(uid)) logsByMember.set(uid, []);
    logsByMember.get(uid).push(doc);
  }

  const bookingsByMember = new Map();
  for (const doc of bookingsSnap.docs) {
    const data = doc.data();
    const uid = String(data.memberId ?? "");
    if (!uid) continue;
    if (!bookingsByMember.has(uid)) bookingsByMember.set(uid, []);
    bookingsByMember.get(uid).push(data);
  }

  let statsWritten = 0;
  let logsTagged = 0;
  let leaderboardEntries = 0;

  for (const memberDoc of membersSnap.docs) {
    const uid = memberDoc.id;
    const member = memberDoc.data();
    const joinedAtMs = member.joinedAt ? toMillis(member.joinedAt, nowMs) : null;
    const memberLogs = logsByMember.get(uid) ?? [];
    const memberBookings = bookingsByMember.get(uid) ?? [];

    let state = emptyMemberStats(currentMonthKey);
    const logUpdates = [];

    for (const logDoc of memberLogs) {
      const log = logDoc.data();
      const completedAtMs = toMillis(log.completedAt, nowMs);
      const exerciseId = String(log.exerciseId ?? "").trim();
      const result = applyCompletionLogToStats({
        stats: state,
        log: {
          exerciseId,
          exerciseName: String(log.exerciseName ?? "Exercise"),
          skipped: log.skipped === true,
          sets: Array.isArray(log.sets)
            ? log.sets.map((s) => ({
                reps: Number(s.reps ?? 0),
                weightKg: Number(s.weightKg ?? 0),
              }))
            : undefined,
          repsDone: log.repsDone == null ? null : Number(log.repsDone),
          setsDone: log.setsDone == null ? undefined : Number(log.setsDone),
          volumeKg: log.volumeKg == null ? undefined : Number(log.volumeKg),
        },
        completedAtMs,
        joinedAtMs,
        exerciseMuscleGroup: muscleByExercise.get(exerciseId) ?? "",
      });
      state = result.nextStats;
      if (log.statsAppliedAt == null) {
        logUpdates.push({
          ref: logDoc.ref,
          isPersonalBest: result.isPersonalBest,
        });
      }
    }

    // Also include class-attendance badges from past confirmed bookings.
    let attendedClasses = 0;
    let dawnClasses = 0;
    for (const b of memberBookings) {
      if (b.attended === false) continue;
      const startsAtMs = toMillis(b.startsAt, 0);
      if (startsAtMs > 0 && startsAtMs < nowMs) {
        attendedClasses += 1;
        if (istHour(startsAtMs) < 8) dawnClasses += 1;
      }
    }
    const classBadges = evaluateClassBadges({
      existingBadges: state.badges,
      attendedClasses,
      dawnClasses,
      nowMs,
    });
    for (const badgeId of classBadges) {
      state.badges[badgeId] = nowMs;
    }

    // Align monthKey to current month if member had no logs this month.
    if (state.monthKey !== currentMonthKey) {
      state.monthKey = currentMonthKey;
      state.monthSessions = 0;
      state.monthReachedAtMs = 0;
    }

    if (memberLogs.length === 0 && classBadges.length === 0) continue;

    statsWritten += 1;
    logsTagged += logUpdates.length;

    if (args.dryRun) {
      console.log(
        `[dry-run] ${uid}: sessions=${state.totalSessions}, streak=${state.currentStreak}/${state.longestStreak}, pbs=${Object.keys(state.personalBests).length}, badges=${Object.keys(state.badges).length}`
      );
      continue;
    }

    const personalBests = {};
    for (const [k, pb] of Object.entries(state.personalBests)) {
      personalBests[k] = {
        ...pb,
        achievedAt: Timestamp.fromMillis(pb.achievedAtMs),
      };
      delete personalBests[k].achievedAtMs;
    }
    const badges = {};
    for (const [bId, ms] of Object.entries(state.badges)) {
      badges[bId] = Timestamp.fromMillis(ms);
    }

    const batch = db.batch();
    batch.set(
      db.collection("member_stats").doc(uid),
      {
        totalSessions: state.totalSessions,
        currentStreak: state.currentStreak,
        longestStreak: state.longestStreak,
        lastSessionDay: state.lastSessionDay,
        recentSessionDays: state.recentSessionDays,
        monthKey: state.monthKey,
        monthSessions: state.monthSessions,
        monthReachedAt:
          state.monthReachedAtMs > 0
            ? Timestamp.fromMillis(state.monthReachedAtMs)
            : null,
        allTimeReachedAt:
          state.allTimeReachedAtMs > 0
            ? Timestamp.fromMillis(state.allTimeReachedAtMs)
            : null,
        totalVolumeKg: state.totalVolumeKg,
        personalBests,
        badges,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );

    if (member.showOnLeaderboard === true && state.totalSessions > 0) {
      const displayName = leaderboardDisplayName(member.name);
      const trainerName = String(member.trainerName ?? "").trim();
      const allTimeRef = db
        .collection("leaderboards")
        .doc("all_time")
        .collection("entries")
        .doc(uid);
      batch.set(allTimeRef, {
        memberId: uid,
        displayName,
        trainerName,
        sessions: state.totalSessions,
        reachedAt: Timestamp.fromMillis(state.allTimeReachedAtMs || nowMs),
        updatedAt: FieldValue.serverTimestamp(),
      });
      leaderboardEntries += 1;

      if (state.monthSessions > 0) {
        const monthRef = db
          .collection("leaderboards")
          .doc(currentMonthKey)
          .collection("entries")
          .doc(uid);
        batch.set(monthRef, {
          memberId: uid,
          displayName,
          trainerName,
          sessions: state.monthSessions,
          reachedAt: Timestamp.fromMillis(state.monthReachedAtMs || nowMs),
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
    }

    await batch.commit();

    for (let i = 0; i < logUpdates.length; i += 400) {
      const logBatch = db.batch();
      for (const item of logUpdates.slice(i, i + 400)) {
        logBatch.update(item.ref, {
          statsAppliedAt: FieldValue.serverTimestamp(),
          isPersonalBest: item.isPersonalBest,
        });
      }
      await logBatch.commit();
    }
  }

  console.log(
    `Backfill complete (catalogue ${BADGE_CATALOGUE.length} badges): ${statsWritten} member_stats, ${logsTagged} logs tagged, ${leaderboardEntries} leaderboard members.`
  );
}

main().catch((err) => {
  console.error(err.message ?? err);
  process.exit(1);
});
