import assert from "node:assert/strict";
import test from "node:test";
import {
  resolveNotificationCategory,
  shouldDeliverPush,
} from "./notification_prefs";

test("essential pushes always deliver even when all toggles are off", () => {
  const muted = {
    notificationsEnabled: false,
    notificationPrefs: {
      reminders: false,
      announcements: false,
      leaderboard: false,
    },
  };
  assert.equal(shouldDeliverPush(muted, "reminders", true), true);
  assert.equal(shouldDeliverPush(muted, "announcements", true), true);
  assert.equal(shouldDeliverPush(muted, undefined, true), true);
});

test("category toggles control non-essential pushes independently", () => {
  const member = {
    notificationsEnabled: true,
    notificationPrefs: {
      reminders: true,
      announcements: false,
      leaderboard: false,
    },
  };
  assert.equal(shouldDeliverPush(member, "reminders", false), true);
  assert.equal(shouldDeliverPush(member, "announcements", false), false);
  assert.equal(shouldDeliverPush(member, "leaderboard", false), false);
});

test("legacy notificationsEnabled fallback applies when notificationPrefs is missing", () => {
  assert.equal(
    shouldDeliverPush({ notificationsEnabled: false }, "reminders", false),
    false
  );
  assert.equal(
    shouldDeliverPush({ notificationsEnabled: true }, "announcements", false),
    true
  );
  assert.equal(shouldDeliverPush({}, "leaderboard", false), true);
});

test("resolveNotificationCategory maps category or falls back to essential/general", () => {
  assert.equal(resolveNotificationCategory("reminders", false), "reminders");
  assert.equal(resolveNotificationCategory(undefined, true), "essential");
  assert.equal(resolveNotificationCategory(undefined, false), "general");
});
