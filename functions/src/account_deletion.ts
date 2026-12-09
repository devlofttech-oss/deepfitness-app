/**
 * What deleting an account writes over the member document.
 *
 * The document is overwritten rather than deleted: the rules treat a
 * missing member document as active, so an ID token that is still alive
 * could otherwise go on booking. `suspended` is a status every client
 * already knows and fails isActiveMember; an unknown status would read as
 * active in the app. `expiryDate` and `joinedAt` are left alone.
 *
 * Pure, so the exact fields are tested without an emulator.
 */
export function memberTombstone(deletedAt: unknown): Record<string, unknown> {
  return {
    name: "",
    email: "",
    phone: null,
    photoUrl: null,
    fcmTokens: [],
    gender: null,
    age: null,
    goal: null,
    heightCm: null,
    currentWeight: null,
    emergencyContact: null,
    trainerId: null,
    trainerName: null,
    referralCode: null,
    preferredUnit: "kg",
    themeMode: "dark",
    showOnLeaderboard: false,
    notificationsEnabled: false,
    notificationPrefs: {
      reminders: false,
      announcements: false,
      leaderboard: false,
    },
    mustChangePassword: false,
    profileCompletedAt: null,
    membershipStatus: "suspended",
    deletedAt,
  };
}

/**
 * The member's own rows, deleted outright: every query is `memberId ==
 * uid`. The shared exercise library, plans templates, classes and events
 * are not personal data and are never touched. Bookings are not here:
 * an active booking must give its place back first (releaseBooking).
 */
export const PERSONAL_COLLECTIONS = [
  "completion_logs",
  "measurements",
  "event_rsvps",
  "notifications",
  "video_reports",
  "exercise_notes",
  "progress_photos",
  "feedback",
  "saved_videos",
  "video_progress",
] as const;

/** Rows per delete batch; Firestore allows 500 writes, kept below it. */
export const DELETE_BATCH = 400;
