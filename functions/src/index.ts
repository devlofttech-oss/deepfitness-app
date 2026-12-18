// Deep Fitness — Cloud Functions.
//
// Kept to the work a client cannot be trusted to do: privileged writes, push
// dispatch and scheduled jobs. Everything else stays client-direct against
// Firestore, with the security rules as the access control.

export {
  onMemberCreate,
  onMemberProfileChanged,
  setUserRole,
  createMember,
  syncErpMember,
  deleteOwnAccount,
  deleteMember,
  updateMemberLogin,
} from "./members";
export { sendAnnouncement } from "./announcements";
export { uploadExerciseMedia } from "./exercise_media";
export {
  bookSession,
  cancelBooking,
  cancelSession,
  onBookingCancelled,
  removeMemberFromSession,
} from "./bookings";
export {
  onEventRsvpCreated,
  onEventRsvpDeleted,
  onEventUpdated,
} from "./events";
export { onAssignedPlanCreated } from "./plans";
export {
  onMeasurementCreated,
  onMeasurementDeleted,
} from "./measurements";
export {
  awardClassBadges,
  onCompletionLogCreated,
  rollLeaderboardMonth,
} from "./stats";
export {
  classReminders,
  dailyReminders,
  eventReminders,
  inactivityNudge,
  lapseExpiredMemberships,
} from "./scheduled";
