import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { getMessaging } from "firebase-admin/messaging";
import { HttpsError, type CallableRequest } from "firebase-functions/v2/https";

import {
  FCM_BATCH_SIZE,
  chunkTargets,
  staleTokensByMember,
  type TokenTarget,
} from "./push_batches";
import {
  type NotificationCategory,
  resolveNotificationCategory,
  shouldDeliverPush,
} from "./notification_prefs";

initializeApp();

export const db = getFirestore();
export const auth = getAuth();
export const messaging = getMessaging();

export const Collections = {
  members: "members",
  /**
   * One marker per account an admin (or a staff tool) created, written
   * before the Auth user exists. onMemberCreate deletes any Auth user that
   * has neither this nor a member document: a self sign-up.
   */
  memberInvites: "member_invites",
  exercises: "exercises",
  workoutPlans: "workout_plans",
  assignedPlans: "assigned_plans",
  completionLogs: "completion_logs",
  /** Subcollection of assigned_plans, written by the member app. */
  progress: "progress",
  events: "events",
  eventRsvps: "event_rsvps",
  groupClasses: "group_classes",
  classSessions: "class_sessions",
  bookings: "bookings",
  announcements: "announcements",
  /** Every send, any audience, for the dashboard. Staff read only. */
  announcementLog: "announcement_log",
  /** One member's in-app inbox; written only here, with the Admin SDK. */
  notifications: "notifications",
  videoReports: "video_reports",
  measurements: "measurements",
  memberStats: "member_stats",
  leaderboards: "leaderboards",
  exerciseNotes: "exercise_notes",
  progressPhotos: "progress_photos",
  feedback: "feedback",
  staffDirectory: "staff_directory",
  savedVideos: "saved_videos",
  videoProgress: "video_progress",
  config: "config",
} as const;

export type Role = "member" | "trainer" | "admin";

/** The base fields every document carries. */
export function onCreate(by?: string) {
  return {
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    createdBy: by ?? null,
    deletedAt: null,
  };
}

export function onUpdate() {
  return { updatedAt: FieldValue.serverTimestamp() };
}

export function requireSignedIn(request: CallableRequest): string {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in first.");
  }
  return uid;
}

export function requireRole(
  request: CallableRequest,
  ...allowed: Role[]
): string {
  const uid = requireSignedIn(request);
  const role = request.auth?.token.role as Role | undefined;
  if (!role || !allowed.includes(role)) {
    throw new HttpsError(
      "permission-denied",
      "You do not have access to that."
    );
  }
  return uid;
}

/** `yyyy-MM-dd`, the key every day-scoped document uses. */
export function dayKey(date: Date): string {
  const month = `${date.getUTCMonth() + 1}`.padStart(2, "0");
  const day = `${date.getUTCDate()}`.padStart(2, "0");
  return `${date.getUTCFullYear()}-${month}-${day}`;
}

export function daysFromNow(days: number): Timestamp {
  return Timestamp.fromDate(new Date(Date.now() + days * 86_400_000));
}

/**
 * Sends one notification to a set of device tokens and prunes the ones the
 * service rejects.
 *
 * A token goes stale whenever an app is reinstalled, so without the pruning a
 * member's token array grows without limit and every send wastes quota on
 * addresses that will never deliver.
 */
export async function pushToTokens(
  memberId: string,
  tokens: string[],
  notification: { title: string; body: string },
  data: Record<string, string> = {}
): Promise<number> {
  const unique = [...new Set(tokens.filter((token) => token.length > 0))];
  if (unique.length === 0) return 0;

  const response = await messaging.sendEachForMulticast({
    tokens: unique,
    notification,
    data,
  });

  const stale: string[] = [];
  response.responses.forEach((result, index) => {
    const code = result.error?.code;
    if (
      code === "messaging/registration-token-not-registered" ||
      code === "messaging/invalid-registration-token" ||
      code === "messaging/invalid-argument"
    ) {
      stale.push(unique[index]);
    }
  });

  if (stale.length > 0) {
    await db
      .collection(Collections.members)
      .doc(memberId)
      .update({
        fcmTokens: FieldValue.arrayRemove(...stale),
        ...onUpdate(),
      });
  }

  return response.successCount;
}

/** Options for a push to one member. */
export interface PushOptions {
  /**
   * Sent even when the member has turned notifications off. Only for pushes
   * a member must not miss: a booking confirmed, promoted or cancelled, an
   * event they are going to changing, their membership lapsing.
   * Defaults to false: reminders, nudges and announcements honour the toggle.
   */
  essential?: boolean;

  /** Preference category checked on `members/{uid}.notificationPrefs`. */
  category?: NotificationCategory;
}

/** The topic every signed-in device subscribes to; audience "all". */
export const ALL_MEMBERS_TOPIC = "members-all";

type Notification = { title: string; body: string };

/** The in-app inbox row for one member, mirrored from a push. */
function inboxRow(
  memberId: string,
  notification: Notification,
  data: Record<string, string>,
  essential: boolean,
  category?: NotificationCategory
) {
  return {
    memberId,
    title: notification.title,
    body: notification.body,
    type: data.type ?? "general",
    category: resolveNotificationCategory(category, essential),
    route: data.route ?? "/notices",
    essential,
    readAt: null,
    sourceId:
      data.sourceId ?? data.announcementId ?? data.sessionId ?? data.eventId ?? null,
    ...onCreate(),
  };
}

/**
 * Sends to one member, honouring their notification preference.
 *
 * The inbox row is written first and always: even when the toggle holds the
 * push back, or the member has no device, so the in-app list matches what
 * the gym decided to tell them. Its id rides in the payload so opening the
 * push marks the row read.
 */
export async function pushToMember(
  memberId: string,
  notification: Notification,
  data: Record<string, string> = {},
  options: PushOptions = {}
): Promise<number> {
  const doc = await db.collection(Collections.members).doc(memberId).get();
  const member = doc.data();
  // A closed account gets nothing, not even an inbox row: a trigger that
  // runs after deleteOwnAccount must not leave the member's data behind.
  if (!member || member.deletedAt != null) return 0;

  const essential = options.essential === true;
  const row = await db
    .collection(Collections.notifications)
    .add(inboxRow(memberId, notification, data, essential, options.category));

  if (!shouldDeliverPush(member, options.category, essential)) return 0;

  const tokens: string[] = Array.isArray(member.fcmTokens)
    ? member.fcmTokens
    : [];
  return pushToTokens(memberId, tokens, notification, {
    ...data,
    notificationId: row.id,
  });
}

/**
 * Sends one notification to many members at once: a broadcast to a segment.
 *
 * Member documents are read in bulk and devices are sent to in batches of
 * 500, rather than one read and one send per member. Every member gets an
 * inbox row; only those with notifications on (or an essential send) get
 * the push. Stale tokens are pruned per member, as pushToTokens does.
 * Returns how many devices accepted it.
 */
export async function pushToMembers(
  memberIds: string[],
  notification: Notification,
  data: Record<string, string> = {},
  options: PushOptions = {}
): Promise<number> {
  const essential = options.essential === true;
  const ids = [...new Set(memberIds.filter(Boolean))];
  const targets: TokenTarget[] = [];
  const notificationIds = new Map<string, string>();

  for (let start = 0; start < ids.length; start += FCM_BATCH_SIZE) {
    const refs = ids
      .slice(start, start + FCM_BATCH_SIZE)
      .map((id) => db.collection(Collections.members).doc(id));
    const docs = await db.getAll(...refs);

    const batch = db.batch();
    for (const doc of docs) {
      const member = doc.data();
      if (!member || member.deletedAt != null) continue;
      const row = db.collection(Collections.notifications).doc();
      batch.set(
        row,
        inboxRow(doc.id, notification, data, essential, options.category)
      );
      notificationIds.set(doc.id, row.id);

      if (!shouldDeliverPush(member, options.category, essential)) continue;
      const tokens: unknown[] = Array.isArray(member.fcmTokens) ? member.fcmTokens : [];
      for (const token of tokens) {
        if (typeof token === "string") targets.push({ token, memberId: doc.id });
      }
    }
    await batch.commit();
  }

  let delivered = 0;
  for (const chunk of chunkTargets(targets)) {
    // sendEach rather than one multicast: each member's message carries
    // their own inbox row id.
    const response = await messaging.sendEach(
      chunk.map((target) => ({
        token: target.token,
        notification,
        data: { ...data, notificationId: notificationIds.get(target.memberId) ?? "" },
      }))
    );
    delivered += response.successCount;

    const stale = staleTokensByMember(
      chunk,
      response.responses.map((result) => result.error?.code)
    );
    for (const [memberId, tokens] of stale) {
      await db
        .collection(Collections.members)
        .doc(memberId)
        .update({ fcmTokens: FieldValue.arrayRemove(...tokens), ...onUpdate() });
    }
  }
  return delivered;
}
