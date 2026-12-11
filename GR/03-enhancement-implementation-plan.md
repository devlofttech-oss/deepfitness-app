# Deep Fitness Mysore — Enhancement Requirements & Pre-Implementation Plan (v2)

**Date:** 2026-12-11  
**Status:** Approved for Phased Execution (All Section 0 choices locked in)  
**Companion Audit Docs:**
- [01-system-analysis-report.md](file:///c:/Users/hp/Desktop/deepfitness-app/GR/01-system-analysis-report.md)
- [02-faults-flaws-and-improvements.md](file:///c:/Users/hp/Desktop/deepfitness-app/GR/02-faults-flaws-and-improvements.md)

---

## 0. Strict Architectural Rules & Pending Decisions

### Locked-In Constraints (Confirmed)
1. **Additive & Constraint Changes Only (Do NOT Replace Backend):**
   - Keep `group_classes`, `class_sessions`, `bookings`, and `bookSession` / `cancelBooking` / `cancelSession` / `removeMemberFromSession` / `classReminders` intact.
   - Do **NOT** create `class_rsvps` and do **NOT** create `functions/src/classes.ts`.
   - For `events`, `event_rsvps`, `members`, `config/gym`, `staff_directory`, `muscle_groups`, `exercises`, `workout_plans`, `assigned_plans`, and `completion_logs`: only add **optional fields** and tighten validation/security rules while preserving backward compatibility with deployed builds and existing data.
2. **Bounded RSVP Time Window (`startsAt - 24h <= now <= startsAt - 15m`):**
   - Applies identically to **both Events (`event_rsvps`) and Upcoming Classes (`bookings`)**:
     - RSVP **opens** 24 hours before `startsAt`.
     - RSVP **closes** 15 minutes before `startsAt` (and stays closed after `startsAt`).
     - RSVP **cancellations / withdrawals are also blocked** inside the final 15 minutes before `startsAt` (`now > startsAt - 15m`).
   - Enforced consistently across:
     - Client UI (`"RSVP opens 24h before"` / `"RSVP closed"` / `"Withdrawals closed 15m before start"`)
     - `firestore.rules` (for `event_rsvps` `create` and `delete`)
     - `functions/src/booking_decision.ts` + `functions/src/bookings.ts` + `lib/features/group_classes/domain/booking_decision.dart` (for `bookSession` and `cancelBooking`)
   - Keeps `bookings` transactional inside `bookSession` / `cancelBooking` so capacity & waitlist remain race-free.
3. **Requirement 3 (Classes Video — No Missing Spec Video):**
   - Inspect and test the existing video-link playback workflow in `group_class_dialog.dart` and `VideoPlayerView` / `video_player_screen.dart` using real YouTube, Google Drive, and direct MP4 test links on Web and Mobile, and report bugs/limitations directly. Do not block Phase 4.
4. **Assets & Branding:**
   - Replace `assets/logo.png`, `tool/app_icon.png` (regenerate Android adaptive/mipmap + iOS launcher icons), and `web/favicon.png` + `web/icons/` with `C:\Users\hp\Desktop\file_000000007b1c8211860c6a914f7f6c6b.png`.
   - Verify `android/app/src/main/res/values-v31/styles.xml` and `launch_background.xml` stay clean.
   - Remove the unused 6.45 MB `assets/home-banner.png`.
5. **Member Profile Lock & Settings:**
   - Lock `name`, `phone`, `email`, `heightCm`, `currentWeight`, `goal`, `emergencyContact` to read-only for members in both `EditProfileScreen` and `firestore.rules`, allowing only `photoUrl` edits by members.
   - Keep Settings preferences (`themeMode`, `preferredUnit`, `notificationPrefs`, `showOnLeaderboard`) editable by members.
   - Verify `storage.rules` for member avatar uploads and staff gym/trainer image uploads.
6. **Unified Workout Categories & Recurrence Preview:**
   - Keep all workout categories unified in `muscle_groups` (no duplicate collection).
   - In the Admin workout assignment dialog, show a **live preview of the next 4–5 scheduled dates** based on the selected interval (`Daily`, `Every 3 days`, `Every 8 days`, or custom `N` days) and duration.

### Environment / SDK Constraint Note
- **`pubspec.yaml` vs CI vs Local Machine:**
  - `pubspec.yaml` specifies `environment: sdk: ^3.14.0`, and `.github/workflows/ci.yml` builds on **Flutter `3.50.1`**.
  - This local Windows environment currently has **Flutter `3.44.6` (Dart `3.12.2`)**, so `flutter pub get`, `flutter analyze`, `flutter test`, and local `flutter build` fail locally on SDK version solving until Flutter is upgraded to `3.50.1+` (or verified in CI).

### 4 Unfilled `[CHOOSE]` Decisions Pending User Selection
1. **Splash screen (`assets/hero.png`):** Hold off replacing `assets/hero.png` until you provide a clean image (without gym owner & `"GYM & CAEDIO"` typo) **OR** use `IMG_20261210_202215.png` temporarily for now.
2. **Admin Login on Mobile vs. Web:** Block admin/staff accounts from signing into the mobile Member App cleanly (`Please use the Web Admin Portal`) while fixing Web Admin login resilience **OR** allow admins to sign in on both Web Admin Portal and Mobile App (mobile shows member experience, never the desktop web shell).
3. **`UserRole.trainer` access to Admin Dashboard:** Keep blocked **OR** allow.
4. **First-time onboarding `BodyGoalScreen`:** Keep **OR** disable (given member body profile fields are now admin-managed/read-only after onboarding).

---

## Deliverable 1: Existing-Project Technical Audit (Targeted Summary)

*(Full codebase analysis in [01-system-analysis-report.md](file:///c:/Users/hp/Desktop/deepfitness-app/GR/01-system-analysis-report.md) and [02-faults-flaws-and-improvements.md](file:///c:/Users/hp/Desktop/deepfitness-app/GR/02-faults-flaws-and-improvements.md).)*

- **Branding & Android Splash:**
  - `assets/logo.png` (273 KB) is used by `DfAppLogo` (`lib/core/widgets/df_chrome.dart:30`).
  - `assets/hero.png` (1.30 MB) is used by `_HeroSplash` (`lib/features/splash/presentation/splash_screen.dart:240`).
  - `assets/home-banner.png` (6.45 MB) in `pubspec.yaml:87` is unused anywhere in `lib/`.
  - `android/app/src/main/res/values-v31/styles.xml` (`@color/launch_background` + `@drawable/splash_transparent`) and `launch_background.xml` (`@color/launch_background`) are already clean and minimal.
- **Admin Login (`router.dart`, `auth_controller.dart`, `sign_in_screen.dart`):**
  - `router.dart:116-118` redirects `UserRole.admin` (`isWebPortalRoleAllowed(role)`) to `/admin/members` even on mobile (`!kIsWeb`).
  - `auth_controller.dart:160-169` rejects any user without a `members/{uid}` doc (`accountNotSetUpProvider`).
  - `SignInScreen._submit` (`sign_in_screen.dart:110-118`) and `AuthController.build()` (`auth_controller.dart:149-158`) duplicate Web role checks and `signOut()`, and do not force-refresh claims (`currentRole(refresh: true)`) on login.
- **Back Button (`member_shell.dart`, `app_shell.dart`, `notification_handler.dart`, `plan_complete_screen.dart`):**
  - `MemberShell` uses `context.go`, and `NotificationHandler._openFor` / sub-pages use `context.go`, clearing the stack so `DfTopBar`'s `router.canPop()` fails. `PlanCompleteScreen` has `PopScope(canPop: false)` without `onPopInvokedWithResult`.
- **Events & Group Classes (`event.dart`, `booking_decision.dart`, `functions/src/booking_decision.ts`, `bookings.ts`, `firestore.rules`):**
  - `event_rsvps` (`firestore.rules:251-260`) and `rsvpWindowOpen` (`event.dart:26-27`) currently allow RSVP/withdraw right up to `startsAt`.
  - `bookSession` (`functions/src/bookings.ts:152-231`) and `cancelBooking` (`bookings.ts:381-388`) currently have **no** `startsAt - 24h` opening check or `startsAt - 15m` cutoff check.
  - `GroupClass.extractVideoId` / `embedUrl` (`group_class.dart:99-162`) supports Drive/YouTube/Vimeo; `VideoPlayerView` (`video_player_view.dart`) uses `WebViewWidget` on mobile and `launchUrl` on web; `ClassDetailScreen` -> `VideoPlayerScreen` -> fullscreen mounts multiple `WebViewWidget` instances and `allowNavigation` omits `isMainFrame`.
- **Member Profile (`edit_profile_screen.dart`, `firestore.rules:78-135`, `storage.rules:24-28`):**
  - `firestore.rules:78-87` currently lets members write `name`, `phone`, `email`, `goal`, `heightCm`, `currentWeight`, `emergencyContact`.
  - `storage.rules:24-28` allows `members/{uid}/profile/{fileName}` member write (`image/* < 5 MB`) and staff/self read, **and** `staff_directory` / gym image paths (`banners/**`, `classes/**`, `events/**`, `exercises/**` < 2 MB for `isStaff()`)—note there is currently **no** `staff/` or `trainers/` Storage rule if trainer photos are uploaded by staff (`members/{uid}/profile/` currently requires `isSelf(uid)`!).
- **Workouts, Muscle Groups & Plans (`muscle_groups`, `exercises`, `workout_plans`, `assigned_plans`):**
  - `muscle_groups` holds `{ name, sortOrder, deletedAt }`; `exercises` holds `muscleGroup` string; `workout_plans` holds `PlanItem[]`; `assigned_plans` holds `PlanExercise[]`, `currentIndex`, `status`.

---

## Deliverable 2 & 3: Requirement-by-Requirement Comparison

| Req | Current State | Target State | Implementation Summary |
|---|---|---|---|
| **1.1 & 4** | Old `logo.png`, owner cutout `hero.png`, unused 6.45 MB `home-banner.png`. | New gold logo across `assets/logo.png`, `tool/app_icon.png`, `web/icons/` & `favicon.png`; splash `hero.png` per choice; unused banner removed. | Resize/optimize Desktop logo PNG, run `flutter_launcher_icons`, update `web/` icons & `pubspec.yaml`, keep `values-v31/styles.xml` & `launch_background.xml` clean. |
| **1.2** | `router.dart` pushes admins to `/admin/members` on phones; missing `members/{uid}` blocks login; `SignInScreen` & `AuthController` race. | Reliable Admin & Member auth across Web & Mobile per `[CHOOSE]` rule. | Separate mobile vs web portal logic, allow admin resilience if `members/{uid}` missing on web, force claim check cleanly, remove race. |
| **1.3** | `context.go` wipes back stack; `DfTopBar` back button no-ops when `!canPop()`; system back exits on tabs. | Predictable in-app & hardware back button behavior. | Preserve tab shell stack / `PopScope` back to `/`, add fallback route on `DfTopBar`, push sub-routes properly, wire `PlanCompleteScreen` `PopScope`. |
| **1.4 & 2.4** | Member `Classes` shows `LIVE SCHEDULE` (`bookings` callable anytime before start); Admin manages `group_classes` + `class_sessions`. | Member **Upcoming Classes** (same `[startsAt - 24h, startsAt - 15m]` RSVP & cancel rules as Events) + Admin Upcoming Classes CRUD (name, description, date/time, duration, trainer info, thumbnail, optional video URL, publish toggle, attendee list). | Keep `group_classes`, `class_sessions`, `bookings`, `bookSession`/`cancelBooking`, `classReminders`! Add optional `description`, `isPublished`, `thumbnailUrl`, `videoProvider`, `videoId` overrides/sync on `class_sessions`; enforce `[24h, 15m]` window in `booking_decision.ts`/`.dart` & `bookings.ts`; update Admin & Member UI. |
| **1.5** | Events RSVP open until `startsAt` (`startsAt > request.time`). | Events RSVP & withdrawal open **only in `[startsAt - 24h, startsAt - 15m]`**. | Update `event.dart`, `events_screen.dart`, `event_detail_screen.dart`, `my_bookings_screen.dart`, and `firestore.rules` (`event_rsvps` `create` & `delete`). |
| **1.6** | Members edit 7 profile fields + photo. | Members edit **only `photoUrl`** (+ Settings prefs); admins retain full member edit. | Narrow `firestore.rules` `memberEditableFields()`, make `EditProfileScreen` read-only except photo, add Admin Edit Member Profile dialog & update `storage.rules` if admin edits trainer/member photos. |
| **2.1, 2.3, 2.5, 2.6** | Sidebar says `Plans`; `muscle_groups` is simple string picker; `assigned_plans` is linear `currentIndex` only. | Sidebar **`Workouts`**; unified `muscle_groups` CRUD (`Biceps`, `Triceps`, `Chest`, `Back`, `Legs`, `Shoulders`, `Cardio`, `Abs`, etc.) linked to both workouts/exercises & plans; Admin Members → Workouts → Assign by category with repeat interval (`Daily`, `Every 3d`, `Every 8d`, custom `N` days) + duration (`30`/`60`d) + live 4–5 date preview; Member App displays upcoming dates. | Extend `muscle_groups`, `exercises`, `workout_plans`, `assigned_plans`, `completion_logs` with optional additive fields (`categoryId`, `schedule`, `scheduledDateKey`); build date calculator + preview widget; preserve legacy plans & logs. |
| **3** | `VideoPlayerView` uses `WebViewWidget` (mobile) / external URL (web); direct MP4 not handled in `VideoPlayerView`; multi-WebView audio & subframe bugs. | Audited & tested with real YouTube / Drive / direct MP4 links on Web & Mobile. | Inspect/fix `GroupClass.extractVideoId`/`embedUrl`/direct MP4 handling, `allowNavigation` `isMainFrame`, single player instance, and report test matrix + limitations. |

---

## Deliverable 4: Additive Database & Security Architecture (Zero Collection Replacement)

### 4.1 Additive Schema Extensions
- **`events/{id}` & `event_rsvps/{eventId}_{uid}`**: Existing fields unchanged; rules tightened.
- **`group_classes/{id}` & `class_sessions/{id}` & `bookings/{sessionId}_{uid}`**:
  - `class_sessions/{id}` optional additive fields: `description` (`string?`), `thumbnailUrl` (`string?`), `videoProvider` (`string?`), `videoId` (`string?`), `isPublished` (`bool`, default `true` when absent for backward compatibility), `trainerId` (`string?`), `trainerPhotoUrl` (`string?`).
  - `bookings/{sessionId}_{uid}` & `bookSession` / `cancelBooking`: unchanged structure, adding server time-window enforcement (`startsAt - 24h <= now <= startsAt - 15m`).
- **`config/gym` & `members/{uid}` & `staff_directory/{uid}`**:
  - `config/gym`: optional `description` (`string`), `email` (`string`).
  - `members/{uid}` (for `trainer`/`admin`): optional `whatsapp` (`string?`), `bio` (`string?`), `specialty` (`string?`), mirrored into `staff_directory/{uid}` by `onMemberProfileChanged` (`functions/src/member_rules.ts:staffCardFrom`).
- **`muscle_groups/{id}` (Unified Category Collection)**:
  - Existing: `name`, `sortOrder`, `deletedAt`, audit fields.
  - Optional additive: `description` (`string?`), `isDefault` (`bool?`).
- **`exercises/{id}` & `workout_plans/{id}`**:
  - Optional additive: `categoryId` (`string?` -> `muscle_groups/{id}`) alongside `muscleGroup` string; `workout_plans/{id}` optional `categoryId` / `categoryIds: string[]`.
- **`assigned_plans/{id}` & `completion_logs/{id}`**:
  - `assigned_plans/{id}` optional additive: `assignmentMode` (`'sequential' | 'scheduled'`), `categoryId` (`string?`), `categoryName` (`string?`), `schedule: { intervalDays: int, durationDays: int, startDate: Timestamp, endDate: Timestamp, label: string }`.
  - `completion_logs/{id}` optional additive: `scheduledDateKey` (`string?`, `'YYYY-MM-DD'` IST) so recurring daily/interval workouts can log one completion per scheduled date (`${planId}_${dateKey}_${index}`) while older sequential plans keep `${planId}_${index}`!

### 4.2 Security Rules Updates (`firestore.rules` & `storage.rules`)
- **`firestore.rules`:**
  - `isActiveMember(uid)`: require `exists(memberPath(uid)) && ...` so missing member docs cannot bypass active checks.
  - `memberEditableFields()`: restrict member self-writes to `['photoUrl', 'preferredUnit', 'themeMode', 'notificationPrefs', 'notificationsEnabled', 'showOnLeaderboard', 'mustChangePassword', 'fcmTokens', 'updatedAt']` (removing `name`, `phone`, `email`, `goal`, `heightCm`, `currentWeight`, `emergencyContact`, and optionally `profileCompletedAt` depending on `BodyGoalScreen` choice).
  - `event_rsvps` `allow create` & `allow delete` (for non-staff):
    `get(eventPath(...)).data.startsAt - duration.value(24, 'h') <= request.time && get(eventPath(...)).data.startsAt - duration.value(15, 'm') >= request.time`
  - `completion_logs` `allow create`: add optional `'scheduledDateKey'` to `incoming().keys().hasOnly([...])` allow-list!
- **`storage.rules`:**
  - Verify `members/{uid}/profile/{fileName}` allows `isSelf(uid) && isImageUnder(5)` for member avatar upload, and add `|| isAdmin()` on `write` if admins also upload trainer/member avatars, plus `gym/{allPaths=**}` (or reuse `banners/**`) for staff gym imagery (`isStaff() && isImageUnder(2)`).

### 4.3 Cloud Functions Updates (`functions/src/`)
- **`functions/src/booking_decision.ts` & `bookings.ts`**:
  - Add pure helper `rsvpWindowStatus(startsAtMs, nowMs)` enforcing `[startsAt - 24h, startsAt - 15m]` (`RSVP_NOT_OPEN_YET`, `RSVP_CLOSED`, `CANCEL_CLOSED`).
  - Call in both `bookSession` and `cancelBooking` transactions against `session.startsAt` (using `Timestamp.now().toMillis()`).
- **`functions/src/member_rules.ts`**:
  - Update `staffCardFrom` to include `whatsapp`, `bio`, `specialty` when syncing `members/{uid}` -> `staff_directory/{uid}`.

---

## Deliverable 5–8: Phased Roadmap, File List, Risks & Testing Strategy

- **Phase 1 (Immediate after `[CHOOSE]` answers):** Branding & launcher icons (`logo.png`, `tool/app_icon.png`, `web/` icons, remove `home-banner.png`, `hero.png` per choice), Admin Login fix (`router.dart`, `auth_controller.dart`, `sign_in_screen.dart`), Back Button fix (`member_shell.dart`, `app_shell.dart`, `notification_handler.dart`, `plan_complete_screen.dart`).
- **Phase 2:** Bounded `[24h, 15m]` Event & Class RSVP rules (`event.dart`, `booking_decision.dart`, `functions/src/booking_decision.ts`, `bookings.ts`, `firestore.rules`), Member Profile photo-only lock (`EditProfileScreen`, `ProfileController`, `MemberRepository`, `firestore.rules`, `storage.rules` + Admin Member Edit dialog), and Gym & Trainer Admin Management (`admin_gym_screen.dart`, `GymInfo`, `staffCardFrom`).
- **Phase 3:** Admin Sidebar rename (`Plans` -> `Workouts`), unified `muscle_groups` category CRUD, `AdminMemberDetailScreen` category-based assignment + interval/duration scheduler with **live 4–5 date preview**, and Member App scheduled workout view.
- **Phase 4:** Upcoming Classes Member + Admin overhaul (on top of `group_classes`/`class_sessions`/`bookings`) + real video-link testing (YouTube, Google Drive, direct MP4 on Web & Mobile) + test report.
- **Phase 5:** Full verification (`functions` unit + emulator tests, `rules-tests` Vitest, Dart tests & `flutter analyze` via Flutter `3.50.1` / CI, manual Web & Android review).
