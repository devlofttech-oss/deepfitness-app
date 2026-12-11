# Deep Fitness Mysore — Deep System Analysis Report

**Date:** 2026-12-10  
**Repository:** `devlofttech-oss/deepfitness-app` (`c:\Users\hp\Desktop\deepfitness-app`)  
**Package / App ID:** `deepfitness` (`version: 1.1.2+5`), `com.deepfitness.app`  
**Firebase Project ID:** `deepfitess-app` (single project shared across Android, iOS, and Web)

---

## 1. Executive Summary

Deep Fitness is a single-gym (**Deep Fitness Mysore**) member coaching and operations platform built from **one Flutter codebase** backed by **Firebase** and **Cloudflare R2**:

1. **Member Mobile App (Android & iOS — `lib/features/`)**: Invite-only athlete app for viewing assigned multi-week workout plans, logging sets/weights/skips in real time, reviewing workout reports, tracking body weight and private progress photos, earning badges/personal bests, opting into leaderboards, watching on-demand class videos, booking/waitlisting live group classes, RSVPing to gym events, and receiving push/in-app notices.
2. **Staff Web Admin Portal (Flutter Web — `lib/admin/`)**: Desktop-first management dashboard hosted in the same Flutter codebase and router (`/admin/*`) for onboarding members, managing memberships/roles/logins, curating the exercise library (with Cloudflare R2 video/poster uploads), building and assigning snapshotted workout plans, scheduling classes/sessions, managing events, updating the home banner, and sending targeted push announcements.
3. **Serverless Backend (Firebase Cloud Functions v2 + v1 Auth trigger — `functions/src/`)**: TypeScript/Node 22 backend handling privileged operations that clients cannot be trusted to perform: invite-only account enforcement, member provisioning, role custom claims, account deletion, atomic class booking/waitlist promotion, event RSVP counting, completion stats/streaks/PBs/badges/leaderboards, R2 signed media uploads, FCM push fan-out, and IST-scheduled jobs.

There is **no custom REST API server**: clients read and write Firestore directly under strict, deny-by-default security rules (`firestore.rules`, `storage.rules`), and call Firebase HTTPS Callable functions (`us-central1`) for privileged or multi-party state transitions.

---

## 2. Technology Stack & Repository Inventory

| Layer | Technology / Details | Source |
|---|---|---|
| **Client Framework** | Flutter (CI pinned to `3.50.1`; `pubspec.yaml` requires Dart SDK `^3.14.0`) | `pubspec.yaml`, `.github/workflows/ci.yml` |
| **State Management** | `flutter_riverpod ^3.0.3` (`Notifier`, `AsyncNotifier`, `StreamProvider`, `FutureProvider`) | `lib/features/**`, `lib/admin/**` |
| **Navigation** | `go_router ^18.1.5` (single unified router with `ShellRoute` for Member & Admin) | `lib/app/router.dart` |
| **UI & Charts** | `material_ui ^1.12.0`, `google_fonts ^6.3.2`, `fl_chart ^1.1.1`, `flutter_svg ^2.3.0`, `cached_network_image ^4.1.1` | `pubspec.yaml` |
| **Media & Device** | `image_picker ^1.2.0`, `image ^4.5.4`, `video_player ^2.14.1`, `webview_flutter ^4.13.0`, `share_plus ^13.2.0`, `url_launcher ^6.3.2`, `connectivity_plus ^7.3.2` | `pubspec.yaml` |
| **Firebase Client SDKs** | `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage`, `firebase_messaging`, `cloud_functions`, `firebase_analytics`, `firebase_crashlytics` | `pubspec.yaml`, `lib/core/config/firebase_setup.dart` |
| **Backend Runtime** | Node `22`, TypeScript `^5.7.3`, `firebase-admin ^13.0.2`, `firebase-functions ^6.3.0` | `functions/package.json` |
| **Object Media Storage** | Firebase Storage (avatars, private progress photos, banners, events, class thumbnails) + Cloudflare R2 (`exercises/poster/*.jpg`, `exercises/video/*.mp4` via AWS SigV4 PUT) | `storage.rules`, `functions/src/r2_put.ts` |
| **CI/CD** | GitHub Actions (`ci.yml`, `web.yml`) + Codemagic (`codemagic.yaml` for iOS TestFlight) | `.github/workflows/`, `codemagic.yaml` |

### Codebase Footprint

| Directory | Contents | File Count |
|---|---|---|
| `lib/` | All Flutter Dart source (`app/`, `core/`, `features/`, `admin/`, `main.dart`, `firebase_options.dart`) | **145** `.dart` files |
| `lib/core/` | Shared models, repositories, services, utilities, v2 UI kit | **46** files |
| `lib/features/` | Member app modules (10 feature folders) | **69** files |
| `lib/admin/` | Flutter Web Admin portal (`application/`, `data/`, `domain/`, `presentation/`) | **24** files |
| `functions/src/` | Cloud Functions TypeScript sources (23 modules) + unit tests (10 `*.test.ts`) | **33** `.ts` files |
| `functions/tools/` | One-off Admin SDK operational/seed/backfill scripts | **8** `.js` files |
| `test/` | Pure Dart unit & widget tests | **36** `.dart` files |
| `rules-tests/` | Vitest + `@firebase/rules-unit-testing` emulator security suites | **12** files (7 test suites) |
| `docs/` | Play Console static HTML pages (`vercel.json`) + engineering docs (`module-status.md`, `phased-gap-closure.md`, `ios-setup.md`) | **12** files |
| `legacy/` | Reference Supabase-era codebase (excluded from analysis in `analysis_options.yaml`) | Reference only |
| `dandiya-night-2026/` | Unrelated Next.js event-ticketing micro-app stored in the same repo | Separate project |

---

## 3. High-Level System Architecture

```mermaid
flowchart TB
  subgraph Clients
    MA["Member App<br/>(Android / iOS)<br/>lib/features/"]
    WA["Admin Web Portal<br/>(Flutter Web)<br/>lib/admin/"]
  end

  subgraph Firebase["Firebase Project: deepfitess-app"]
    AUTH["Firebase Auth<br/>(Email/Password + Frozen Phone OTP<br/>+ Custom Claim: role)"]
    FS["Cloud Firestore<br/>(23+ collections/subcollections<br/>+ Security Rules)"]
    FST["Firebase Storage<br/>(Avatars, Progress Photos,<br/>Banners, Events, Classes)"]
    CF["Cloud Functions (us-central1)<br/>Triggers, Callables, 7 Scheduled IST Jobs"]
    FCM["Firebase Cloud Messaging<br/>(Device Tokens + Topic: members-all)"]
  end

  R2["Cloudflare R2<br/>(Exercise Posters & Looping Videos)"]

  MA -->|"Auth / Tokens"| AUTH
  WA -->|"Auth / Tokens"| AUTH
  MA -->|"Direct Queries & Batched Logs"| FS
  WA -->|"CRUD & Plan Assignment"| FS
  MA -->|"Resized JPEGs"| FST
  WA -->|"Resized JPEGs"| FST
  MA -->|"bookSession, cancelBooking,<br/>deleteOwnAccount"| CF
  WA -->|"createMember, setUserRole, updateMemberLogin,<br/>sendAnnouncement, uploadExerciseMedia,<br/>cancelSession, removeMemberFromSession"| CF
  CF -->|"Admin SDK"| AUTH
  CF -->|"Admin SDK"| FS
  CF -->|"Cleanup on delete"| FST
  CF -->|"AWS SigV4 PUT"| R2
  CF -->|"Push Fan-Out"| FCM
  FCM -->|"Push Notifications"| MA
  MA -->|"Stream MP4 / JPEG"| R2
```

### Architectural Rules & Conventions
1. **Repository Boundary**: UI widgets do not directly touch `FirebaseFirestore.instance`. All Firestore access goes through feature repositories extending `BaseRepository` (`lib/core/repositories/base_repository.dart`), which provides:
   - `guard(...)`: normalizes `FirebaseAuthException` and `FirebaseException` into typed user-friendly `RepositoryFailure` instances and logs non-fatal errors to Crashlytics in release builds.
   - `notDeleted(query)`: enforces `.where('deletedAt', isNull: true)` so soft-deleted records stay hidden while preserving historical references.
   - `paginate(...)`: cursor-based pagination requesting `limit + 1` documents.
   - `Collections`: centralized collection name registry mirrored in `functions/src/shared.ts`.
2. **Defensive Model Parsing (`lib/core/models/base_fields.dart`)**: Every model provides defaults and uses tolerant parsers (`readTimestamp`, `readInt`, `readDouble`, `readStringList`) so schema evolution or mixed string/numeric seed data does not crash screens.
3. **Server Authority for Privileged/Contended Operations**:
   - Client writes are blocked entirely (`allow write: if false`) on `bookings`, `member_stats`, `leaderboards/*/entries`, `notifications`, `announcements`, `announcement_log`, `staff_directory`, `member_invites`, and `config/counters`.
   - Membership lapse/suspension is checked both on the client (`Member.isLapsed`) and enforced in Firestore rules (`isActiveMember`) and Cloud Functions (`memberCanBook`).

---

## 4. Application Bootstrap, Theme & Routing

### 4.1 Startup Sequence (`lib/main.dart`)
1. `WidgetsFlutterBinding.ensureInitialized()` and dark system bar styling (`SystemChrome.setSystemUIOverlayStyle`).
2. `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` — fatal if it fails.
3. Optional emulator wiring (`--dart-define=USE_EMULATOR=true`) pointing Auth (`9099`), Firestore (`8080`), Functions (`5001`), and Storage (`9199`) to `10.0.2.2` (Android) or `127.0.0.1` (`lib/core/config/firebase_setup.dart`).
4. `configureTelemetry()`: enables `FirebaseAnalytics` and `FirebaseCrashlytics` **only when `kReleaseMode && !useEmulator`**, and skips Crashlytics on Web.
5. Registers top-level `@pragma('vm:entry-point')` `_onBackgroundMessage` for background FCM delivery.
6. Mounts `ProviderScope(child: DeepFitnessApp())`. `DeepFitnessApp` initializes `NotificationHandler.start()` in `addPostFrameCallback` and logs analytics `login` once per UID when `AuthStage.ready` is reached.

### 4.2 Dual Theme System (`lib/app/`)
- **Member App (`DfTheme.dark` / `DfTheme.light`, `lib/app/v2_theme.dart`)**: Uses the **v2 / Poster** palette (`DfPalette`: `#09050E` background, `#140B1F` surface, `#FFC800` yellow accent, `#9226FF` purple accent) with `Saira Condensed` display typography and `Barlow` body typography, toggled by `member.themeMode` (`light`, `dark`, `system`).
- **Web Admin Portal (`AppTheme.dark` / `AppTheme.light`, `lib/app/theme.dart`, `lib/app/colors.dart`)**: Uses **Obsidian Kinetic** tokens (`#121315` canvas, `#F1E800` accent, `Barlow Condensed` + `Inter`) plus `AdminPalette` (`lib/admin/presentation/admin_ui.dart`), toggled in-memory via `adminThemeModeProvider` when `kIsWeb && role == UserRole.admin`.

### 4.3 Unified Router & Redirect State Machine (`lib/app/router.dart`)

```mermaid
flowchart TD
  Start([App Boot / Route Change]) --> Splash{splashDone == true<br/>AND session loaded?}
  Splash -->|No| R_Splash["/splash"]
  Splash -->|Yes| Stage{AuthStage}

  Stage -->|signedOut| R_SignIn["/sign-in"]
  Stage -->|needsPasswordChange| R_ChgPwd["/change-password"]
  Stage -->|ready| RoleCheck{role == admin?}

  RoleCheck -->|Yes & not /admin*| R_Admin["/admin/members"]
  RoleCheck -->|No & on /admin*| R_Denied["/staff-denied"]
  RoleCheck -->|Member / Trainer| ProfCheck{needsProfileCompletion?}

  ProfCheck -->|Yes| R_Setup["/profile-setup (BodyGoalScreen)"]
  ProfCheck -->|No| CleanCheck{On auth/splash route<br/>or /renew while active?}
  CleanCheck -->|Yes| R_Home["/ (HomeScreen)"]
  CleanCheck -->|No| Allow([Render Target Route])
```

- **Member Tab Shell (`ShellRoute` -> `MemberShell`)**: Wraps 5 bottom tabs (`/` Home, `/plan` Workouts, `/classes` Classes + `/on-demand`, `/reports` Progress + `/personal-bests`/`/badges`/`/leaderboard`, `/profile` Profile) inside `OfflineBannerFrame` and `DfBottomNav`.
- **Full-Screen Member Routes**: `/plan/active`, `/plan/exercise`, `/plan/skip`, `/plan/complete`, `/plan/history`, `/profile/edit`, `/membership-card`, `/weight-log`, `/progress-photos`, `/settings`, `/gym-info`, `/help-faq`, `/feedback`, `/refer-friend`, `/notices` (`/notifications`), `/events/:eventId`, `/classes/:classId`, `/classes/video/:classId`, `/renew`.
- **Admin Shell (`ShellRoute` -> `AdminShell`)**: `/admin/members`, `/admin/members/:uid`, `/admin/exercises`, `/admin/plans`, `/admin/events`, `/admin/classes`, `/admin/announcements`, `/admin/banner`.

---

## 5. Authentication, Provisioning & Account Lifecycle

1. **Invite-Only Account Model (No Self Sign-Up)**:
   - An admin creates a member via `AddMemberDialog` -> `createMember` Cloud Function (`functions/src/members.ts`).
   - `createMember` writes an invite marker `member_invites/{uid}`, creates the Firebase Auth user, sets custom claim `{ role: "member" }`, allocates an auto-incrementing `memberNumber` (starting at `1001`) from `config/counters`, generates a referral code, creates `members/{uid}`, logs an initial `measurements` document (`"Joining weight"`), and returns `inviteText` with the temporary password.
   - If anyone calls the public Firebase Auth REST sign-up endpoint directly, the v1 Auth trigger `onMemberCreate` detects the missing `member_invites/{uid}` / `members/{uid}` marker and deletes the Auth user.
2. **First Sign-In & Onboarding**:
   - Phone OTP code exists in `AuthService` (`lib/core/services/auth_service.dart`) and `SignInScreen` but is **frozen/inactive** on the project (Email/Password only).
   - If `member.mustChangePassword == true`, `AuthController` enters `AuthStage.needsPasswordChange`, forcing `ChangePasswordScreen` (re-authenticates with old password, updates Auth password, clears `mustChangePassword`).
   - If `!member.hasCompletedBodyProfile` (`profileCompletedAt == null` and height/weight missing), the router sends the member to `/profile-setup` (`BodyGoalScreen`) to save goal, height, weight, and initial measurement.
3. **Live Session Synchronization (`AuthController._watchMemberAndToken`)**:
   - Subscribes to `members/{uid}` snapshots (updating profile/lapse state live or signing out if deleted) and `FirebaseAuth.idTokenChanges()` (handling token revocation, syncing verified email updates back to Firestore, and reacting to `role` custom claim changes).
   - On `signOut()`, unregisters the FCM token while still authenticated, clears Firestore local persistence (`terminate()` + `clearPersistence()` on mobile), clears `imageCache`, and invalidates 11 feature providers.
4. **Lapsed Membership Behavior**:
   - A lapsed or suspended member **is not signed out**. They retain read access to history, reports, weight logs, progress photos, and `/renew`, while transactional actions (logging workouts, booking classes, RSVPing to events) are blocked in both UI controllers and Firestore rules (`isActiveMember`).
5. **In-App Account Deletion (`deleteOwnAccount`)**:
   - Callable triggered from `ProfileScreen`/`SettingsScreen`. Rejects staff accounts, releases active/waitlisted class bookings (promoting waitlist), recursively deletes `assigned_plans` + `progress`, batch-deletes all 10 personal collections, removes stats/leaderboard entries/Storage `members/{uid}/` files/invite marker, replaces `members/{uid}` with an anonymized `suspended` tombstone (`deletedAt` stamped), and deletes the Firebase Auth user.

---

## 6. Firestore Data Model & Storage Architecture

### 6.1 Firestore Collections (`lib/core/repositories/base_repository.dart`, `functions/src/shared.ts`)

| Collection / Path | Document ID | Owner / Writer | Purpose & Key Fields |
|---|---|---|---|
| `members/{uid}` | Firebase UID | Admin (`createMember`, `setMembership`, `setUserRole`) + Member (allow-listed profile/prefs) | Identity, `role` mirror, `membershipStatus`, `expiryDate`, `memberNumber`, `goal`, body stats, `fcmTokens[]`, `notificationPrefs`, `showOnLeaderboard`, `mustChangePassword`, `deletedAt` |
| `member_invites/{uid}` | Firebase UID | Admin SDK only | Gate marker checked by `onMemberCreate` |
| `config/counters` | `'counters'` | Admin SDK only | Sequential `memberNumber` counter |
| `config/app` | `'app'` | Staff | `homeBannerUrl` |
| `config/gym` | `'gym'` | Staff | Gym name, address, phone, WhatsApp, `mapsUrl`, lat/lng, opening hours, holiday note |
| `config/faq` | `'faq'` | Staff | Ordered `items` array of `{ question, answer }` |
| `staff_directory/{uid}` | Staff UID | Cloud Function (`onMemberProfileChanged`) | Public trainer/admin contact cards (`name`, `role`, `phone`, `photoUrl`) |
| `exercises/{id}` | Auto ID | Staff | Exercise library (`name`, `muscleGroup`, `description`, `instructions[]`, `equipment`, `difficulty`, `photoUrls[]`, `posterUrl`, `videoUrl`, `defaultSets`, `defaultReps`) |
| `muscle_groups/{id}` | Auto ID | Staff | Managed muscle group labels for exercise filtering/pickers |
| `workout_plans/{id}` | Auto ID | Staff | Reusable plan templates (`title`, `weeks`, `items[]` of `PlanItem` with week/day/sets/reps/weight/rest/setTargets/note) |
| `assigned_plans/{planId}` | Auto ID | Staff create/edit; Member updates `currentIndex`, `status`, `updatedAt` | Member-specific plan with frozen `exercises[]` (`PlanExercise` snapshots), `currentIndex`, `status`, `coachId`/`assignedBy`, `startedAt`/`endsAt` |
| `assigned_plans/{planId}/progress/{index}` | String index (`"0"`, `"1"`) | Member (create-only) | Idempotency marker per exercise index written alongside `completion_logs` |
| `completion_logs/{id}` | `${assignedPlanId}_${index}` | Member (create-only, append-only) + Functions (`statsAppliedAt`, `isPersonalBest`) | Source of truth for reports & stats (`setsDone`, `repsDone`, `sets[]`, `volumeKg`, `skipped`, `skipReason`, `skipNote`, `completedAt == request.time`) |
| `member_stats/{uid}` | Member UID | Cloud Functions only | Derived totals (`totalSessions`, `currentStreak`, `longestStreak`, `lastSessionDay`, `monthKey`, `monthSessions`, `totalVolumeKg`, `personalBests{}`, `badges{}`) |
| `leaderboards/{month}/entries/{uid}` | `YYYY-MM` or `all_time` / UID | Cloud Functions only | Opted-in leaderboard rows (`displayName`, `trainerName`, `sessions`, `reachedAt`) |
| `measurements/{id}` | Auto ID | Member (create/delete) + `createMember` | Body weight log (`weight`, `measuredAt`, `notes`) |
| `progress_photos/{id}` | Auto ID | Member only (staff denied) | Private progress photo metadata (`storagePath`, `takenAt`, `weightKg`, `angle`, `note`) |
| `exercise_notes/{id}` | `${uid}_${exerciseId}` | Member only | Private per-exercise cues (max 500 chars) |
| `group_classes/{id}` | Auto ID | Staff | Class catalog & on-demand video metadata (`title`, `category`, `level`, `instructor`, `videoProvider`, `videoId`, `thumbnailUrl`, `durationMins`) |
| `class_sessions/{id}` | Auto ID | Staff (metadata); Functions (`bookedCount`, `waitlistCount`, `status`) | Scheduled live sessions (`classId`, `startsAt`, `capacity`, `bookedCount`, `waitlistCount`, `classReminderMinutes`, denormalized class fields) |
| `bookings/{id}` | `${sessionId}_${memberId}` | Cloud Functions only (`bookSession`, `cancelBooking`, etc.) | Seat/waitlist booking (`status`: `booked`/`waitlisted`/`cancelled`, `position`, `attended`, `reminderSentAt`, `promotedAt`) |
| `saved_videos/{id}` | `${uid}_${classId}` | Member only | Bookmarked on-demand class videos |
| `video_progress/{id}` | `${uid}_${classId}` | Member only | Saved playback fraction (`0..1`) |
| `video_reports/{id}` | `${classId}_${uid}` | Member create; Staff read | Broken-video reports |
| `events/{id}` | Auto ID | Staff; Functions (`rsvpCount`, `fillingUpNotifiedAt`) | Gym events (`title`, `startsAt`, `endsAt`, `venue`, `mapsUrl`, `capacity`, `rsvpCount`, `reminderMinutesBefore`, `imageUrl`) |
| `event_rsvps/{id}` | `${eventId}_${memberId}` | Member (create/delete before `startsAt`); Staff delete | Event RSVPs (`eventId`, `memberId`, `reminderSentAt`) |
| `announcements/{id}` | Auto ID | Cloud Function (`sendAnnouncement`) | Broadcast (`audience: 'all'`) notices shown in member inbox |
| `announcement_log/{id}` | Auto ID | Cloud Function (`sendAnnouncement`) | Staff audit log of sent notices and `deliveryStats` |
| `notifications/{id}` | Auto ID | Cloud Function create; Member updates `readAt` | Per-member in-app inbox rows (`type`, `category`, `title`, `body`, `route`, `readAt`) |
| `feedback/{id}` | Auto ID | Member create; Staff read | In-app feedback (`category`, `rating` 1..5, `message`, `contactOk`) |

### 6.2 Media Storage Split
- **Firebase Storage (`storage.rules`)**:
  - `members/{uid}/profile/{file}`: member write <= 5 MB, member/staff read.
  - `members/{uid}/progress/{file}`: strictly member-only read/write/delete (<= 5 MB); staff are denied.
  - `exercises/**`, `events/**`, `classes/**`, `banners/**`: staff write <= 2 MB (`image/*`), signed-in read.
- **Cloudflare R2 (`functions/src/exercise_media.ts`, `r2_put.ts`)**:
  - Exercise demo posters (`exercises/poster/{uuid}.jpg`) and looping MP4 clips (`exercises/video/{uuid}.mp4`) uploaded via `uploadExerciseMedia` callable (<= 2 MB each, magic-byte verified) and served publicly from `R2_PUBLIC_BASE` with immutable cache headers.

---

## 7. Core Data Flows

### 7.1 Workout Execution, Completion & Gamification Flow

```mermaid
sequenceDiagram
  actor M as Member (ActiveWorkoutScreen)
  participant C as PlanProgressController
  participant R as AssignedPlanRepository
  participant FS as Cloud Firestore
  participant CF as onCompletionLogCreated
  participant FCM as FCM Push

  M->>C: Tap Finish Exercise / Confirm Skip
  C->>R: recordOutcome(plan, sets, skipped, ...)
  R->>R: checkRecordable() & online check
  R->>FS: WriteBatch commit:<br/>1. set completion_logs/{planId}_{idx}<br/>2. set assigned_plans/{id}/progress/{idx}<br/>3. update assigned_plans/{id} (currentIndex + 1)
  FS-->>CF: DocumentCreated trigger
  CF->>FS: Tx: stamp statsAppliedAt,<br/>update member_stats/{uid} (IST streaks,<br/>sessions, volumeKg, PBs, badges)
  alt showOnLeaderboard == true
    CF->>FS: Sync leaderboards/{YYYY-MM}/entries & all_time
  end
  alt New PB / Badge / 3x Consecutive Skip
    CF->>FS: Write notifications/{id}
    CF->>FCM: Send PB / Badge push (or Skip alert to trainer)
  end
```

- **Offline Behavior**: `AssignedPlanRepository.recordOutcome` deliberately uses `WriteBatch` instead of a Firestore `Transaction` so exercise logs queue offline in Firestore's local cache (when offline, `batch.commit()` is unawaited so the UI advances immediately).
- **Workout Reports (`lib/features/workout_report/`)**: Reports are **not stored**. `ReportRepository.logsInRange` fetches `completion_logs` for `[start, end)` (limit 2,000), and `WorkoutReport.from` derives completion rate, consistency, streaks, daily set/volume bars, per-plan progress, and skip breakdowns purely in Dart, with `RepaintBoundary` PNG export via `shareSummary`.

### 7.2 Group Class Booking & Waitlist Promotion Flow

```mermaid
sequenceDiagram
  actor M as Member (Classes / ClassDetail)
  participant BR as BookingRepository
  participant CF as Cloud Function (bookSession / cancelBooking)
  participant FS as Firestore (Tx)
  participant FCM as FCM Push

  M->>BR: Book / Join Waitlist (requires online)
  BR->>CF: bookSession({ sessionId })
  CF->>FS: Check member active & expiryDate
  CF->>FS: Tx: read class_sessions/{id} & bookings/{id}_{uid}
  alt bookedCount < capacity
    CF->>FS: Write booking status="booked", bookedCount + 1
    CF->>FCM: Essential "booking_confirmed" push + inbox row
  else session full
    CF->>FS: Write booking status="waitlisted", position=waitlistCount+1, waitlistCount+1
  end

  M->>BR: Cancel / Leave Waitlist
  BR->>CF: cancelBooking({ sessionId })
  CF->>FS: Tx: mark booking cancelled (promotionHandled=true),<br/>promote lowest waitlisted row (if booked) or decrement bookedCount,<br/>renumber waitlist 1..n (cap 50)
  CF->>FCM: Essential "booking_promoted" push to promoted member
```

### 7.3 Events & RSVP Flow
- Members view upcoming/in-progress events (`EventRepository.upcoming` merges `startsAt >= at` and `endsAt >= at`, capped at 50) and toggle `event_rsvps/{eventId}_{uid}` directly against Firestore (allowed by `firestore.rules` only when `isActiveMember`, `startsAt > request.time`, and under `capacity`).
- `onEventRsvpCreated` / `onEventRsvpDeleted` recount `event_rsvps` and update `events/{id}.rsvpCount`; when `rsvpCount >= 80%` of capacity (and `< 100%`), `pushEventFillingUp` notifies non-RSVP'd active members once (`fillingUpNotifiedAt`).
- `onEventUpdated` notifies RSVP'd members when key details change; `eventReminders` polls every 15 minutes in IST to send pre-event reminders.

### 7.4 Notifications & Announcements Flow
- **Admin Broadcasts (`sendAnnouncement`)**: Supports `all` (FCM topic `members-all` + `announcements` collection), `active`, `lapsed`, `session`, `event`, `manual` (cap 200), `members`, and `trainers`. Targeted sends write per-member `notifications` inbox documents and multicast FCM batches, logging metrics to `announcement_log`.
- **Preferences & Essential Overrides**: `notification_prefs` (`reminders`, `announcements`, `leaderboard`) gate optional pushes in `shouldDeliverPush`, whereas booking confirmations, waitlist promotions, session cancellations, event updates, membership lapse notices, and trainer skip-streak alerts are marked `essential: true` and always delivered.
- **In-App Routing (`NotificationHandler`)**: Listens to `getInitialMessage`, `onMessageOpenedApp`, `onMessage` (shows `SnackBar` with `View`), and `onTokenRefresh`; validates `route.startsWith('/')` and navigates via `GoRouter`.

---

## 8. Feature Modules Breakdown

### 8.1 Member App (`lib/features/`)
- **`splash/`**: 2.4s animated logo/hero splash on mobile; bypasses immediately on web.
- **`auth/`**: Email/password sign-in, mandatory first-login password change, 2-step body profile & goal onboarding (`BodyGoalScreen`), and lapsed membership `RenewalScreen`.
- **`home/`**: IST greeting, unread bell badge, configurable `PosterHero` banner, lapsed alert, active workout card, quick metrics (BMI, streak, weight), Mon–Sun week strip, upcoming classes, and next event preview.
- **`workout_plan/`**: 4-week sliding day selector, locked/current/done day progression, exercise detail with looping video/poster, last-time vs PB comparison, per-set targets, private exercise notes, active workout timer & rest countdown, set editing in `kg`/`lb`, skip reason sheet, and shareable `PlanCompleteScreen`.
- **`workout_report/`**: Week / Month / Custom range reports, daily volume/sets bar chart, per-plan completion breakdown, skip reason summary, PNG share card, and navigation hub to Progress screens.
- **`progress/`**: Weight log with 3M/6M/All-Time trend chart & BMI, private progress photo timeline with Before/Now side-by-side comparison, Personal Bests filterable by muscle group/month, 9-badge catalogue & streak header, and opt-in Monthly/All-Time Leaderboard.
- **`group_classes/`**: On-Demand video library (Drive/YouTube/Vimeo embed via `WebViewWidget`, bookmarks, manual resume slider, broken-video reporting) + Live 7-day class schedule, detail timetable, atomic booking/waitlisting, and My Bookings (`Upcoming` / `Past`).
- **`events/`**: Upcoming event cards with countdown badges, venue/maps/capacity detail, and RSVP toggle.
- **`notifications/`**: Merged `ALL` / `UNREAD` inbox combining `notifications` and `announcements`, tap-to-mark-read and deep-link navigation.
- **`profile/` & `info/`**: Member profile & trainer contact card (Call/WhatsApp), digital Membership Card (`memberNumber`, `effectivePlanLabel`), Refer-a-Friend share code, Settings (theme, kg/lb, notification toggles, leaderboard opt-in, sign out, delete account), Gym Info (`OPEN NOW` IST badge, hours, maps), searchable Help FAQ, and Feedback form.

### 8.2 Admin Dashboard (`lib/admin/`)
- **`AdminShell`**: Collapsible sidebar (`>= 760px`) / drawer (`< 760px`), 7 destinations, light/dark theme toggle, and `StaffDeniedScreen` redirect for non-admins.
- **`AdminMembersScreen` & `AdminMemberDetailScreen`**: Paginated member list (25/page), local search/status filtering, quick membership expiry editor, 2-step `AddMemberDialog` (with secure password generator & shareable invite dialog), `EditMemberLoginDialog`, role switcher (`member`/`trainer`/`admin`), assigned plan editor/updater, and 30-day workout report + log history.
- **`AdminExercisesScreen`**: Up to 3,000 exercises loaded with client search/muscle filter, muscle group taxonomy dialog, R2 image/video uploader (`ExerciseCloudField`), and soft-delete/restore (`DeletedItemsDialog`).
- **`AdminPlansScreen`**: Template builder with split-pane exercise picker, drag-to-reorder `ReorderableListView`, multi-week/day grouping, `Copy week`, per-set target editor (up to 20 sets), plan duplication, and bulk assignment to up to 100 members with frozen snapshots.
- **`AdminEventsScreen`, `AdminClassesScreen`, `AdminBannerScreen`, `AdminAnnouncementsScreen`**: Event CRUD + RSVP viewer/remover; class CRUD (YouTube/Vimeo/Drive link/ID parser) + session scheduler + booking roster + session/member cancellation callables; home banner uploader; and segmented announcement composer + 50-row `Sent before` delivery log.

---

## 9. Cloud Functions & Scheduled Automation Summary (`functions/src/`)

| Category | Exports |
|---|---|
| **Auth & Members** | `onMemberCreate` (v1), `onMemberProfileChanged`, `createMember`, `setUserRole`, `updateMemberLogin`, `deleteOwnAccount` |
| **Bookings & Classes** | `bookSession`, `cancelBooking`, `cancelSession`, `removeMemberFromSession`, `onBookingCancelled` |
| **Events** | `onEventUpdated`, `onEventRsvpCreated`, `onEventRsvpDeleted` |
| **Plans & Measurements** | `onAssignedPlanCreated`, `onMeasurementCreated`, `onMeasurementDeleted` |
| **Media & Notices** | `uploadExerciseMedia` (R2), `sendAnnouncement` |
| **Stats & Leaderboards** | `onCompletionLogCreated`, `awardClassBadges` (01:00 IST daily), `rollLeaderboardMonth` (00:05 IST on 1st) |
| **Scheduled IST Jobs** | `lapseExpiredMemberships` (00:30 IST daily), `dailyReminders` (07:00 IST daily), `inactivityNudge` (09:00 IST Mon), `classReminders` (every 15m), `eventReminders` (every 15m) |

---

## 10. Security, Testing & CI/CD

- **Firestore Rules (`firestore.rules`, 498 lines)**: Default deny at bottom. Role authority comes exclusively from `request.auth.token.role` custom claim (`isAdmin()`, `isTrainer()`, `isStaff()`). Member self-edits are restricted to an explicit 17-field allow-list (`memberEditableFields()`). `completion_logs` and `progress` are append-only (`completedAt == request.time`, no client `statsAppliedAt`/`isPersonalBest`). `bookings` and `class_sessions` counters are callable-only (with `firestore.transition.rules` retained for legacy `1.0.1+2` installs). `progress_photos` are strictly owner-only (staff denied).
- **Storage Rules (`storage.rules`, 67 lines)**: Enforces `image/*` MIME checks and `2 MB` (staff assets) / `5 MB` (member profile & private progress photos) ceilings.
- **Automated Test Suites**:
  - `test/` (36 Dart unit/widget test files) — run in CI (`ci.yml`) via `flutter test` after `flutter analyze`.
  - `functions/src/*.test.ts` (10 pure TypeScript unit suites) + `functions/integration/emulator.test.js` (Auth/Firestore/Functions emulator integration tests).
  - `rules-tests/*.test.js` (7 Vitest emulator test suites covering `firestore.rules`, `firestore.transition.rules`, and `storage.rules`) — run in CI (`ci.yml`) on `ubuntu-latest` with JDK 21.
- **CI/CD Pipelines**:
  - `.github/workflows/ci.yml`: Runs `flutter analyze`, `flutter test`, builds signed Android `app-release.aab` + `app-release.apk` (verifying non-debug signer via `keytool`), typechecks `functions/`, and runs `rules-tests/`.
  - `.github/workflows/web.yml`: Builds Flutter Web (`flutter build web --release`) and uploads `deepfitness-dashboard` artifact.
  - `codemagic.yaml`: Builds & signs iOS IPA on `mac_mini_m2` and submits to TestFlight on `ios-v*` tags.
