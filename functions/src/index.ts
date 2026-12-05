// Deep Fitness — Cloud Functions.
//
// Kept to the work a client cannot be trusted to do: privileged writes, push
// dispatch and scheduled jobs. Everything else stays client-direct against
// Firestore, with the security rules as the access control.

export {
  onMemberCreate,
  setUserRole,
  createMember,
  deleteOwnAccount,
} from "./members";
export { sendAnnouncement } from "./announcements";
export {
  bookSession,
  cancelBooking,
  cancelSession,
  onBookingCancelled,
  removeMemberFromSession,
} from "./bookings";
export { onEventUpdated } from "./events";
export {
  classReminders,
  dailyReminders,
  eventReminders,
  inactivityNudge,
  lapseExpiredMemberships,
} from "./scheduled";
