import { FieldValue, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";

import { BADGE_BY_ID } from "./badges";
import { leaderboardDisplayName } from "./member_rules";
import {
  Collections,
  db,
  onUpdate,
  pushToMember,
} from "./shared";
import {
  applyCompletionLogToStats,
  emptyMemberStats,
  evaluateClassBadges,
  istHour,
  istMonthKey,
  rollStatsMonth,
  shouldAlertTrainerForSkips,
  type MemberStatsState,
  type PersonalBestEntry,
} from "./stats_rules";

const TIMEZONE = "Asia/Kolkata";
const ALL_TIME_LEADERBOARD_KEY = "all_time";

function toMillis(value: unknown, fallback: number): number {
  if (value && typeof (value as { toMillis?: unknown }).toMillis === "function") {
    return (value as Timestamp).toMillis();
  }
  if (value instanceof Date) return value.getTime();
  if (typeof value === "number" && Number.isFinite(value)) return value;
  return fallback;
}

/** Reads a Firestore `member_stats` document into the pure TS shape. */
export function statsFromDoc(
  data: Record<string, unknown> | undefined,
  defaultMonthKey: string
): MemberStatsState {
  if (!data) return emptyMemberStats(defaultMonthKey);

  const rawPbs = (data.personalBests ?? {}) as Record<string, Record<string, unknown>>;
  const personalBests: Record<string, PersonalBestEntry> = {};
  for (const [key, pb] of Object.entries(rawPbs)) {
    if (!pb || typeof pb !== "object") continue;
    personalBests[key] = {
      exerciseId: String(pb.exerciseId ?? ""),
      name: String(pb.name ?? ""),
      muscleGroup: String(pb.muscleGroup ?? ""),
      weightKg: Number(pb.weightKg ?? 0),
      reps: Number(pb.reps ?? 0),
      volumeKg: Number(pb.volumeKg ?? 0),
      achievedAtMs: toMillis(pb.achievedAt, 0),
    };
  }

  const rawBadges = (data.badges ?? {}) as Record<string, unknown>;
  const badges: Record<string, number> = {};
  for (const [badgeId, earnedAt] of Object.entries(rawBadges)) {
    badges[badgeId] = toMillis(earnedAt, 0);
  }

  return {
    totalSessions: Number(data.totalSessions ?? 0),
    currentStreak: Number(data.currentStreak ?? 0),
    longestStreak: Number(data.longestStreak ?? 0),
    lastSessionDay:
      typeof data.lastSessionDay === "string" ? data.lastSessionDay : null,
    recentSessionDays: Array.isArray(data.recentSessionDays)
      ? data.recentSessionDays.filter((d): d is string => typeof d === "string")
      : [],
    monthKey: typeof data.monthKey === "string" ? data.monthKey : defaultMonthKey,
    monthSessions: Number(data.monthSessions ?? 0),
    monthReachedAtMs: toMillis(data.monthReachedAt, 0),
    allTimeReachedAtMs: toMillis(data.allTimeReachedAt, 0),
    totalVolumeKg: Number(data.totalVolumeKg ?? 0),
    personalBests,
    badges,
  };
}

/** Serialises [MemberStatsState] back into Firestore fields. */
export function statsToDoc(state: MemberStatsState): Record<string, unknown> {
  const personalBests: Record<string, Record<string, unknown>> = {};
  for (const [key, pb] of Object.entries(state.personalBests)) {
    personalBests[key] = {
      exerciseId: pb.exerciseId,
      name: pb.name,
      muscleGroup: pb.muscleGroup,
      weightKg: pb.weightKg,
      reps: pb.reps,
      volumeKg: pb.volumeKg,
      achievedAt: Timestamp.fromMillis(pb.achievedAtMs),
    };
  }

  const badges: Record<string, Timestamp> = {};
  for (const [badgeId, ms] of Object.entries(state.badges)) {
    badges[badgeId] = Timestamp.fromMillis(ms);
  }

  return {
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
    ...onUpdate(),
  };
}

/** Upserts both monthly and all-time leaderboard rows for an opted-in member. */
export async function syncLeaderboardForMember(params: {
  memberId: string;
  memberData: Record<string, unknown>;
  stats: MemberStatsState;
}): Promise<void> {
  const { memberId, memberData, stats } = params;
  const show = memberData.showOnLeaderboard === true;
  const displayName = leaderboardDisplayName(memberData.name);
  const trainerName = String(memberData.trainerName ?? "").trim();

  if (!show) {
    return;
  }

  const batch = db.batch();
  if (stats.monthKey && stats.monthSessions > 0) {
    const monthParent = db.collection(Collections.leaderboards).doc(stats.monthKey);
    batch.set(monthParent, { monthKey: stats.monthKey, ...onUpdate() }, { merge: true });
    batch.set(monthParent.collection("entries").doc(memberId), {
      memberId,
      displayName,
      trainerName,
      sessions: stats.monthSessions,
      reachedAt: Timestamp.fromMillis(stats.monthReachedAtMs || Date.now()),
      ...onUpdate(),
    });
  }

  if (stats.totalSessions > 0) {
    const allTimeParent = db
      .collection(Collections.leaderboards)
      .doc(ALL_TIME_LEADERBOARD_KEY);
    batch.set(allTimeParent, { monthKey: ALL_TIME_LEADERBOARD_KEY, ...onUpdate() }, { merge: true });
    batch.set(allTimeParent.collection("entries").doc(memberId), {
      memberId,
      displayName,
      trainerName,
      sessions: stats.totalSessions,
      reachedAt: Timestamp.fromMillis(stats.allTimeReachedAtMs || Date.now()),
      ...onUpdate(),
    });
  }
  await batch.commit();
}

/** Removes every monthly and all-time leaderboard entry belonging to `memberId`. */
export async function removeLeaderboardEntriesForMember(
  memberId: string
): Promise<number> {
  if (!memberId) return 0;
  const parents = await db.collection(Collections.leaderboards).listDocuments();
  if (parents.length === 0) return 0;

  let removed = 0;
  for (let i = 0; i < parents.length; i += 400) {
    const batch = db.batch();
    for (const parent of parents.slice(i, i + 400)) {
      batch.delete(parent.collection("entries").doc(memberId));
      removed += 1;
    }
    await batch.commit();
  }
  return removed;
}

/**
 * Updates member stats, personal bests, badges, and leaderboard on every new
 * completion log; alerts the trainer on 3 consecutive skips.
 */
export const onCompletionLogCreated = onDocumentCreated(
  `${Collections.completionLogs}/{logId}`,
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;

    const initial = snapshot.data();
    const memberId = String(initial.memberId ?? "").trim();
    if (!memberId) return;

    const exerciseId = String(initial.exerciseId ?? "").trim();
    const assignedPlanId = String(initial.assignedPlanId ?? "").trim();

    const [memberDoc, exerciseDoc, planDoc] = await Promise.all([
      db.collection(Collections.members).doc(memberId).get(),
      exerciseId
        ? db.collection(Collections.exercises).doc(exerciseId).get()
        : Promise.resolve(null),
      assignedPlanId
        ? db.collection(Collections.assignedPlans).doc(assignedPlanId).get()
        : Promise.resolve(null),
    ]);

    const memberData = memberDoc.data() ?? {};
    const exerciseMuscleGroup = String(exerciseDoc?.data()?.muscleGroup ?? "");
    const statsRef = db.collection(Collections.memberStats).doc(memberId);
    const nowMs = Date.now();

    const outcome = await db.runTransaction(async (tx) => {
      const freshLog = await tx.get(snapshot.ref);
      const logData = freshLog.data();
      if (!freshLog.exists || !logData || logData.statsAppliedAt != null) {
        return { alreadyApplied: true as const };
      }

      if (logData.skipped === true) {
        tx.update(snapshot.ref, { statsAppliedAt: FieldValue.serverTimestamp() });
        return {
          alreadyApplied: false as const,
          skipped: true as const,
        };
      }

      const statsSnap = await tx.get(statsRef);
      const completedAtMs = toMillis(logData.completedAt, nowMs);
      const currentMonth = istMonthKey(completedAtMs);
      const currentStats = statsFromDoc(statsSnap.data(), currentMonth);
      const joinedAtMs =
        memberData.joinedAt != null ? toMillis(memberData.joinedAt, nowMs) : null;

      const applied = applyCompletionLogToStats({
        stats: currentStats,
        log: {
          exerciseId,
          exerciseName: String(logData.exerciseName ?? "Exercise"),
          skipped: false,
          sets: Array.isArray(logData.sets)
            ? logData.sets.map((s: Record<string, unknown>) => ({
                reps: Number(s.reps ?? 0),
                weightKg: Number(s.weightKg ?? 0),
              }))
            : undefined,
          repsDone: logData.repsDone == null ? null : Number(logData.repsDone),
          setsDone: logData.setsDone == null ? undefined : Number(logData.setsDone),
          volumeKg: logData.volumeKg == null ? undefined : Number(logData.volumeKg),
        },
        completedAtMs,
        joinedAtMs,
        exerciseMuscleGroup,
      });

      tx.set(statsRef, statsToDoc(applied.nextStats), { merge: true });
      tx.update(snapshot.ref, {
        statsAppliedAt: FieldValue.serverTimestamp(),
        isPersonalBest: applied.isPersonalBest,
      });

      return {
        alreadyApplied: false as const,
        skipped: false as const,
        applied,
      };
    });

    if (outcome.alreadyApplied) return;

    if (outcome.skipped) {
      // Check consecutive skip streak (newest 9 logs) and alert trainer every 3 skips.
      const recentLogs = await db
        .collection(Collections.completionLogs)
        .where("memberId", "==", memberId)
        .orderBy("completedAt", "desc")
        .limit(9)
        .get();
      const flags = recentLogs.docs.map((doc) => doc.data().skipped === true);
      if (shouldAlertTrainerForSkips(flags)) {
        const trainerId = String(
          planDoc?.data()?.assignedBy ?? memberData.trainerId ?? ""
        ).trim();
        if (trainerId && trainerId !== memberId) {
          const memberName = String(memberData.name ?? "A member").trim() || "A member";
          await pushToMember(
            trainerId,
            {
              title: `${memberName} skipped 3 exercises in a row`,
              body: `Check in on their plan${initial.planTitle ? ` (${initial.planTitle})` : ""}.`,
            },
            {
              route: `/admin/members/${memberId}`,
              type: "skip_streak",
              sourceId: snapshot.id,
              memberId,
            },
            { essential: true }
          ).catch((error) =>
            logger.warn(`Skip streak alert failed for trainer ${trainerId}.`, error)
          );
        }
      }
      return;
    }

    const { applied } = outcome;
    await syncLeaderboardForMember({
      memberId,
      memberData,
      stats: applied.nextStats,
    }).catch((error) =>
      logger.warn(`Leaderboard sync failed for ${memberId}.`, error)
    );

    if (applied.isPersonalBest) {
      const topPb = applied.beatenPbs[0];
      const weightText = topPb.weightKg > 0 ? ` @ ${topPb.weightKg} kg` : "";
      await pushToMember(
        memberId,
        {
          title: "New personal best!",
          body: `${topPb.name}: ${topPb.reps} reps${weightText}.`,
        },
        {
          route: "/personal-bests",
          type: "personal_best",
          sourceId: snapshot.id,
          exerciseId: topPb.exerciseId,
        },
        { category: "leaderboard" }
      ).catch((error) => logger.warn(`PB push failed for ${memberId}.`, error));
    }

    for (const badgeId of applied.newlyEarnedBadges) {
      const badge = BADGE_BY_ID[badgeId];
      if (!badge) continue;
      await pushToMember(
        memberId,
        {
          title: `Badge unlocked · ${badge.name}`,
          body: badge.note,
        },
        {
          route: "/badges",
          type: "badge_unlocked",
          sourceId: `${memberId}_${badgeId}`,
          badgeId,
        },
        { category: "leaderboard" }
      ).catch((error) =>
        logger.warn(`Badge push failed for ${memberId} (${badgeId}).`, error)
      );
    }
  }
);

/**
 * Awards class attendance badges (`Early Riser`, `Class Regular`) once per day
 * based on past uncancelled confirmed bookings.
 */
export const awardClassBadges = onSchedule(
  { schedule: "every day 01:00", timeZone: TIMEZONE },
  async () => {
    const nowMs = Date.now();
    const nowTs = Timestamp.fromMillis(nowMs);
    const members = await db
      .collection(Collections.members)
      .where("deletedAt", "==", null)
      .where("role", "==", "member")
      .get();

    let awarded = 0;
    for (const memberDoc of members.docs) {
      try {
        const bookings = await db
          .collection(Collections.bookings)
          .where("memberId", "==", memberDoc.id)
          .where("status", "==", "booked")
          .where("startsAt", "<", nowTs)
          .get();
        if (bookings.empty) continue;

        let attendedClasses = 0;
        let dawnClasses = 0;
        for (const booking of bookings.docs) {
          const data = booking.data();
          if (data.attended === false) continue;
          attendedClasses += 1;
          const startsAtMs = toMillis(data.startsAt, 0);
          if (startsAtMs > 0 && istHour(startsAtMs) < 8) {
            dawnClasses += 1;
          }
        }

        const statsRef = db.collection(Collections.memberStats).doc(memberDoc.id);
        const unlocked = await db.runTransaction(async (tx) => {
          const snap = await tx.get(statsRef);
          const current = statsFromDoc(snap.data(), istMonthKey(nowMs));
          const earned = evaluateClassBadges({
            existingBadges: current.badges,
            attendedClasses,
            dawnClasses,
            nowMs,
          });
          if (earned.length === 0) return [];

          const updates: Record<string, unknown> = { ...onUpdate() };
          for (const badgeId of earned) {
            updates[`badges.${badgeId}`] = Timestamp.fromMillis(nowMs);
          }
          if (snap.exists) {
            tx.update(statsRef, updates);
          } else {
            const next = { ...current, badges: { ...current.badges } };
            for (const badgeId of earned) next.badges[badgeId] = nowMs;
            tx.set(statsRef, statsToDoc(next));
          }
          return earned;
        });

        for (const badgeId of unlocked) {
          awarded += 1;
          const badge = BADGE_BY_ID[badgeId];
          if (!badge) continue;
          await pushToMember(
            memberDoc.id,
            {
              title: `Badge unlocked · ${badge.name}`,
              body: badge.note,
            },
            {
              route: "/badges",
              type: "badge_unlocked",
              sourceId: `${memberDoc.id}_${badgeId}`,
              badgeId,
            },
            { category: "leaderboard" }
          ).catch((error) =>
            logger.warn(`Class badge push failed for ${memberDoc.id}.`, error)
          );
        }
      } catch (error) {
        logger.warn(`Class badge check failed for ${memberDoc.id}.`, error);
      }
    }
    logger.info(`Class badge pass complete: ${awarded} badges unlocked.`);
  }
);

/**
 * Resets monthly session counts on the 1st of every month at 00:05 IST so the
 * new month's leaderboard starts at zero while previous months stay readable.
 */
export const rollLeaderboardMonth = onSchedule(
  { schedule: "5 0 1 * *", timeZone: TIMEZONE },
  async () => {
    const newMonthKey = istMonthKey(Date.now());
    const statsDocs = await db.collection(Collections.memberStats).get();

    let updated = 0;
    let batch = db.batch();
    let ops = 0;

    for (const doc of statsDocs.docs) {
      const current = statsFromDoc(doc.data(), newMonthKey);
      const rolled = rollStatsMonth(current, newMonthKey);
      if (rolled === current) continue;

      batch.update(doc.ref, {
        monthKey: rolled.monthKey,
        monthSessions: 0,
        monthReachedAt: null,
        ...onUpdate(),
      });
      updated += 1;
      ops += 1;
      if (ops >= 400) {
        await batch.commit();
        batch = db.batch();
        ops = 0;
      }
    }
    if (ops > 0) await batch.commit();
    logger.info(`Rolled leaderboard month to ${newMonthKey} (${updated} members).`);
  }
);
