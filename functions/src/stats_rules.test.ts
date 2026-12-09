import assert from "node:assert/strict";
import { test } from "node:test";

import { BADGE_CATALOGUE } from "./badges";
import {
  applyCompletionLogToStats,
  consecutiveSkipCount,
  emptyMemberStats,
  evaluateClassBadges,
  hasIronWeek,
  isBetterPersonalBest,
  istDayKey,
  istHour,
  istMonthKey,
  rollStatsMonth,
  shouldAlertTrainerForSkips,
} from "./stats_rules";

const ist = (isoWithoutOffset: string) =>
  Date.parse(`${isoWithoutOffset}+05:30`);

test("IST helpers bucket timestamps by India wall clock", () => {
  // 2026-12-01 23:45 UTC is 2026-12-02 05:15 IST
  const utcLate = Date.parse("2026-12-01T23:45:00Z");
  assert.equal(istDayKey(utcLate), "2026-12-02");
  assert.equal(istMonthKey(utcLate), "2026-12");
  assert.equal(istHour(utcLate), 5);
});

test("personal best comparison prefers heaviest weight and breaks ties by reps", () => {
  assert.equal(isBetterPersonalBest({ weightKg: 0, reps: 0 }, undefined), false);
  assert.equal(isBetterPersonalBest({ weightKg: 0, reps: 10 }, undefined), true);
  assert.equal(
    isBetterPersonalBest({ weightKg: 20, reps: 5 }, { weightKg: 15, reps: 12 }),
    true
  );
  assert.equal(
    isBetterPersonalBest({ weightKg: 20, reps: 8 }, { weightKg: 20, reps: 6 }),
    true
  );
  assert.equal(
    isBetterPersonalBest({ weightKg: 20, reps: 6 }, { weightKg: 20, reps: 6 }),
    false
  );
  // Bodyweight exercise
  assert.equal(
    isBetterPersonalBest({ weightKg: 0, reps: 15 }, { weightKg: 0, reps: 12 }),
    true
  );
});

test("sessions dedup within the same IST day and streaks track consecutive days", () => {
  let state = emptyMemberStats("2026-12");

  // Day 1: two exercises -> 1 session, streak 1, first_session badge.
  let res = applyCompletionLogToStats({
    stats: state,
    log: {
      exerciseId: "ex-1",
      exerciseName: "Squat",
      skipped: false,
      sets: [
        { reps: 10, weightKg: 60 },
        { reps: 8, weightKg: 70 },
      ],
    },
    completedAtMs: ist("2026-12-01T07:00:00"),
    exerciseMuscleGroup: "Legs",
  });
  state = res.nextStats;
  assert.equal(state.totalSessions, 1);
  assert.equal(state.currentStreak, 1);
  assert.equal(state.longestStreak, 1);
  assert.equal(state.monthSessions, 1);
  assert.equal(state.totalVolumeKg, 10 * 60 + 8 * 70);
  assert.equal(res.isPersonalBest, true);
  assert.equal(state.personalBests["ex-1"].weightKg, 70);
  assert.equal(state.personalBests["ex-1"].muscleGroup, "Legs");
  assert.deepEqual(res.newlyEarnedBadges, ["first_session"]);

  // Same day second exercise -> still 1 session.
  res = applyCompletionLogToStats({
    stats: state,
    log: {
      exerciseId: "ex-2",
      exerciseName: "Deadlift",
      skipped: false,
      sets: [{ reps: 5, weightKg: 100 }],
    },
    completedAtMs: ist("2026-12-01T18:00:00"),
  });
  state = res.nextStats;
  assert.equal(state.totalSessions, 1);
  assert.equal(res.sessionAdded, false);
  assert.ok(res.newlyEarnedBadges.includes("heavy_hitter"));

  // Day 2 -> streak 2.
  res = applyCompletionLogToStats({
    stats: state,
    log: { exerciseId: "ex-1", exerciseName: "Squat", skipped: false, repsDone: 10 },
    completedAtMs: ist("2026-12-02T09:00:00"),
  });
  state = res.nextStats;
  assert.equal(state.totalSessions, 2);
  assert.equal(state.currentStreak, 2);

  // Day 3 -> streak 3.
  res = applyCompletionLogToStats({
    stats: state,
    log: { exerciseId: "ex-1", exerciseName: "Squat", skipped: false, repsDone: 10 },
    completedAtMs: ist("2026-12-03T09:00:00"),
  });
  state = res.nextStats;

  // Day 5 (missed Day 4) -> streak resets to 1, longest stays 3, iron_week earned (4 days inside 5 days)!
  res = applyCompletionLogToStats({
    stats: state,
    log: { exerciseId: "ex-1", exerciseName: "Squat", skipped: false, repsDone: 10 },
    completedAtMs: ist("2026-12-05T09:00:00"),
  });
  state = res.nextStats;
  assert.equal(state.totalSessions, 4);
  assert.equal(state.currentStreak, 1);
  assert.equal(state.longestStreak, 3);
  assert.ok(res.newlyEarnedBadges.includes("iron_week"));
});

test("skips do not add sessions, streaks, or volume", () => {
  const baseline = emptyMemberStats("2026-12");
  const res = applyCompletionLogToStats({
    stats: baseline,
    log: { exerciseId: "ex-1", exerciseName: "Squat", skipped: true },
    completedAtMs: ist("2026-12-01T10:00:00"),
  });
  assert.equal(res.sessionAdded, false);
  assert.equal(res.nextStats.totalSessions, 0);
  assert.equal(res.isPersonalBest, false);
});

test("iron week requires 4 distinct session days within 7 days", () => {
  assert.equal(
    hasIronWeek(["2026-12-01", "2026-12-02", "2026-12-03", "2026-12-07"]),
    true
  );
  assert.equal(
    hasIronWeek(["2026-12-01", "2026-12-03", "2026-12-06", "2026-12-09"]),
    false
  );
});

test("10-day streak and year-one badges unlock at thresholds", () => {
  let state = emptyMemberStats("2026-12");
  const joinedAtMs = ist("2025-11-01T08:00:00");
  for (let d = 1; d <= 10; d++) {
    const day = `${d}`.padStart(2, "0");
    state = applyCompletionLogToStats({
      stats: state,
      log: { exerciseId: "ex-1", exerciseName: "Squat", skipped: false, repsDone: 10 },
      completedAtMs: ist(`2026-12-${day}T09:00:00`),
      joinedAtMs,
    }).nextStats;
  }
  assert.equal(state.longestStreak, 10);
  assert.ok(state.badges.streak_10 != null);
  assert.ok(state.badges.year_one != null);
});

test("class badges unlock at 5 dawn classes and 20 attended classes", () => {
  const earned = evaluateClassBadges({
    existingBadges: {},
    attendedClasses: 20,
    dawnClasses: 5,
    nowMs: 1000,
  });
  assert.deepEqual(earned, ["early_riser", "class_regular"]);
});

test("consecutive skip alert fires every 3 skips in a row", () => {
  assert.equal(consecutiveSkipCount([true, true, false, true]), 2);
  assert.equal(shouldAlertTrainerForSkips([true, true, false]), false);
  assert.equal(shouldAlertTrainerForSkips([true, true, true, false]), true);
  assert.equal(shouldAlertTrainerForSkips([true, true, true, true, false]), false);
  assert.equal(
    shouldAlertTrainerForSkips([true, true, true, true, true, true, false]),
    true
  );
});

test("rollStatsMonth resets monthSessions for the new month", () => {
  const state = {
    ...emptyMemberStats("2026-11"),
    totalSessions: 40,
    monthSessions: 12,
    monthReachedAtMs: 999,
  };
  const rolled = rollStatsMonth(state, "2026-12");
  assert.equal(rolled.monthKey, "2026-12");
  assert.equal(rolled.monthSessions, 0);
  assert.equal(rolled.totalSessions, 40);
});

test("badge catalogue has all 9 expected badge ids", () => {
  assert.equal(BADGE_CATALOGUE.length, 9);
});
