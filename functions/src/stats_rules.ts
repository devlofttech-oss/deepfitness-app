import type { BadgeId } from "./badges";

/** IST is UTC+05:30 with no daylight saving. */
export const IST_OFFSET_MS = 330 * 60_000;
const DAY_MS = 86_400_000;

export interface SetLogInput {
  reps: number;
  weightKg: number;
}

export interface PersonalBestEntry {
  exerciseId: string;
  name: string;
  muscleGroup: string;
  weightKg: number;
  reps: number;
  volumeKg: number;
  achievedAtMs: number;
}

export interface MemberStatsState {
  totalSessions: number;
  currentStreak: number;
  longestStreak: number;
  lastSessionDay: string | null;
  recentSessionDays: string[];
  monthKey: string;
  monthSessions: number;
  monthReachedAtMs: number;
  allTimeReachedAtMs: number;
  totalVolumeKg: number;
  personalBests: Record<string, PersonalBestEntry>;
  badges: Record<string, number>;
}

export interface CompletionLogInput {
  exerciseId?: string;
  exerciseName: string;
  skipped: boolean;
  sets?: SetLogInput[];
  repsDone?: number | null;
  setsDone?: number;
  volumeKg?: number;
}

export interface StatsApplyResult {
  nextStats: MemberStatsState;
  isPersonalBest: boolean;
  beatenPbs: PersonalBestEntry[];
  newlyEarnedBadges: BadgeId[];
  sessionAdded: boolean;
}

/** Empty baseline stats for a member with no completed sessions yet. */
export function emptyMemberStats(monthKey: string): MemberStatsState {
  return {
    totalSessions: 0,
    currentStreak: 0,
    longestStreak: 0,
    lastSessionDay: null,
    recentSessionDays: [],
    monthKey,
    monthSessions: 0,
    monthReachedAtMs: 0,
    allTimeReachedAtMs: 0,
    totalVolumeKg: 0,
    personalBests: {},
    badges: {},
  };
}

/** `YYYY-MM-DD` on India's clock. */
export function istDayKey(ms: number): string {
  const d = new Date(ms + IST_OFFSET_MS);
  const year = d.getUTCFullYear();
  const month = `${d.getUTCMonth() + 1}`.padStart(2, "0");
  const day = `${d.getUTCDate()}`.padStart(2, "0");
  return `${year}-${month}-${day}`;
}

/** `YYYY-MM` on India's clock. */
export function istMonthKey(ms: number): string {
  return istDayKey(ms).slice(0, 7);
}

/** Hour of day (`0..23`) on India's clock. */
export function istHour(ms: number): number {
  return new Date(ms + IST_OFFSET_MS).getUTCHours();
}

/** UTC midnight ms for a `YYYY-MM-DD` key, used solely for whole-day diffs. */
function parseDayKeyUtcMs(dayKey: string): number {
  const [y, m, d] = dayKey.split("-").map((part) => Number(part));
  return Date.UTC(y, (m || 1) - 1, d || 1);
}

/** Whole calendar days from `earlierKey` to `laterKey`. */
export function daysBetweenIstKeys(earlierKey: string, laterKey: string): number {
  return Math.round(
    (parseDayKeyUtcMs(laterKey) - parseDayKeyUtcMs(earlierKey)) / DAY_MS
  );
}

/** True when any 4 distinct session days fall within a 7-day rolling span. */
export function hasIronWeek(sessionDays: readonly string[]): boolean {
  const sorted = [...new Set(sessionDays)].sort();
  for (let i = 0; i + 3 < sorted.length; i++) {
    if (daysBetweenIstKeys(sorted[i], sorted[i + 3]) <= 6) {
      return true;
    }
  }
  return false;
}

/**
 * Compares a candidate set against the stored personal best.
 * Heaviest `weightKg` wins; equal weights break ties by more reps.
 * Bodyweight exercises (`weightKg === 0`) compare reps alone.
 */
export function isBetterPersonalBest(
  candidate: { weightKg: number; reps: number },
  current: { weightKg: number; reps: number } | undefined
): boolean {
  if (candidate.reps <= 0 && candidate.weightKg <= 0) return false;
  if (!current) return true;
  if (candidate.weightKg !== current.weightKg) {
    return candidate.weightKg > current.weightKg;
  }
  return candidate.reps > current.reps;
}

/** Canonical PB map key, preferring library `exerciseId` with name fallback. */
export function personalBestKey(exerciseId: string, exerciseName: string): string {
  const id = exerciseId.trim();
  if (id) return id;
  const slug = exerciseName
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "");
  return slug || "exercise";
}

/**
 * Pure transition: applies one newly completed (or skipped) log to a member's
 * stats snapshot.
 */
export function applyCompletionLogToStats(params: {
  stats: MemberStatsState;
  log: CompletionLogInput;
  completedAtMs: number;
  joinedAtMs?: number | null;
  exerciseMuscleGroup?: string;
}): StatsApplyResult {
  const { stats, log, completedAtMs, joinedAtMs, exerciseMuscleGroup } = params;

  if (log.skipped) {
    return {
      nextStats: stats,
      isPersonalBest: false,
      beatenPbs: [],
      newlyEarnedBadges: [],
      sessionAdded: false,
    };
  }

  const dayKey = istDayKey(completedAtMs);
  const monthKey = istMonthKey(completedAtMs);

  const sets: SetLogInput[] =
    Array.isArray(log.sets) && log.sets.length > 0
      ? log.sets.map((s) => ({
          reps: Math.max(0, Math.trunc(Number(s.reps) || 0)),
          weightKg: Math.max(0, Number(s.weightKg) || 0),
        }))
      : log.repsDone != null && log.repsDone > 0
      ? [{ reps: Math.trunc(log.repsDone), weightKg: 0 }]
      : [];

  const computedVolume = sets.reduce(
    (sum, s) => sum + (s.weightKg > 0 && s.reps > 0 ? s.weightKg * s.reps : 0),
    0
  );
  const logVolumeKg =
    typeof log.volumeKg === "number" && Number.isFinite(log.volumeKg) && log.volumeKg >= 0
      ? log.volumeKg
      : computedVolume;

  let totalSessions = stats.totalSessions;
  let currentStreak = stats.currentStreak;
  let longestStreak = stats.longestStreak;
  let lastSessionDay = stats.lastSessionDay;
  let nextMonthKey = stats.monthKey || monthKey;
  let monthSessions = stats.monthSessions;
  let monthReachedAtMs = stats.monthReachedAtMs;
  let allTimeReachedAtMs = stats.allTimeReachedAtMs;

  const recentSet = new Set(stats.recentSessionDays);
  let sessionAdded = false;

  if (!recentSet.has(dayKey) && lastSessionDay !== dayKey) {
    sessionAdded = true;
    totalSessions += 1;
    allTimeReachedAtMs = completedAtMs;
    recentSet.add(dayKey);

    if (lastSessionDay == null) {
      currentStreak = 1;
      longestStreak = Math.max(longestStreak, 1);
      lastSessionDay = dayKey;
    } else if (dayKey > lastSessionDay) {
      const gap = daysBetweenIstKeys(lastSessionDay, dayKey);
      currentStreak = gap === 1 ? currentStreak + 1 : 1;
      longestStreak = Math.max(longestStreak, currentStreak);
      lastSessionDay = dayKey;
    }

    if (monthKey > nextMonthKey) {
      nextMonthKey = monthKey;
      monthSessions = 1;
      monthReachedAtMs = completedAtMs;
    } else if (monthKey === nextMonthKey) {
      monthSessions += 1;
      monthReachedAtMs = completedAtMs;
    }
  }

  const recentSessionDays = [...recentSet].sort().slice(-14);

  // Personal bests per exercise
  const personalBests: Record<string, PersonalBestEntry> = {
    ...stats.personalBests,
  };
  const pbKey = personalBestKey(log.exerciseId ?? "", log.exerciseName);
  const currentPb = personalBests[pbKey];
  let bestCandidate: PersonalBestEntry | undefined;

  for (const s of sets) {
    const existingForCompare = bestCandidate ?? currentPb;
    if (isBetterPersonalBest(s, existingForCompare)) {
      bestCandidate = {
        exerciseId: log.exerciseId ?? "",
        name: log.exerciseName,
        muscleGroup: exerciseMuscleGroup ?? currentPb?.muscleGroup ?? "",
        weightKg: s.weightKg,
        reps: s.reps,
        volumeKg: s.weightKg > 0 ? s.weightKg * s.reps : s.reps,
        achievedAtMs: completedAtMs,
      };
    }
  }

  const beatenPbs: PersonalBestEntry[] = [];
  if (bestCandidate) {
    personalBests[pbKey] = bestCandidate;
    beatenPbs.push(bestCandidate);
  }

  // Badges
  const badges: Record<string, number> = { ...stats.badges };
  const newlyEarnedBadges: BadgeId[] = [];
  const earn = (id: BadgeId, condition: boolean) => {
    if (condition && badges[id] == null) {
      badges[id] = completedAtMs;
      newlyEarnedBadges.push(id);
    }
  };

  const maxWeightKg = Object.values(personalBests).reduce(
    (max, pb) => (pb.weightKg > max ? pb.weightKg : max),
    0
  );

  earn("first_session", totalSessions >= 1);
  earn("iron_week", hasIronWeek(recentSessionDays));
  earn("streak_10", longestStreak >= 10);
  earn("streak_30", longestStreak >= 30);
  earn("century", totalSessions >= 100);
  earn("heavy_hitter", maxWeightKg >= 100);
  earn(
    "year_one",
    joinedAtMs != null &&
      Number.isFinite(joinedAtMs) &&
      completedAtMs - joinedAtMs >= 365 * DAY_MS
  );

  return {
    nextStats: {
      totalSessions,
      currentStreak,
      longestStreak,
      lastSessionDay,
      recentSessionDays,
      monthKey: nextMonthKey,
      monthSessions,
      monthReachedAtMs,
      allTimeReachedAtMs,
      totalVolumeKg: stats.totalVolumeKg + logVolumeKg,
      personalBests,
      badges,
    },
    isPersonalBest: beatenPbs.length > 0,
    beatenPbs,
    newlyEarnedBadges,
    sessionAdded,
  };
}

/** Evaluates class-attendance badges (`early_riser` and `class_regular`). */
export function evaluateClassBadges(params: {
  existingBadges: Record<string, number>;
  attendedClasses: number;
  dawnClasses: number;
  nowMs: number;
}): BadgeId[] {
  const earned: BadgeId[] = [];
  if (params.dawnClasses >= 5 && params.existingBadges.early_riser == null) {
    earned.push("early_riser");
  }
  if (params.attendedClasses >= 20 && params.existingBadges.class_regular == null) {
    earned.push("class_regular");
  }
  return earned;
}

/** Counts consecutive skips starting from the newest log. */
export function consecutiveSkipCount(skippedFlagsNewestFirst: readonly boolean[]): number {
  let count = 0;
  for (const skipped of skippedFlagsNewestFirst) {
    if (!skipped) break;
    count += 1;
  }
  return count;
}

/** Alerts the trainer on every 3rd consecutive skip (3, 6, 9...). */
export function shouldAlertTrainerForSkips(
  skippedFlagsNewestFirst: readonly boolean[]
): boolean {
  const count = consecutiveSkipCount(skippedFlagsNewestFirst);
  return count >= 3 && count % 3 === 0;
}

/** Resets monthly counters when rolling into `newMonthKey`. */
export function rollStatsMonth(
  stats: MemberStatsState,
  newMonthKey: string
): MemberStatsState {
  if (stats.monthKey === newMonthKey && stats.monthSessions === 0) {
    return stats;
  }
  return {
    ...stats,
    monthKey: newMonthKey,
    monthSessions: 0,
    monthReachedAtMs: 0,
  };
}
