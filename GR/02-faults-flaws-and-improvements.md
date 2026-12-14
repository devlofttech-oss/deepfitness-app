# Deep Fitness Mysore — Faults, Flaws, Drawbacks & Improvement Report

**Date:** 2026-12-10  
**Scope:** Full static audit of Flutter Member App (`lib/features/`, `lib/core/`, `lib/app/`), Flutter Web Admin Dashboard (`lib/admin/`), Cloud Functions (`functions/src/`, `functions/tools/`), Security Rules (`firestore.rules`, `storage.rules`), Platform Configs (`android/`, `ios/`, `web/`), and Repository Documentation (`docs/`).  
**Note:** No code was modified during this audit; all findings are directly observed in the current repository.

---

## Executive Severity Matrix

| Severity | Count | Summary of Highest-Risk Issues |
|---|---|---|
| **Critical** | 6 | Waitlist > 50 deadlocks cancellations & account deletion; `PlanBuilderDialog` dropdown crash; silent empty plan assignment while exercises load; `deleteProgressPhoto` deletes file before Firestore doc; `firestore.rules` `currentIndex` unlock bypass & `!exists(memberPath)` quirk; non-atomic `createMember` + `setMembership` partial failure. |
| **High** | 18 | `ActiveWorkoutController` wrong `planId` & broken PB comparison; `shouldDeliverPush` ignores `notificationsEnabled: false`; `NotificationHandler._reregister` resets opt-out; `pushToTokens` missing 500-token chunking; `cancelSession` 500-write tx limit; `BodyGoalScreen` snapshot race; trainer lockout vs RBAC contradiction; `StaffDeniedScreen` redirect loop; client-side `isLapsed` clock bypass; iOS missing `GoogleService-Info.plist`; `EditProfileScreen` cannot clear emergency contact; `ActiveWorkoutScreen` `build()` state mutation & weight-prefill race. |
| **Medium** | 27 | Daily expiry push spam; `inactivityNudge` nudges day-0 users & aborts on error; consecutive skip alert fires every skip >= 9; re-booking suppresses reminders; `top-10` weight sync can null `currentWeight`; video slider Firestore write flood; double-tap booking races; stale caches (`workoutReportProvider`, `upcomingEventsProvider`, `planHistoryProvider`, `adminMembersProvider`); admin client-side search/stats over partial pages; missing past events/sessions/member-delete in admin; `ReportScreen` `"X of X"` vs `"Y%"` mismatch; leaderboard #101+ misleading copy. |
| **Low / Hygiene** | 12 | Dual v1/v2 themes breaking light mode; dead code (`VolumeChart`, `BookingDecision.book`, `dayKey()`); stale `docs/module-status.md` & `docs/README.md`; misspelled Firebase project ID `deepfitess-app`; unrelated `dandiya-night-2026/` Next.js app in repo; `pubspec.yaml` SDK `^3.14.0` failing local Flutter `3.44.6`; missing `eslint` in `functions/package.json`. |

---

## 1. Critical & High-Severity Bugs and Data Integrity Flaws

### 1.1 Backend & Cloud Functions (`functions/src/`)

1. **[Critical] Waitlist > 50 permanently breaks cancellations and account deletion (`bookings.ts:272-292`, `booking_decision.ts:9`, `members.ts:464`)**
   - `bookSession` (`bookings.ts:152-254`) does **not** cap `waitlistCount`. However, `releaseInTransaction` queries `.limit(WAITLIST_RENUMBER_CAP + 1)` (`51`) and throws `failed-precondition` whenever `queue.size > 50`.
   - Once 51+ members join a waitlist, **nobody can call `cancelBooking`, `removeMemberFromSession`, or `deleteOwnAccount`** (if they hold an active/waitlisted booking on that session).
2. **[High] Re-booking a cancelled session suppresses class reminders (`bookings.ts:203-212`, `scheduled.ts:125`)**
   - When re-booking a previously cancelled `bookings/{sessionId}_{uid}` document, `bookSession` calls `tx.update` without clearing `reminderSentAt` or `promotedAt`. If a reminder was already sent before the prior cancellation, `classReminders` skips sending a reminder for the new booking.
3. **[High] Legacy `onBookingCancelled` corrupts waitlist ordering (`bookings.ts:36-114`)**
   - Promotes `waitlist.docs[0]` without renumbering remaining waitlisted rows (`2, 3, ...`), leaving position gaps that collide with `decideBook`'s `waitlistCount + 1`.
4. **[High] `shouldDeliverPush` ignores master `notificationsEnabled: false` (`notification_prefs.ts:25-44`)**
   - When a `category` (`reminders`, `announcements`, `leaderboard`) is supplied, `shouldDeliverPush` returns `map[category]` directly without checking `member.notificationsEnabled !== false`, whereas uncategorized pushes check `legacyEnabled`.
5. **[High] `pushToTokens` has no 500-token chunking (`shared.ts:120-158`)**
   - `messaging.sendEachForMulticast({ tokens: unique, ... })` sends all tokens in one call. If a user accumulates >500 tokens in `fcmTokens`, FCM rejects the entire request.
6. **[High] `createMember` vs `onMemberCreate` race & partial failure (`members.ts:54-133, 172-330`)**
   - `auth.createUser` triggers `onMemberCreate` asynchronously while `createMember` is still setting claims, incrementing `config/counters.memberNumber`, and writing `members/{uid}`. Failures mid-way leave orphaned Auth users, `member_invites/{uid}`, and wasted member numbers.
   - `createMember` also passes unvalidated `phone` directly to `auth.createUser` (surfacing a generic `"internal"` error on invalid phones), writes `Number(request.data.age)` without `NaN`/range checks, and puts `"Change your password after your first sign-in."` in `inviteText` even for phone-only accounts (`mustChangePassword: false`).
   - `onMemberCreate` uses a v1 post-create delete rather than a blocking Auth trigger, leaving a brief window where a self-signed-up Auth user exists.
7. **[Medium] `deleteOwnAccount` partial execution on mid-loop failure (`members.ts:442-531`)**
   - Calls `auth.revokeRefreshTokens` and loops over `releaseBooking` before deleting personal collections. If a later `releaseBooking` fails (e.g., >50 waitlist), earlier bookings and token revocation have already occurred even though the error claims `"Nothing else was deleted"`.
8. **[Medium] `syncCurrentWeight` top-10 query can wipe `currentWeight` (`measurements.ts:23-48`, `measurement_rules.ts:23`)**
   - Queries `.limit(10)` measurements and filters `deletedAt != null` in memory. Soft-deleting the 10 newest measurements causes `pickLatestWeight` to return `null`, overwriting `members/{uid}.currentWeight = null` even when valid older entries exist. Lacks a transaction.
9. **[Medium] Consecutive skip alert fires on every skip from #9 onward (`stats.ts:286-293`, `stats_rules.ts:338-343`)**
   - Queries `.limit(9)` logs and checks `count >= 3 && count % 3 === 0`. At 10, 11, 12+ consecutive skips, `count` stays capped at `9` (`9 % 3 === 0`), alerting the trainer on every single skip. Also races if two skips land concurrently.
10. **[Medium] `stats.ts` leaderboard sync outside transaction & attendance assumptions (`stats.ts:321-327, 401`, `stats_rules.ts:212-219`)**
    - `syncLeaderboardForMember` runs outside `onCompletionLogCreated`'s transaction, allowing concurrent completions to overwrite newer leaderboard totals with stale counts.
    - `awardClassBadges` treats every past `status == "booked"` row with `attended !== false` as attended, awarding `Early Riser` and `Class Regular` to no-shows unless staff explicitly mark non-attendance.
11. **[Medium] Daily scheduled job bugs (`scheduled.ts:248-309`)**
    - `warnExpiringMemberships` pushes expiring members **every day for 7 days** (no `expiryWarningSentAt` deduplication).
    - `inactivityNudge` ignores `joinedAt` (nudging brand-new members on Monday morning) and has no per-member `try/catch` (one error aborts remaining nudges).
    - `lapseExpiredMemberships` does not cancel/release future `bookings` when a member lapses.
    - `classReminders` and `eventReminders` stamp `reminderSentAt` permanently—rescheduling a class/event does not reset it, and if `pushToMember` fails, the reminder is never retried.

### 1.2 Member App (`lib/features/` & `lib/core/`)

12. **[Critical] `deleteProgressPhoto` deletes Storage file before Firestore metadata (`lib/features/progress/data/progress_repository.dart:142-151`)**
    - If `firestore.collection(...).doc(...).delete()` fails (network drop, rules), the image file is permanently destroyed while the Firestore tile stays broken.
13. **[High] `ActiveWorkoutController.recordCompletedExercise` passes `exerciseId` instead of `planId` (`active_workout_controller.dart:115`)**
    - Calls `ensureStarted(planId: exerciseId, dayLabel: dayLabel)`, corrupting `workoutSessionId` whenever a session was not pre-started.
14. **[High] Broken cross-exercise PB comparison (`active_workout_controller.dart:177-181`, `plan_complete_screen.dart:55-62`)**
    - `_evaluateBest` compares `existingHit` from a *different* exercise in the same session against the current exercise (`existingHit.weightKg >= top.weightKg && existingHit.reps >= top.reps`), and `personalBestBeatLine` can print `"by 0 reps"` or negative reps on floating-point lb-to-kg conversion edge cases.
15. **[High] `ActiveWorkoutScreen` mutates state inside `build()` and races with weight prefill (`active_workout_screen.dart:162-173, 398-445`)**
    - `_syncExercise` and `_prefillWeightsFromLastLog` mutate `_sets` directly during `build()`.
    - `_toggleSetLogged` does not set `_userEditedAnySet = true`, so if `lastLogForExerciseProvider` resolves after the user logs Set 1 at `0 kg`, the async callback overwrites the already-logged set's weight.
    - `_syncExercise` does not reset `_restRemainingSeconds` or `_restFinishedBanner` if `currentIndex` advances externally (e.g. via `/plan/skip`).
16. **[High] `NotificationHandler._reregister` silently re-subscribes opted-out users (`notification_handler.dart:69-77`, `messaging_service.dart:43-55`)**
    - On FCM token refresh, `_reregister()` calls `registerToken(uid)` without `announcementsEnabled`, defaulting to `true` and re-subscribing the device to `members-all` even if the user disabled Gym Announcements in Settings.
17. **[High] `EditProfileScreen` cannot clear an emergency contact (`edit_profile_screen.dart:291-293`, `member_repository.dart:81-84`)**
    - Passing `emergencyContact: null` when fields are emptied causes `updateProfile` to omit `'emergencyContact'` from the Firestore update map, preserving the old contact forever.
18. **[High] `BodyGoalScreen` navigation race (`body_goal_screen.dart:114-123`, `router.dart:120-122`)**
    - Calls `router?.go('/')` immediately after `completeBodyProfile` before `_memberSub` updates `AuthSession`, causing `appRouterProvider` to bounce back to `/profile-setup` if the snapshot is slightly delayed.
19. **[Medium] Direct skip from Exercise Detail & post-completion summary lose session metrics (`exercise_v2_screen.dart:184`, `plan_complete_screen.dart:98, 111-118`)**
    - Skipping directly from `ExerciseV2Screen` leaves `activeWorkoutSessionProvider` as `null` (`startedAt`/`workoutSessionId` omitted from `CompletionLog`).
    - Tapping `VIEW WORKOUT SUMMARY` after `_done()` clears `activeWorkoutSessionProvider` renders `DURATION: —`, `SETS DONE: 0`, `VOLUME: —`.
20. **[Medium] Offline `WriteBatch` vs Transaction in `AssignedPlanRepository.recordOutcome` (`assigned_plan_repository.dart:178-292`, `plan_progress.dart:6-7, 205`)**
    - Uses `WriteBatch` with hardcoded `progressExists: false` rather than a transaction, and when offline (`unawaited(batch.commit()...)`), errors are silently swallowed.
21. **[Medium] `lastLogForExercise` misses completed logs after 5 skips (`assigned_plan_repository.dart:153-164`)**
    - `.limit(5)` returns `null` if the 5 newest logs for an exercise were skipped, and `lastLogForExerciseProvider` is never invalidated on exercise completion.
22. **[Medium] Duplicate video players / WebViews playing simultaneous audio (`exercise_v2_screen.dart:224-290`, `video_player_screen.dart:229-251`, `class_detail_screen.dart:68`)**
    - Opening fullscreen in `ExerciseV2Screen` mounts a second `DfLoopingVideo` alongside the card video.
    - Navigating `ClassDetailScreen` -> `VideoPlayerScreen` -> fullscreen mounts up to 3 simultaneous `VideoPlayerView` WebViews.
    - `DfLoopingVideo` (`df_looping_video.dart:78-89`) also leaks its controller if `initialize()` / `play()` throws before widget disposal.
23. **[Medium] `deleteAccountFlow` context safety & false error banner (`profile_screen.dart:416-458`, `auth_controller.dart:205-209`)**
    - `deleteAccountFlow` uses `navigator` and `ScaffoldMessenger` across `await` without `context.mounted` checks, and `AuthController._memberSub` observing the deleted `members/{uid}` doc can trigger `accountNotSetUpProvider.notifier.show()`, flashing `"This account is not set up for the app"` after intentional deletion.
24. **[Medium] Unhandled async errors & silent validation failures across member screens**
    - `SettingsScreen` (`settings_screen.dart:54-126`) invokes repository setters without `try/catch` or UI error feedback.
    - `WeightLogScreen`, `ProgressPhotosScreen`, `LeaderboardScreen`, `AnnouncementsController.loadMore`, `VideoPlayerScreen._toggleSave`/`_reportBroken`, and `saveMemberExerciseNote` lack `try/catch` error banners.
    - `MyBookingsScreen._BookingCard._confirmCancel` (`my_bookings_screen.dart:386-388`) ignores `cancel()` returning `false`.
    - `EditProfileScreen` (`edit_profile_screen.dart:173-218`) silently ignores invalid/non-positive height or weight edits instead of validating like `BodyGoalScreen`.
    - `ReferFriendScreen` (`refer_friend_screen.dart:29`) calls `member.id.substring(0, 6)` without length check (`RangeError` risk on short IDs).

### 1.3 Admin Dashboard (`lib/admin/`)

25. **[Critical] `PlanBuilderDialog` crashes (`DropdownButton` assertion) when removing items from `_addWeek` (`admin_plans_screen.dart:421, 538-547`)**
    - `_addWeek` is not clamped when `_remove` or `_move` eliminates the last exercise in that week, leaving `_addWeek` outside `1..lastWeek` and triggering a Flutter `DropdownButton` assertion crash.
26. **[Critical] Assigning or editing plans while `adminExercisesProvider` is still loading silently creates empty plans (`admin_plans_screen.dart:27, 63`, `plan_assignment.dart:67-78`)**
    - Reads `ref.read(adminExercisesProvider).value ?? const []` without checking loading/error state. If the exercise library has not loaded yet, `snapshotExercises` drops every exercise and assigns an empty `exercises: []` plan.
27. **[Critical] Non-atomic `createMember` + `setMembership` partial failure (`admin_repository.dart:97-125`, `add_member_dialog.dart:214-228`)**
    - Calls `createMember` callable, then performs a separate client Firestore write `setMembership` for `expiryDate`. If the second write fails, the Auth user & member doc exist without expiry while the dialog stays open showing an error (never showing `_CredentialsDialog`) and retrying fails with email-already-in-use.
28. **[High] `ImageField` ignores `widget.initialUrl` updates — "Remove banner" leaves stale preview (`image_field.dart:39-40`, `admin_banner_screen.dart:76-90`)**
    - `ImageField` initializes `_url` without `didUpdateWidget`, so clearing `homeBannerProvider` leaves the old banner visible inside `ImageField`.
29. **[Medium] Cancelling time picker silently commits `00:00` IST (`admin_events_screen.dart:266-278`, `admin_classes_screen.dart:507-520`)**
    - Both `EventDialog` and `_SessionDialog` use `time?.hour ?? 0, time?.minute ?? 0` when the user cancels `showTimePicker` after picking a date.
30. **[Medium] Silent validation & swallowed mutation errors in Admin dialogs**
    - `_ExerciseDialog`, `PlanBuilderDialog`, `GroupClassDialog`, and `_SessionDialog` silently do nothing on invalid/empty required fields, accept `<= 0` sets/reps/duration, provide no way to clear attached images/videos, and `GroupClassDialog` uploads thumbnails for unsaved classes to `classes/new/` (orphaned if cancelled).
    - `EditMemberLoginDialog._save` (`edit_member_login_dialog.dart:139-161`) only catches `RepositoryFailure`, leaving `_busy = true` forever on any other exception.
    - `AdminExercisesScreen._delete`, `AdminPlansScreen._build`, and `AdminEventsScreen._delete` discard `adminActionProvider.notifier.run(...)` return values with no feedback; `AdminBannerScreen` treats `banner.hasError` as `'No picture yet...'`.

---

## 2. Security, RBAC & Validation Flaws

1. **[Critical] `firestore.rules` allows members to bypass sequential workout unlock (`firestore.rules:170-179, 186-188`)**
   - `assigned_plans/{planId}` allows members to update `['currentIndex', 'status', 'updatedAt']` directly without requiring a `progress` subcollection doc or `completion_logs` entry. As the rule comment itself admits, a member using the SDK can jump `currentIndex` to the end or mark a plan `completed` without doing any exercises.
2. **[Critical] `isActiveMember(uid)` returns `true` when `members/{uid}` does not exist (`firestore.rules:51-60`)**
   - `!exists(memberPath(uid)) || (...)` evaluates to `true` for any token with a `role` claim whose `members/{uid}` document is missing or deleted, allowing writes to `assigned_plans`, `completion_logs`, and `event_rsvps`.
3. **[High] Trainer RBAC contradiction: trainers are completely locked out of the dashboard (`auth_controller.dart:19`, `admin_shell.dart:200`, `admin_controllers.dart:143-148`)**
   - `isWebPortalRoleAllowed(role)` returns `role == UserRole.admin`, blocking `UserRole.trainer` at both `appRouterProvider` and `AdminShell`. Yet `isAdminProvider` and `AdminMemberDetailScreen` explicitly document and gate features *assuming trainers have dashboard access*.
4. **[High] `Notices` admin route is not gated by `isAdminProvider` (`admin_shell.dart:41-45`)**
   - `/admin/announcements` is unconditionally listed in `AdminShell._destinations` despite `isAdminProvider` stating announcements are admin-only.
5. **[High] `StaffDeniedScreen` `"Back to Sign In"` button loops to `/` on web (`staff_denied_screen.dart:51-54`, `router.dart:125-131`)**
   - Calls `context.go('/sign-in')` without signing out; `appRouterProvider` immediately redirects `AuthStage.ready` users off `/sign-in` back to `/` (and then to `/admin/*` or home).
6. **[High] Client-side `Member.isLapsed` uses manipulable device clock (`member.dart:337`)**
   - Uses `DateTime.now()`, which can be bypassed locally by setting the phone date backward (though `firestore.rules` `request.time` and `bookSession` server checks still block server writes).
7. **[High] Unvalidated notification `route` / `deepLink` (`app_notification.dart:41`, `notification_handler.dart:123`, `announcements.ts:49`)**
   - Client only checks `route.startsWith('/')` and server accepts arbitrary strings. Unknown routes throw `GoRouter` errors and `/admin*` routes drop members onto `/staff-denied`.
   - `NotificationHandler._openFor` uses `router.go(...)` for non-shell paths, stranding `DfTopBar`'s back button.
8. **[High] Missing client-side 2 MB size cap on profile & progress photo uploads (`storage_service.dart:60-90`, `image_resizer.dart:18`)**
   - `uploadContentImage` checks `kMaxContentUploadBytes` (2 MB), while `uploadProfilePhoto` and `uploadProgressPhoto` skip the check (and `image_resizer.dart:18` cites a 5 MB limit).
9. **[Medium] `setUserRole` lacks caller self-demotion guard & user existence check (`members.ts:138-163`)**
   - An admin can demote themselves (locking out the sole admin), and `members.doc(uid).set({ role }, { merge: true })` can create a partial `members/{uid}` document lacking `deletedAt: null` if passed an invalid/unprovisioned UID.
10. **[Medium] `bookSession` reads member status outside transaction & allows past sessions (`bookings.ts:134-139, 152-231`)**
    - `assertMemberCanBook` runs before `db.runTransaction` (minor TOCTOU window if membership lapses concurrently), and `bookSession` does not block booking a `class_sessions` doc whose `startsAt` is already in the past.
11. **[Medium] Android release signing fallback (`android/app/build.gradle.kts:64-73`)**
    - Silently falls back to the `debug` keystore when `android/key.properties` is missing—safe only because `ci.yml` runs a `keytool` certificate check, but dangerous if someone builds a release APK/AAB locally for distribution.
12. **[Medium] `WebView` `allowNavigation` subframe issue (`video_player_view.dart:19-33`)**
    - Checks `url.startsWith(groupClass.embedUrl)` without inspecting `NavigationRequest.isMainFrame`, risking blocks on internal YouTube/Vimeo/Drive iframe sub-resources.
13. **[Low] `sendAnnouncement` `audience: "all"` skips `notifications` inbox (`announcements.ts:85-113`)**
    - Broadcasts go only to FCM topic `members-all` + `announcements` collection (no per-member `notifications` rows, unlike `active`/`lapsed`/`session`/`event`/`manual`), making `UNREAD` tab tracking inconsistent for broadcast notices.

---

## 3. Scalability, Concurrency & Performance Bottlenecks

1. **[High] `cancelSession` 500-write Firestore transaction limit (`bookings.ts:407-441`)**
   - Queries all `booked`/`waitlisted` rows with no `.limit()` and updates every row + the session in one transaction. At >= 500 bookings + waitlisted rows, `cancelSession` fails atomically. Also loops `pushToMember` sequentially instead of `pushToMembers`.
2. **[High] `pushToMembers` sits at exact 500-write batch boundary (`shared.ts:258-307`)**
   - Chunks `WriteBatch` by `FCM_BATCH_SIZE` (`500`), leaving zero margin for extra writes, and runs sequential unguarded `.update()` calls for stale token cleanup (which throw if a member was concurrently deleted).
3. **[High] Unbounded full-collection reads & N+1 loops in Cloud Functions**
   - `rollLeaderboardMonth` (`stats.ts:472`): reads the entire `member_stats` collection into memory.
   - `awardClassBadges` (`stats.ts:380-459`): reads all members and runs N+1 sequential `bookings` queries, transactions, and pushes inside a 60s default scheduled timeout.
   - `pushEventFillingUp` (`events.ts:123-130`), `onEventUpdated` (`events.ts:47-63`), `lapseExpiredMemberships` (`scheduled.ts:53-75`), `sendAnnouncement` (`announcements.ts:143-175`, except `manual`), and `deleteOwnAccount` (`members.ts:456-487`): perform unbounded queries and/or sequential push/delete loops.
   - `classReminders` & `eventReminders` (`scheduled.ts:90-234`): run N+1 per-booking / per-RSVP transactions and sequential pushes every 15 minutes.
4. **[High] Video slider floods Firestore on drag (`video_player_screen.dart:156-165, 349`)**
   - `Slider.onChanged` invokes `saveVideoProgress` on every drag frame while `watchVideoProgress` streams updates back, creating a write storm and slider jitter.
5. **[High] N+1 Firebase Storage calls & immortal URL cache (`progress_photos_screen.dart:513-534`, `progress_providers.dart:48-53`)**
   - Up to 60 thumbnails each fire individual `getDownloadURL` requests, and `progressPhotoUrlProvider` is not `autoDispose` (caching expired URLs or errors indefinitely).
6. **[High] Admin N+1 queries & 3,000-doc bulk load (`admin_repository.dart:751-760, 860-875`, `admin_controllers.dart:82-86`, `changed_by.dart:9-24`)**
   - `eventRsvps` executes up to 50 individual `members/{uid}` reads; `duplicatePlan` awaits `exercises/{id}` reads sequentially in a loop; `ChangedByLine` triggers per-UID `members/{uid}` reads per list row; `AdminExercisesList` loads up to 3,000 exercises at once.
7. **[Medium] Client-side search, filters & stats operate only on partial paginated pages (`admin_members_screen.dart:34-49, 115-123`, `admin_member_detail_screen.dart:543-561`, `admin_announcements_screen.dart:398-439`)**
   - `AdminMembersScreen` calculates totals/pill counts and searches only the 25-per-page loaded subset (and hides `LoadMoreRow` whenever searching or filtering). Unloaded members cannot be found at all.
   - `_updateFromTemplate` only checks loaded `adminPlansProvider` pages instead of fetching `workout_plans/{planId}`.
8. **[Medium] Unbounded Firestore streams in Member App**
   - `watchLogsForPlan` (`assigned_plan_repository.dart:128-143`), `watchExerciseNotes` (`progress_repository.dart:168-178`), `watchMyRsvps` (`event_repository.dart:92-103`), `watchMyBookings` & `watchAllMyBookings` (`booking_repository.dart:112-148`), `watchClasses`, `watchSavedVideos`, and `watchVideoProgress` (`group_class_repository.dart:17-86`) have **no `.limit(...)`**.
9. **[Medium] Hard caps with missing pagination UI**
   - `AdminClassesScreen` never calls `ClassesController.loadMore()`, hiding classes past page 1; `AdminEventsScreen` caps at 50 upcoming events; `sessionBookings` caps at 100; `sentNotices` caps at 50; `PlanHistoryV2Screen` caps at 20 (`FutureProvider` with no load-more); `EventsScreen` never surfaces `UpcomingEventsController.capped` (`AppConstants.eventsCappedMessage` is unused).
   - `watchMeasurements` (limit 100) and `watchProgressPhotos` (limit 60) filter `!isDeleted` *after* `.limit(...)`, losing capacity to soft-deleted docs.

---

## 4. Race Conditions & Stale State Bugs

1. **[High] `PagedAdminList.loadMore()` concurrency race (`admin_controllers.dart:46-58`, `announcements_controller.dart:23-34`)**
   - Both check `state.isLoading`, but never set loading state or an in-flight lock during `loadMore()`, so double-tapping `Load more` fires duplicate queries and appends duplicate rows.
2. **[High] Shared `adminActionProvider` overwrites concurrent operations (`admin_controllers.dart:114-141`, `deleted_items_dialog.dart:101-117`)**
   - A single global `AsyncNotifier<void>` handles all admin mutations; concurrent clicks overwrite loading/error states, and `DeletedItemsDialog._restore` has no per-row busy lock.
3. **[High] `AuthController` concurrent `terminate()` / `clearPersistence()` (`auth_controller.dart:231-235, 312-350`)**
   - `_tokenSub` (`tokenUser == null`) calls `_clearLocalCaches()` concurrently with `authStateChangesProvider` triggering `AuthController.build()`. Meanwhile `MessagingService` (`messaging_service.dart:14`) holds `FirebaseFirestore.instance` directly rather than `firestoreProvider`.
4. **[High] `ProfileController` retains stale errors & tears down live session (`profile_controller.dart:103, 114`)**
   - Non-`autoDispose` provider retains `AsyncError` across navigations; successful saves call `ref.invalidate(authControllerProvider)`, tearing down and rebuilding all Auth/Firestore/FCM subscriptions even though `_memberSub` already streams `members/{uid}`.
5. **[Medium] Stale caches after mutations**
   - `workoutReportProvider` (`report_controller.dart:24-41`) and `planHistoryProvider` (`assigned_plan_controller.dart:70-77`) are `FutureProvider`s never invalidated when workouts complete/skip.
   - `upcomingEventsProvider` (`events_controller.dart:11-39`) is never invalidated after RSVP toggles (leaving `rsvpCount` stale on `EventsScreen` and `MyBookingsScreen`), and `EventDetailScreen._toggleRsvp` immediately invalidates `eventProvider` before the `onEventRsvpCreated`/`Deleted` Cloud Function finishes updating `rsvpCount`.
   - `AdminMemberDetailScreen._changeRole` does not invalidate `adminMembersProvider` or `adminStaffProvider`; `AdminEventsScreen._RsvpListDialog._remove` does not invalidate `upcomingEventsProvider`.
6. **[Medium] Double-tap booking & cancellation races (`classes_screen.dart:715-723`, `class_detail_screen.dart:219-235`, `my_bookings_screen.dart:337-341`)**
   - Action buttons do not disable while `bookingControllerProvider.isLoading` is true; `BookingController.book` only catches `RepositoryFailure` (non-repository exceptions escape uncaught).
7. **[Medium] Stale `DateTime.now()` query snapshots (`booking_repository.dart:74-109`, `home_screen.dart:115, 452`, `gym_info_screen.dart:35`)**
   - `watchSessions` / `watchUpcomingSessions` freeze `DateTime.now()` at subscription start, so past sessions accumulate in `upcomingSessionsProvider` (and `ClassDetailScreen` lacks an `isPast` check).
   - `HomeScreen._QuickMetricsRow` reads `stats?.currentStreak` instead of `stats?.effectiveCurrentStreak()`, displaying stale streaks after missed days.
   - `HomeScreen._WeekStrip` shares `workoutReportProvider` with `ReportScreen` (`reportRangeProvider`), so changing the range on Reports mutates Home's "THIS WEEK" strip.
8. **[Medium] Web admin check duplicated between `SignInScreen` & `AuthController` (`sign_in_screen.dart:110-118`, `auth_controller.dart:149-158`)**
   - Both independently call `currentRole()`, set `webLoginDeniedProvider`, and call `signOut()`, racing on `FirebaseAuth` state.

---

## 5. Feature Gaps, UX Drawbacks & Platform Incomplete Items

### 5.1 Platform & Deployment Gaps
1. **iOS missing `GoogleService-Info.plist` & Xcode push setup (`ios/Runner/`, `docs/ios-setup.md`)**: `ios/Runner/GoogleService-Info.plist` does not exist on disk or in `project.pbxproj`. Phone auth `CFBundleURLTypes` (`REVERSED_CLIENT_ID`) and `UNUserNotificationCenter.current().delegate` in `AppDelegate.swift` are also absent, and APNs setup requires a Mac + Apple Developer portal.
2. **Android & iOS deep links unconfigured (`AndroidManifest.xml`, `Info.plist`)**: Neither platform declares App Links / Universal Links or custom URL schemes, despite `docs/` hosting `account-deletion.html` and email/push links referencing routes.
3. **Android `allowBackup` default (`AndroidManifest.xml`)**: `android:allowBackup` is not explicitly set to `false` (Android defaults to `true`, backing up app prefs/caches).

### 5.2 Member App UX & Logic Drawbacks
4. **No "Forgot password?" UI (`sign_in_screen.dart`)**: `AuthService.sendPasswordReset` exists in code but has no button on `SignInScreen`. Also, if `changePassword` succeeds on `ChangePasswordScreen` and `clearMustChangePassword` fails, the user is stuck with their old password invalidated.
5. **Workout execution UX restrictions (`active_workout_screen.dart`, `plan_v2_screen.dart`)**:
   - Cannot finish an exercise early (e.g., 2 of 3 sets) or add/remove sets.
   - `_EditSetSheet` cannot go below 1 rep and has no keyboard input for high-rep sets; `_nudgeWeight` resets cursor position.
   - `PlanV2Screen` does not show which completed exercises were skipped vs completed, and tapping a finished day only opens its first exercise (`g.startIndex`).
6. **Workout Report contradictions & DST/range flaws (`report_screen.dart:420-424`, `workout_report.dart:154-158, 184`, `report_range.dart:20-31`)**:
   - `BY PLAN` renders `"5 of 5 completed"` alongside `"17%"` (mixing `logged` denominator in text with `planSize` in `rate`).
   - `DAY STREAK` on the `WEEK` tab is capped at 7 (only counts logs within the selected range) and shows `0` on past `CUSTOM` ranges.
   - `ReportRange` uses `Duration(days: ...)` in local time, which drifts by 1 hour across DST boundaries.
7. **Progress & Gamification UX gaps**:
   - **Leaderboard #101+ (`leaderboard_screen.dart:192, 208-210`)**: Members ranked outside the top 100 are told `'Finish a workout to get on the board'` / `'—'`. `name.substring(0, 1)` can split UTF-16 emoji surrogate pairs.
   - **Weight Log (`weight_log_screen.dart`)**: No date picker when logging weight; tap-anywhere-to-delete has no visible delete icon; `TREND` header shows `last -> first` while the chart switches to monthly end-of-month samples for `>= 2` months.
   - **Progress Photos (`progress_photos_screen.dart`)**: Allows selecting the same photo for `BEFORE` and `NOW` or inverting dates (producing inverted weight deltas with `.abs()` days); `_PhotoDetailsSheet` silently drops non-numeric weights without validation.
8. **Classes & Events UX gaps**:
   - `_selectedCategory` is shared across `ON DEMAND` and `LIVE SCHEDULE` in `ClassesScreen`, `DayPicker` hides sessions >7 days out, `_LiveScheduleBody` has no empty state, and `HomeScreen._TodaysClassesSection` does not filter `isCancelled` sessions.
   - `MyBookingsScreen` omits in-progress events from `UPCOMING` and omits all past events from `PAST`.
   - `RsvpController.toggle` blocks **lapsed members from withdrawing existing RSVPs**; `EventsScreen` shows `'RSVP'` badge alongside `'HAPPENING NOW'` even though RSVPs are closed; `EventDetailScreen` shows `reminderNote` even after an event starts or while lapsed.
   - `VideoPlayerView` has no actual playback sync (`_ResumeProgressCard` is a manual slider only).
9. **Small UI & Date Bugs**:
   - `RenewalScreen` (`renewal_screen.dart:47`) mixes `formatIstDate(expiry)` with `expiry.year` (device local), risking wrong year around IST midnight on Dec 31.
   - `'1 days remaining'` / `'1 DAYS LEFT'` lacks singular pluralization (`membership_card_screen.dart:89`, `profile_screen.dart:210`).
   - `HelpFaqScreen` `_openIndex` tracks filtered list position rather than item identity across search edits.
   - `FeedbackScreen` input lacks `maxLength` UI counter (`2000` limit only checked on submit); `launchUrl` failures across `ProfileScreen`, `GymInfoScreen`, and `EventDetailScreen` have no error feedback.
   - `AnnouncementsScreen` hides fetch errors behind empty-state copy and never calls `loadMore()`.

### 5.3 Admin Dashboard UX & Missing Operations
10. **No member profile edit, suspend/lapse action, soft-delete, or deleted-members view**: `AdminMembersScreen` and `AdminMemberDetailScreen` hardcode `MembershipStatus.active` on membership updates—staff cannot lapse/suspend a member, clear `expiryDate`, edit member name/phone/body info, or soft-delete/restore members.
11. **Missing admin capabilities**:
    - Cannot view **past events** or **past/cancelled class sessions**.
    - Cannot edit existing `class_sessions` once created, and `sessionBookings` displays raw `memberId` UIDs instead of member names/phones.
    - Cannot remove/archive an assigned plan on `AdminMemberDetailScreen`, and assigning from member detail omits `coachId`/`coachName`.
    - Cannot permanently purge soft-deleted items (`DeletedItemsDialog` supports restore only).
    - `_MemberPicker` in `AdminAnnouncementsScreen` has no search bar and lets admins tick >200 checkboxes before failing on Send.
    - `AdminThemeController` resets light/dark preference on every page refresh.
    - `PlanBuilderDialog` (`1040×600` fixed) and `AdminClassesScreen` (`320px` sidebar + detail) break/clip on narrow `< 760px` screens.

---

## 6. Code Quality, Architecture, Documentation Drift & Repo Hygiene

1. **[High] Local Flutter SDK mismatch (`pubspec.yaml:24`)**: `pubspec.yaml` pins `environment: sdk: ^3.14.0` (matching CI's Flutter `3.50.1`), which fails dependency resolution and `flutter analyze` on machines running Flutter `3.44.6` / Dart `3.12.2`.
2. **[Medium] Dual Theme & Legacy Chrome Split (`lib/app/colors.dart`, `theme.dart`, `v2_theme.dart`, `df_chrome.dart`)**:
   - `DfChrome` (`DfBrandBar`, `DfProgressRing`, `DfProgressBar`), `DfNetworkImage`, and `SplashScreen` hardcode dark-only `AppColors`, breaking `ThemeMode.light` rendering in the member app; `SplashScreen` uses `BoxShadow` despite `colors.dart` forbidding shadows.
   - `BaseRepository.guard` does not handle `FirebaseFunctionsException` (maps via `fromFirestore` if caught) or non-Firebase exceptions, and `paginate` omits `operation` for Crashlytics.
   - `AuthService` silently returns without error when `currentUser` is null in `changePassword`, `updateDisplayName`, and `updateEmailWithVerification`.
3. **[Medium] Dead & Duplicate Code**:
   - Unused Dart files/symbols: `VolumeChart` (`volume_chart.dart`), `formatThousands` (`report_screen.dart`), `BookingDecision.book`/`cancel`/`checkSessionBookable` (`booking_decision.dart`), `ClassesController` (`classes_controller.dart`).
   - Unused Cloud Functions helper: `dayKey(date)` in `functions/src/shared.ts:102-106` uses **UTC** while `stats_rules.ts` and `push_copy.ts` use **IST** (`Asia/Kolkata`).
   - `describeOffset` (`scheduled.ts:237-245`) uses `< 2880 minutes -> "tomorrow"` instead of IST calendar-day comparison.
   - Split media upload paths: `functions/src/exercise_media.ts` uploads `.jpg` posters to Cloudflare R2, whereas `functions/tools/upload-exercise-media.js` uploads `.webp` posters to Firebase Storage.
4. **[Medium] Misspelled Firebase Project ID & Hardcoded Fallbacks**:
   - Project ID is `deepfitess-app` (missing `n`) across `firebase.json`, `lib/firebase_options.dart`, `google-services.json`, and all 7 `functions/tools/*.js` scripts.
   - `R2_PUBLIC_BASE` defaults to a hardcoded `r2.dev` URL (`exercise_media_rules.ts:10-11`), and `SettingsScreen` hardcodes `'Deep Fitness Mysore · App v2'`.
   - `AppConstants.supportEmail` (`support@deepfitness.app`) disagrees with `docs/README.md` (`deepfitnessgym2025@gmail.com`).
5. **[Medium] Severe Documentation Drift (`docs/module-status.md`, `docs/README.md`)**:
   - `docs/module-status.md` still claims `"Cloud Functions have no source"`, `"Web was left out of flutterfire configure"`, `"84 tests"`, and `"no screen has been seen on real hardware"`, even though `functions/src/` TypeScript sources, `firebase_options.dart` web config, and `rules-tests/` now exist.
   - `docs/README.md` still references **Supabase** (`supabase/schema.sql`, `"no analytics or ads SDK in pubspec.yaml"`, `"no delete-account path in profile_screen.dart"`), all of which are now outdated.
   - `functions/package.json` defines `"lint": "eslint --ext .ts src"`, but `eslint` is missing from `devDependencies`.
6. **[Low] Repository Hygiene**:
   - `dandiya-night-2026/` (an unrelated Next.js event-ticketing app) sits in the same repository root, creating deployment confusion (risk of overwriting the wrong Firebase project's rules).
   - `legacy/supabase-era/` remains in the repository (should be archived or removed once migration parity is signed off).
   - `android/app/google-services.json` is committed in git despite earlier project guidelines stating otherwise (acceptable for Firebase client keys, but inconsistent with `docs/module-status.md`).

---

## 7. Prioritized Improvement Roadmap

### Phase P0 — Immediate Stability, Crash & Security Fixes (Before Wider Release)
1. **Fix `PlanBuilderDialog` week-selector crash** by clamping `_addWeek` in `_remove`/`_move` and validating `adminExercisesProvider` loading/error states before opening builder or assignment dialogs.
2. **Enforce waitlist cap (`<= 50`) in `bookSession` (`functions/src/bookings.ts`)** or move waitlist renumbering out of the single 50-doc cap so cancellations and account deletions can never deadlock.
3. **Close `firestore.rules` gaps**:
   - Fix `isActiveMember(uid)` so missing `members/{uid}` returns `false` (`exists(memberPath(uid)) && ...`).
   - Require `progress` subcollection or Cloud Function verification for `assigned_plans.currentIndex` advances if tamper-resistance is desired.
4. **Fix `ActiveWorkoutController` & `ActiveWorkoutScreen` core bugs**: pass `planId` (not `exerciseId`) to `ensureStarted`, scope PB comparisons by `exerciseId`, mark `_userEditedAnySet = true` on set check-off, and remove state mutation from `build()`.
5. **Fix `deleteProgressPhoto` order**: delete the Firestore document *first* (or via backend trigger/callable), then delete the Storage object so a failed Firestore delete never orphans a broken tile.
6. **Make `createMember` atomic on the server**: pass optional `expiryDate` and `membershipStatus` directly into the `createMember` callable rather than chaining a second client Firestore write.

### Phase P1 — High-Impact Functional, Notification & RBAC Alignment
7. **Resolve Trainer RBAC contradiction**: either allow `UserRole.trainer` into `AdminShell` (while hiding admin-only destinations like `/admin/announcements`, member login edits, and role changes) or explicitly update `isAdminProvider` & docs to reflect Admin-only portal access.
8. **Fix push & notification bugs**:
   - Pass current `notificationPrefs.announcements` in `NotificationHandler._reregister` so token refresh never re-subscribes opted-out users.
   - Check `member.notificationsEnabled !== false` inside `shouldDeliverPush` for all categories.
   - Chunk `pushToTokens` by 500 tokens, add `expiryWarningSentAt` deduplication to `warnExpiringMemberships`, skip brand-new members in `inactivityNudge`, and clear `reminderSentAt` when re-booking or rescheduling.
   - Fix `NotificationHandler._openFor` navigation stack (`go` + `push` for sub-routes) and validate target routes against known `GoRouter` paths.
9. **Fix Profile & Auth edge cases**:
   - Support clearing `emergencyContact` in `MemberRepository.updateProfile` (`FieldValue.delete()` or `null` write).
   - Add height/weight validators in `EditProfileScreen`, "Forgot password?" link in `SignInScreen`, and suppress false `accountNotSetUpProvider` warnings during `deleteAccountFlow`.
   - Fix `StaffDeniedScreen` `"Back to Sign In"` button (sign out first or switch accounts cleanly) and deduplicate web role rejection between `SignInScreen` and `AuthController`.
10. **Fix `ImageField.didUpdateWidget`** so removing the home banner immediately clears the upload widget preview, and abort date-time picking cleanly when `showTimePicker` is cancelled.

### Phase P2 — Scalability, Performance & UX Polish
11. **Remove Firestore scaling ceilings**:
    - Chunk `cancelSession` cancellations outside a single 500-write transaction (or batch in chunks of 400).
    - Replace full-collection reads and N+1 sequential loops in `awardClassBadges`, `rollLeaderboardMonth`, `lapseExpiredMemberships`, `onEventUpdated`, `eventReminders`, and `classReminders` with paginated cursors (`startAfter`) and parallel/batched `pushToMembers`.
    - Add `.limit(...)` and cursor pagination to unbounded member streams (`watchLogsForPlan`, `watchMyBookings`, `watchExerciseNotes`, `watchMyRsvps`, `PlanHistoryV2Screen`).
12. **Upgrade Admin search, filtering & management**:
    - Add server-side/indexed search or dedicated directory query for `AdminMembersScreen` and `_MemberPicker`, expose past events and past/cancelled sessions, show member names instead of UIDs on class rosters, and add member edit/suspend/soft-delete + plan removal controls.
    - Fix `PagedAdminList.loadMore()` concurrency lock and replace the single global `adminActionProvider` with per-action busy state.
13. **Fix Member UX & Report accuracy**:
    - Throttle `video_player_screen` progress saves (`onChangeEnd` instead of `onChanged`), prevent multiple simultaneous WebViews/video players, allow finishing an exercise early, and invalidate `workoutReportProvider` / `upcomingEventsProvider` / `planHistoryProvider` after mutations (or switch them to streams).
    - Align `ReportScreen` `"BY PLAN"` text with `planSize` denominator, separate overall streak from range streak, fix DST date math in `ReportRange`, and show accurate rank copy for leaderboard #101+.

### Phase P3 — Platform Readiness, Cleanup & Documentation Sync
14. **Complete iOS & Deep-Link setup**: generate/add `ios/Runner/GoogleService-Info.plist` to Xcode target, configure `REVERSED_CLIENT_ID` URL scheme, upload APNs `.p8` to Firebase, and configure Android App Links / iOS Universal Links.
15. **Unify Theme & Clean Up Repo**:
    - Migrate `DfChrome`, `DfNetworkImage`, and `SplashScreen` from legacy `AppColors` to `DfPalette` (`context.df`) so light mode works cleanly everywhere.
    - Remove dead code (`VolumeChart`, `BookingDecision.book`, UTC `dayKey()`), add `eslint` to `functions/package.json`, update `docs/module-status.md` & `docs/README.md`, reconcile `supportEmail`, and archive/split `legacy/` and `dandiya-night-2026/` out of the main app repo.
