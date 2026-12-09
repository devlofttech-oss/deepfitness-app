// Pure push preference evaluation so per-category settings (reminders,
// announcements, leaderboard) and legacy notificationsEnabled fallbacks can be
// verified with node:test without Firebase.

export type NotificationCategory = "reminders" | "announcements" | "leaderboard";

export interface NotificationMemberPrefs {
  notificationsEnabled?: unknown;
  notificationPrefs?: unknown;
}

/**
 * Decides whether a push notification should be sent to device tokens for
 * `member`. Essential notifications (booking confirmations/promotions/cancels,
 * event detail updates, membership lapse, trainer skip alerts) always deliver.
 */
export function shouldDeliverPush(
  member: NotificationMemberPrefs | undefined,
  category?: NotificationCategory,
  essential = false
): boolean {
  if (essential) return true;
  if (!member) return false;

  const legacyEnabled = member.notificationsEnabled !== false;
  const rawPrefs = member.notificationPrefs;

  if (rawPrefs && typeof rawPrefs === "object" && !Array.isArray(rawPrefs)) {
    const map = rawPrefs as Record<string, unknown>;
    if (category) {
      const toggle = map[category];
      if (typeof toggle === "boolean") return toggle;
      return legacyEnabled;
    }

    const toggles = [map.reminders, map.announcements, map.leaderboard].filter(
      (value): value is boolean => typeof value === "boolean"
    );
    if (toggles.length > 0) {
      return legacyEnabled && toggles.some(Boolean);
    }
  }

  return legacyEnabled;
}

export function resolveNotificationCategory(
  category?: NotificationCategory,
  essential = false
): string {
  if (category) return category;
  return essential ? "essential" : "general";
}
