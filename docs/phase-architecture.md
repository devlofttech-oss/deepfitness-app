# Phase architecture — freeze note

A pointer and a freeze list for the gap-closure program. The design is
[`phased-gap-closure.md`](phased-gap-closure.md); if this note disagrees with
it, the design wins. Spec: `Deep-Fitness-Mysore-Developer-Spec.pdf` (30 Nov 2026).

Phone-number sign-in is frozen. Module 01 work is email only.

## Do-not-touch

| Frozen | What stays |
|---|---|
| `lib/core/services/auth_service.dart` | `startPhoneSignIn`, `confirmPhoneCode`, `normalizePhone`. Email methods (`signInWithEmail`, `registerWithEmail`, `sendPasswordReset`, `updateEmailWithVerification`) may be called, not rewritten. |
| `lib/features/auth/presentation/verify_code_screen.dart` | Entire file. |
| `lib/features/auth/presentation/sign_in_screen.dart` | The mobile toggle, `_phoneFields`, `_sendCode`, and the phone `TextField`. Email form may be verified, not redesigned. |
| `lib/features/profile/presentation/edit_profile_screen.dart` | Phone `TextField` behaviour. No OTP re-verify on phone change. |
| `legacy/supabase-era/` | Read-only reference. No imports from `lib/`. |
| `dandiya-night-2026/` | Separate Next.js project. No edits, no shared deploy. |
| Admin host | Stays `lib/admin` on Flutter web. Same Firebase project, same `GoRouter`. |
| Collection rename | No big-bang rename of live collections or fields. |
| Lapse | Never `FirebaseAuth.signOut` because a membership lapsed. |
| Functions region | Default `us-central1`. Do not move it. |

## Field names that stay

| PDF name | Live name | Where |
|---|---|---|
| `joiningDate` | `joinedAt` | `members/{uid}`, set by `onMemberCreate` |
| `membershipExpiresAt` | `expiryDate` | `members/{uid}`, read by `lapseExpiredMemberships` and `isActiveMember` |
| token map / per-device docs | `fcmTokens` string array | `members/{uid}.fcmTokens` |
| `plans` | `workout_plans` | collection |
| `assignments` | `assigned_plans` | collection |
| `completionLogs` | `completion_logs` | collection, only report source |
| `events/{id}/rsvps` | `event_rsvps` | collection, id `${eventId}_${memberId}` |
| `classes` / `classSessions` | `group_classes` / `class_sessions` | collections |
| `classSessions/{id}/bookings` | `bookings` | collection |
| `membershipStatus` | `membershipStatus` | `active` / `lapsed` / `suspended` |

`role` on the member document is a UI mirror. The `role` custom claim is the
authority in rules (`request.auth.token.role`).

## Extension points

| Concern | Extend this | Do not |
|---|---|---|
| Session, lapse, logout cache | `AuthController` | Add a lapsed `AuthStage` |
| Member reads / profile writes | `MemberRepository` | Let widgets touch `members` |
| Plan snapshot | `snapshotExercises` in `lib/admin/domain/plan_assignment.dart` | Copy by exercise id alone once `items` exists |
| Progress write | `AssignedPlanRepository.recordOutcome` | Write the log from `ExerciseScreen` |
| Report maths | `WorkoutReport.from` | Add a stored report document |
| Booking capacity | `functions/src/bookings.ts` after Phase 5 | Also adjust `bookedCount` in the client |
| Push | `pushToMember` in `functions/src/shared.ts` | Send FCM from the client |
| Rules | one new `match` plus `rules-tests` | Open the catch-all |
| Admin UI | a screen under `lib/admin/presentation`, data via `AdminRepository` | Call Firestore from the dialog |
| Routing | `lib/app/router.dart` | Add a second router for admin |

New collections are added to `Collections` in
`lib/core/repositories/base_repository.dart`, to `functions/src/shared.ts`, and
get their own `match` in `firestore.rules` (which ends in a default deny).
