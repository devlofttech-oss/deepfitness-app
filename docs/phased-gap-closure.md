# Deep Fitness Mysore — Phased Gap Closure

| | |
|---|---|
| Author | Deep Fitness engineering |
| Date | 2026-12-02 |
| Status | Draft |
| Audience | Senior engineers working in this repository |
| Spec | Remaining gaps against `Deep-Fitness-Mysore-Developer-Spec.pdf` (30 Nov 2026), measured against the code, not against `docs/module-status.md` |
| App | Flutter package `deepfitness`, version `1.0.1+2` (`pubspec.yaml`), application id `com.deepfitness.app` |
| Backend | One Firebase project, id `deepfitess-app` (the spelling is live and is not renamed) |

## Overview

The member app and the staff dashboard are one Flutter codebase (`lib/`, `lib/admin/`) on one Firebase project. Most of modules 01–08 already exist as feature folders, security rules, and Cloud Functions. The remaining work is a set of holes: a few member-facing behaviours that are only partly wired, a workout-log shape that cannot support the missing report figures, an events model without an end or a per-event reminder, and one architectural mismatch — class booking is still a client transaction in `BookingRepository.book`, while the spec requires a callable that owns capacity.

This document is the implementation architecture for closing those holes inside the current application. There is no rewrite, no second app, and no new admin web stack. Each phase extends a named file, says what it must not touch, and has a check a developer can run before the next phase starts. Live Firestore field names stay as the Android app already writes them. Where the PDF uses a different name, the mapping is documented and the stored name does not change.

Phone-number sign-in is frozen. Module 01 work is email only.

## Background & Motivation

The gym is one site (Deep Fitness Mysore). Design for a few hundred member documents, one or two devices each, and list queries that already paginate. Peak contention that matters is a single class session filling, not a million-user fan-out. A booking callable should commit in under 1.5 s at p95 from a handset in Mysore to the same default Cloud Functions region the existing callables use (`us-central1`, because `onCall` handlers in `functions/src` set no region and `FirebaseFunctions.instance` in the client uses the default). Do not move region in this program: a region change would orphan `sendAnnouncement` and `setUserRole`.

What already works, and must keep working:

- Email and phone auth, onboarding, profile edit, photo resize to a 1024 px JPEG (`lib/core/utils/image_resizer.dart`, called only from `StorageService`), daily lapse job.
- Exercise library, plan template reorder, snapshot-on-assign, sequential unlock, skip reason sheet, batch completion log.
- Week / month / custom report from one `completion_logs` query, overall completion rate, sets chart, streaks, PNG share.
- Upcoming events, detail, RSVP toggle, daily 07:00 Asia/Kolkata reminder job.
- Class video WebView embed, timetable, client booking transaction, waitlist promotion push.
- FCM token save / refresh / remove / prune, foreground / background / terminated routing, announcement mirror.
- Flutter web admin shell under `lib/admin`, same `GoRouter`, same project.
- `firestore.rules`, `storage.rules`, `firestore.indexes.json`, `RepositoryFailure`.

`docs/module-status.md` percentages are not an input. Several items it would call done are missing in code (per-item plan overrides, report volume, booking callable, notification segments). Several items a gap list might call missing are already in code and are verification gates, not rebuilds (email signup UI, logout cache clear, lapsed action blocks).

### Current shape (verified)

```
lib/main.dart                          Firebase init, background FCM entry
lib/app/router.dart                    GoRouter, staff vs member redirect
lib/features/<feature>/{data,domain,presentation}
lib/admin/{application,data,domain,presentation}
lib/core/{models,repositories,services,utils,widgets,constants}
functions/src/{index,shared,members,scheduled,bookings,announcements}.ts
firestore.rules  storage.rules  firestore.indexes.json
rules-tests/*.test.js                  emulator tests against those rules
test/*.dart                            pure Dart tests, no emulator
```

Widgets do not call Firestore. Repositories extend `BaseRepository` (`lib/core/repositories/base_repository.dart`), which owns `guard`, `notDeleted` (`deletedAt == null` via `isNull`), and cursor pagination. Collection names live in `Collections` on that file and again in `functions/src/shared.ts`. A new collection is added in both, plus a rules match. The rules file ends in a default deny.

Auth session is `AuthController` (`lib/features/auth/application/auth_controller.dart`). Stage is `signedOut | needsProfile | ready`. Lapse is not a stage. `AuthSession.isLapsed` reads `Member.isLapsed`. The router leaves a lapsed member on the member shell; `/renew` is available and is not a sign-out. Action blocks already call `AppConstants.lapsedActionMessage` from `PlanProgressController`, `RsvpController`, and `BookingController`. Rules repeat the block with `isActiveMember`.

### Field names that stay

The PDF names are not written. Readers accept the live names only.

| PDF name | Live name | Where |
|---|---|---|
| `joiningDate` | `joinedAt` | `members/{uid}`, set by `onMemberCreate` |
| `membershipExpiresAt` | `expiryDate` | `members/{uid}`, read by `lapseExpiredMemberships` and `isActiveMember` |
| token map / per-device docs | `fcmTokens` string array | `members/{uid}.fcmTokens` |
| (various) | `assigned_plans` | collection |
| (various) | `completion_logs` | collection, only report source |
| (various) | `event_rsvps` | collection, id `${eventId}_${memberId}` |
| (various) | `membershipStatus` | `active` / `lapsed` / `suspended` |

`role` on the member document is a UI mirror. The custom claim set by `setUserRole` / `onMemberCreate` is the authority (`request.auth.token.role`). Do not start trusting the document field in rules.

### Do-not-touch list

Every phase inherits this. A phase that needs one of these files may read it and must not change the named behaviour.

| Frozen | What stays |
|---|---|
| `lib/core/services/auth_service.dart` | `startPhoneSignIn`, `confirmPhoneCode`, `normalizePhone`. Email methods (`signInWithEmail`, `registerWithEmail`, `sendPasswordReset`, `updateEmailWithVerification`) may be called, not rewritten. |
| `lib/features/auth/presentation/verify_code_screen.dart` | Entire file. |
| `lib/features/auth/presentation/sign_in_screen.dart` | The mobile toggle, `_phoneFields`, `_submitPhone`, and the phone `TextField`. Email form may be verified, not redesigned. |
| `lib/features/profile/presentation/edit_profile_screen.dart` | Phone `TextField` behaviour. No OTP re-verify on phone change. |
| `legacy/supabase-era/` | Read-only reference. No imports from `lib/`. |
| `dandiya-night-2026/` | Separate Next.js project. No edits, no shared deploy. |
| Admin host | Stays `lib/admin` on Flutter web. Not a new web app. Same Firebase project, same `GoRouter`. |
| Collection rename | No big-bang rename of live collections or fields. |
| Lapse | Never `FirebaseAuth.signOut` because a membership lapsed. |

## Goals & Non-Goals

### Goals

- Close the in-scope gaps in modules 01, 02, 03, 04, 05, 06, 07, 08 and the cross-cutting list, in the phase order below.
- Keep each phase mergeable on its own and reversible until its acceptance check passes.
- Leave a lapsed member signed in. Block actions with `AppConstants.lapsedActionMessage` and `isActiveMember`.
- Move booking capacity into `functions/src/bookings.ts` with an explicit rollback flag, then delete the client transaction.
- Keep `completion_logs` as the only source reports read.
- Ship iOS from this same codebase (email + push). Phone OTP on iOS is not a goal.

### Non-Goals

- Rewriting the app, splitting a second member app, or replacing the Flutter web dashboard.
- Renaming `joinedAt`, `expiryDate`, `fcmTokens`, `assigned_plans`, `completion_logs`, `event_rsvps`.
- Phone OTP, reCAPTCHA return URLs, or OTP re-verify when the profile phone changes.
- Multi-gym tenancy, public self-serve registration policy changes, or Apple Sign-In.
- Changing the Cloud Functions region.
- Queueing authoritative writes for later replay.
- A backfill that rewrites historical completion logs to invent reps.

## Proposed Design

### Module dependencies

```mermaid
flowchart TD
  P0[Phase 0 Freeze]
  P1[Phase 1 Email gate]
  P2[Phase 2 Plan contract]
  P3[Phase 3 Reports]
  P4[Phase 4 Events]
  P5[Phase 5 Booking callable]
  P6[Phase 6 Notifications]
  P7[Phase 7 Admin]
  P8[Phase 8 Hardening]
  P9[Phase 9 iOS]

  P0 --> P1
  P1 --> P2
  P2 --> P3
  P1 --> P4
  P1 --> P5
  P4 --> P6
  P5 --> P6
  P2 --> P7
  P4 --> P7
  P5 --> P7
  P6 --> P7
  P3 --> P8
  P6 --> P8
  P7 --> P8
  P8 --> P9
```

Phase 4 does not need Phase 2's schema. Phase 5 does not need Phase 3's report maths. The diagram shows those feature edges. The PR plan is stricter than the diagram: PR 4 depends on PR 3, and PR 5a depends on PR 4, so the plan transaction and the booking callable are not in review together and `essential` has a single owner (PR 4). Phase 6 needs the event edit push and the booking confirmation contract. Phase 7 operates those contracts and must not invent parallel writes. Phase 9 is last so TestFlight contains the hardened build.

No feature reorder is required. The code does not show a hidden dependency that would put reports before the log shape, or admin roster actions before the booking callable.

### Extension points later phases use

| Concern | Extend this | Do not |
|---|---|---|
| Session, lapse, logout cache | `AuthController` | Do not add a lapsed `AuthStage` |
| Member reads / profile writes | `MemberRepository` | Do not let widgets touch `members` |
| Plan snapshot | `snapshotExercises` in `lib/admin/domain/plan_assignment.dart` | Do not copy by exercise id alone once `items` exists |
| Progress write | `AssignedPlanRepository.recordOutcome` | Do not write the log from `ExerciseScreen` |
| Report maths | `WorkoutReport.from` | Do not add a stored report document |
| Booking capacity | `functions/src/bookings.ts` after Phase 5 | Do not "also" adjust `bookedCount` in the client |
| Push | `pushToMember` in `functions/src/shared.ts` | Do not send FCM from the client |
| Rules | one new `match` plus `rules-tests` | Do not open the catch-all |
| Admin UI | a screen under `lib/admin/presentation`, data via `AdminRepository` | Do not call Firestore from the dialog |
| Routing | `lib/app/router.dart` | Do not add a second router for admin |

### Shared decisions that bind every phase

Soft delete remains `deletedAt` via `BaseFields.onDelete`. Queries keep using `BaseRepository.notDeleted`. Restore is `deletedAt: null`, not a recreate.

Staff identity stays the `role` custom claim. `isStaff()` in `firestore.rules` is unchanged.

New feature code follows `data / domain / presentation`. Repositories wrap Firebase. A new callable is invoked from a repository, the same way `AdminRepository.sendAnnouncement` calls `sendAnnouncement`.

Timestamps are stored as Firestore timestamps (UTC instants). Display of class and event schedules is converted to `Asia/Kolkata` in Phase 8. Report day buckets stay device-local: `startOfDay` in `lib/features/workout_report/domain/report_range.dart` is documented as the member's local midnight, and this program does not change that. Mysore handsets set to IST already match the gym day.

Scale caps used when a batch or fan-out needs a number:

- Members in one assign call: 100 (one Firestore batch, one write each, under the 500-write limit).
- Waitlist renumber inside one transaction: 50. Above that the callable fails instead of partially renumbering. A single gym session will not reach it.
- FCM multicast: 500 tokens per `sendEachForMulticast`, which is the API limit.
- Report query: `ReportRepository.logsInRange` keeps a cap of 2000, but Phase 3 changes the order to `completedAt` descending so the cap keeps the newest logs. At twenty logged exercises a day that is one hundred days. Week and month stay under the cap. A longer custom range must say the earlier days were left out. It must not be labelled as a complete range or as "the first 2000".

---

### Phase 0 — Baseline and freeze

**Goal.** Freeze the extension points and the do-not-touch list so later phases implement against one note instead of rediscovering them.

**In scope.** A short repo note at `docs/phase-architecture.md` containing: the do-not-touch table, the field-name mapping, the extension-point table, and a link to this design. No feature work. No dependency bumps. No rule edits.

**Out of scope.** Any behaviour change. Editing `docs/module-status.md` percentages. Touching phone auth, `legacy/`, or `dandiya-night-2026/`.

**Files.** Add `docs/phase-architecture.md` only. Read, do not modify: `lib/app/router.dart`, `lib/core/repositories/base_repository.dart`, `functions/src/index.ts`, `firestore.rules`.

**Data.** None.

**Rules / indexes.** None.

**Acceptance.**

- The note lists every frozen path in the table above.
- `flutter test` and `functions` `npm run build` are green with no source diff outside the note.
- Device check: none. This phase does not ship a binary.

**Stays green.** The whole current suite: `test/auth_test.dart`, `test/assigned_plan_test.dart`, `test/plan_assignment_test.dart`, `test/plan_screen_test.dart`, `test/booking_test.dart`, `test/event_test.dart`, `test/member_journey_test.dart`, `test/report_screen_test.dart`, `test/workout_report_test.dart`, and `rules-tests` (`npm test` from `rules-tests/`).

**Risk.** Low. A note that contradicts the code would send later phases the wrong way. Mitigation: the note is a pointer and a freeze list, not a second spec. If it disagrees with this design, this design wins.

**Rollback.** Delete the note.

---

### Phase 1 — Module 01 email gate

**Goal.** Prove the email path, client validation, logout cache clear, and lapsed read-versus-action split are actually wired, and fix only a hole the checks expose.

**In scope.** Verification, plus the smallest fix if a check fails, inside the email and session files. Confirm all of the following, which the code already contains:

- Email UI: `SignInScreen._submitEmail` calls `AuthService.registerWithEmail` when `_isSignUp` is true and `signInWithEmail` otherwise. Validators are `validateEmail`, `validatePassword`, `validateConfirmPassword`, `validateName` in `lib/core/utils/validators.dart` (minimum password length 6, matching `createMember`).
- Profile create: the email branch `_submitEmail` calls `MemberRepository.createProfile` with `name` and `email` only. The method itself still writes `phone` when the argument is non-null (`if (phone != null) 'phone': phone`). `AuthController.completeProfile` passes `user.phoneNumber` and must keep doing so. Phase 1 must not delete that phone write. Protected fields stay with `onMemberCreate`.
- Logout: `AuthController.signOut` unregisters the FCM token first, then `AuthService.signOut`, then `_clearLocalCaches` (`FirebaseFirestore.terminate` + `clearPersistence` off web, image cache clear, invalidate of plan, report, booking, RSVP, announcement, and selected-day providers).
- Lapse: `Member.isLapsed` is true when status is not `active` or when `expiryDate` is in the past. Router does not sign the member out. Home shows the lapsed banner (`lib/features/home/presentation/home_screen.dart`). Complete, skip, RSVP, and book return `FailureKind.permissionDenied` with `AppConstants.lapsedActionMessage`. Rules: `isActiveMember` on assigned-plan progress, completion-log create, RSVP create/delete, booking create.

**Out of scope.** Any edit to `startPhoneSignIn`, `confirmPhoneCode`, `normalizePhone`, `verify_code_screen.dart`, the mobile toggle, or the phone `TextField`s on sign-in and edit-profile. OTP re-verify on phone change. New auth providers. Rebuilding screens that already pass the checks.

**Files and functions.** Read and, only if a check fails, patch:

- `lib/features/auth/presentation/sign_in_screen.dart` — email branch only (`_submitEmail`, `_emailForm`).
- `lib/core/utils/validators.dart`
- `lib/features/auth/application/auth_controller.dart` — `signOut`, `_clearLocalCaches`
- `lib/features/auth/data/member_repository.dart` — only if email signup leaves a nameless document. Do not remove the existing `phone` write from `createProfile`.
- `test/auth_test.dart` — add the cases below if they are not already covered

Do not modify `lib/core/services/auth_service.dart` phone methods. Calling `registerWithEmail` from the screen is already done.

**Data read.** `members/{uid}` fields `name`, `email`, `membershipStatus`, `expiryDate`, `joinedAt`. No new fields. No rename.

**Rules / indexes.** None expected. If a lapsed member can still create a `completion_log` in the emulator, fix `isActiveMember` rather than adding a client-only check. The client checks in the three controllers must stay as well: rules are the control, the message is the UI.

**Acceptance.**

- Unit: the existing individual tests in `test/auth_test.dart`, not renamed groups: `validateName rejects empty input`, `validateEmail enforces format`, `validateOptionalEmail allows empty but checks non-empty`, `validatePassword enforces minimum length`, `validateConfirmPassword checks match`. Existing lapse tests, quoted in full: `an active membership whose date has passed counts as lapsed`, `lapsed member cannot complete or skip exercises`, `lapsed member cannot RSVP to events`, `lapsed member cannot book a class`. Add one test that `Member.isLapsed` is independent of any sign-out API (the model has no auth dependency; keep it that way).
- Device (Android, current debug build): create an account with the email form using an invalid email (blocked before the network), a five-character password (blocked), then a valid email. Land in onboarding if the name path requires it, or home if signup already wrote the name. Sign out. Sign back in and confirm the previous member's plan is not still on screen (cache clear). As a staff-lapsed test member, open home (history and banner visible, still signed in) and confirm complete, RSVP, and book show `AppConstants.lapsedActionMessage`.
- Phone toggle still reaches `verify_code_screen.dart`. Do not "fix" it.

**Stays green.** `test/booking_test.dart`, `test/event_test.dart`, `rules-tests` members and training suites. Phone normaliser tests stay untouched and green, under their real titles: `adds the default country code to a national number` and `drops the trunk zero before adding the country code`.

**Risk.** Medium if a "small fix" starts editing phone sign-in. Mitigation: the phase is a gate. A failing phone test is a stop, not a licence to edit `normalizePhone`. Severity if someone "helps" by adding phone-change OTP: high, because it is out of scope and touches a live auth path. Reject that change in review.

**Rollback.** Revert the patch. There is no migration.

---

### Phase 2 — Workout plan contract (module 02)

**Goal.** Make the assignment snapshot carry per-item sets, reps, and note; record reps on an immutable completion log in the same transaction as the unlock; and show every active plan on Home, including a photo on locked tiles.

**In scope.**

1. Per-item override on the template, copied onto the snapshot at assign time.
2. Snapshot immunity: editing the template or the library exercise does not write `assigned_plans`.
3. Progress subcollection written in the same transaction as the log and the index.
4. `repsDone` (and the ids needed to group a report) on `completion_logs`.
5. Multi-member assign, capped at 100.
6. All active assignments on Home, not only the newest.
7. Locked tiles show `PlanExercise.stillUrl`.
8. Replace the batch in `recordOutcome` with one transaction.

**Out of scope.** Report figures (Phase 3). Admin muscle-group manager, duplicate-plan button, and audit stamps (Phase 7) — Phase 2 only adds the repository method Phase 7 will call. Changing phone or auth. Renaming collections.

#### Data written and read

`workout_plans/{id}` gains `items`, an array of maps, ordered:

```text
items: [{ exerciseId: string, sets: int, reps: int, note: string }]
```

`exerciseRefs` continues to be written as the ordered id list derived from `items`, so older readers and `snapshotExercises` keep working. On read, if `items` is absent, synthesize it from `exerciseRefs` plus the library defaults (`Exercise.defaultSets`, `Exercise.defaultReps`, note `''`). That is the compatibility path for plans already in production. New saves write both.

`PlanExercise` gains `note` (default `''`). `PlanExercise.snapshot` copies `sets`, `reps`, and `note` from the template item when present, otherwise from the library exercise. `toMap` / `fromMap` round-trip `note`. Existing assignment documents without `note` read as empty. No backfill.

`completion_logs` new fields, written only by new completions (old documents are not migrated):

| Field | Type | Purpose |
|---|---|---|
| `exerciseId` | string | stable id from the snapshot |
| `exerciseIndex` | int | position in the snapshot at completion time |
| `repsDone` | int | 0 when skipped |
| `planTitle` | string | denormalised so a report does not depend on the plan document surviving |

`setsDone` and `skipReason` stay. Volume is not stored. It is `setsDone * repsDone` at read time. Logs written before this phase have no `repsDone` and contribute 0 volume. Do not guess reps from the plan.

Document id for a new log is `${assignedPlanId}_${exerciseIndex}` instead of `collection.doc()` auto-id. A retry hits the same id. Combined with append-only rules (update denied), a second commit fails closed rather than double-counting. Existing random-id logs stay where they are and remain readable.

Progress subcollection, for the plan screen's per-item record, not for reports:

```text
assigned_plans/{assignedPlanId}/progress/{exerciseIndex}
  exerciseId, exerciseName, outcome: completed|skipped,
  setsDone, repsDone, note, skipReason|null,
  completedAt, memberId
  + BaseFields
```

The parent `assigned_plans` document still stores `currentIndex` and `status`. `AssignedPlan.advanceUpdate` stays limited to `currentIndex`, `status`, `updatedAt`, because that is what `onlyProgressChanged` in `firestore.rules` allows a member to write. The member does not gain the right to edit `exercises`, `title`, or `note` on the parent.

`recordOutcome` becomes one transaction:

1. Read the assignment and `progress/{index}`.
2. Reject if `exerciseIndex != currentIndex` (cannot complete a locked or already-passed item).
3. Reject if the progress doc exists (already recorded).
4. Reject if the caller's membership is lapsed — the rule also rejects, the client still shows `lapsedActionMessage` first.
5. Create the completion log, create the progress doc, update the parent with `advanceUpdate()`.

Skip still advances and still requires a non-empty reason (`showSkipReasonSheet`, presets in `skip_reason_sheet.dart`). Skip writes `setsDone: 0`, `repsDone: 0`. Complete writes the set count from `ExerciseScreen._setsDone` and `repsDone: exercise.reps` (the snapshot value, not a free-typed number — the screen already shows `sets × reps` and ticks sets). A future per-set rep edit is out of scope; the snapshot rep count is the logged rep count.

Home: replace the single-document assumption of `watchCurrent` (limit 1, newest). Add `watchActive(memberId)` filtering `status == active`, `notDeleted`, `orderBy assignedAt` descending. Request 21 documents and render at most 20. If a 21st document comes back, show the line "Showing 20 active plans." and do not drop it silently. Twenty active plans is not impossible once multi-assign exists, so the cap is visible. `currentPlanProvider` remains the newest active plan so existing `/plan` links keep a default. The selected assignment is a `StateProvider<String?>` in `assigned_plan_controller.dart`, not a new route and not `GoRouter` `extra`. `lib/app/router.dart` is intentionally unchanged in this phase. `HomeScreen` renders one `_WorkoutCard` per rendered plan. Tapping a card sets the provider and opens `/plan`. Completing plan A must not advance plan B. `PlanProgressController.complete` already takes an `AssignedPlan`; thread the selected plan through `ExerciseScreen` rather than re-reading "the" current plan.

Locked tiles: `_ExerciseTile` in `plan_screen.dart` currently shows a lock icon and the name, not `stillUrl`. Show a 48 px thumbnail from `exercise.stillUrl` for every state, including locked. Use a new `lib/core/widgets/df_network_image.dart` that is `Image.network` plus a coloured placeholder and an error icon. Phase 8 replaces the body of that widget with a disk cache. Call sites do not change again.

Multi-assign: `AdminRepository.assignPlan` gains `memberIds`. It builds the snapshot once via `snapshotExercises`, then writes one `assigned_plans` document per id in batches of 100. Re-assigning the same member does not cancel the previous plan; multiple active plans are now legal. Assigning to a lapsed member is allowed; they can read and cannot record progress until renewed. The plans screen's single-member picker stays working by passing a one-element list. The multi-select UI itself is Phase 7. Phase 2 ships the repository method and a unit test.

#### Files and functions

- `lib/core/models/workout_plan.dart` — parse/write `items`, keep `exerciseRefs`.
- `lib/core/models/assigned_plan.dart` — `PlanExercise.note`.
- `lib/core/models/completion_log.dart` — new fields, deterministic id helper, `repsDone` in `create`.
- `lib/admin/domain/plan_assignment.dart` — `snapshotExercises` prefers `items`.
- `lib/admin/data/admin_repository.dart` — `assignPlan` multi-member; `savePlan` writes `items` and derived `exerciseRefs`.
- `lib/admin/presentation/admin_plans_screen.dart` — per-row sets/reps/note editors in `_PlanBuilderDialog`. This is the data-entry half of the override. It is in this phase because a snapshot cannot contain overrides the builder cannot write. Duplicate and multi-select chrome stay in Phase 7.
- `lib/features/workout_plan/data/assigned_plan_repository.dart` — `watchActive`, transactional `recordOutcome`.
- `lib/features/workout_plan/application/assigned_plan_controller.dart` — active-list provider; pass `repsDone`.
- `lib/features/workout_plan/presentation/plan_screen.dart`, `exercise_screen.dart`, `lib/features/home/presentation/home_screen.dart`.
- `lib/core/widgets/df_network_image.dart` — new.
- Do not edit `lib/app/router.dart`. Selection is the `StateProvider` above. A deep link to `/plan` still opens the newest active plan.

**Rules.** Add a path helper in the same style as `memberPath`, then the match. `get(parent)` and a bare `/assigned_plans/...` path will not deploy.

```text
function assignedPlanPath(planId) {
  return /databases/$(database)/documents/assigned_plans/$(planId);
}

match /assigned_plans/{planId}/progress/{index} {
  allow read: if isStaff() || isSelf(resource.data.memberId);

  allow create: if isActiveMember(request.auth.uid)
                && isSelf(incoming().memberId)
                && isSelf(get(assignedPlanPath(planId)).data.memberId)
                && index == string(incoming().exerciseIndex)
                && incoming().exerciseIndex == get(assignedPlanPath(planId)).data.currentIndex;

  allow update, delete: if false;
}
```

Read uses `resource.data.memberId`, not a `get()` of the parent. A collection query or snapshot listen cannot be proven from `get()`, and the progress document already stores `memberId`. The parent `get()` is on create only, so a member cannot write progress onto someone else's plan, and the document id must be the decimal string of `exerciseIndex` (the id `0` matches exercise index 0). Create also requires that index to equal the parent's `currentIndex`, so a client cannot log a locked item through this path.

This is not the authority for the unlock. `onlyProgressChanged` on the parent still allows a member to write `currentIndex`, `status`, and `updatedAt` with no log and no progress doc. Firestore rules `get()` does not see other writes in the same commit, so the parent update cannot require the progress doc created beside it. Phase 2 does not claim the transaction is the security boundary. The transaction is the app's write path. A modified client can still jump the index. That hole stays until a later rules change that is out of this program. `AssignedPlan.advanceUpdate` continues to emit only those three keys.

Completion-log create stays as it is: `isSelf(incoming().memberId)` and `isActiveMember`. Do not start allowing log updates.

**Indexes.** Add composite on `assigned_plans`: `memberId ASC`, `status ASC`, `deletedAt ASC`, `assignedAt DESC`. Keep the existing `memberId + deletedAt + assignedAt` index; history uses it.

**Acceptance.**

- Unit: extend `test/plan_assignment_test.dart` so an item note and a non-default rep count survive `snapshotExercises`, and a later mutation of the library `Exercise` does not change the snapshot already built. Extend `test/assigned_plan_test.dart` for `note` round-trip and for `advanceUpdate` still emitting only `currentIndex`, `status`, `updatedAt`. Extend `test/member_journey_test.dart` so a completion map contains `repsDone` and volume `setsDone * repsDone` is computable, and a skip stores 0 reps and its reason. Add a pure test that a second record at the same index is a conflict (the transaction's guard, extracted if needed so it can run without Firestore).
- Rules: extend `rules-tests/training.test.js` — member can create `progress/0` when `exerciseIndex` is 0 and `currentIndex` is 0, and can query `progress` where `memberId` is themselves; cannot update a progress doc; cannot create `progress/1` while `currentIndex` is 0; cannot create it on another member's plan; lapsed member cannot create it; member still cannot change `exercises` on the parent; member can still advance `currentIndex` alone (the accepted hole).
- Device: assign a two-exercise plan with reps 8 and a note on exercise 2 to one member. Confirm Home shows it. Edit the template reps to 15. Re-open the member plan and confirm it still says 8 and the note is unchanged. Lock tile for exercise 2 shows the still (or the placeholder if the exercise has no media). Complete exercise 1. Confirm one log, one progress doc, `currentIndex == 1`. Airplane mode: the complete button fails and the index does not move (transaction, not a queued batch).

**Stays green.** Phase 1 auth and lapse tests. `test/booking_test.dart`. Existing `only the first exercise is open on a fresh plan` tests. `rules-tests` bookings and content suites, untouched.

**Risk.** High if the log id change splits history. Severity: medium. Mitigation: old auto-id logs are not rewritten; reports query by `memberId + completedAt`, not by id. Deterministic ids apply only to new writes. Risk: the progress rule's `get` of the parent counts toward the 10-get limit; this rule uses one get. Fine.

**Rollback.** Revert the client and the rules match. Documents already written with `items`, `note`, `repsDone`, or `progress/*` are forward-compatible: old builds ignore unknown fields, and `fromMap` defaults cover the new ones if a new build rolls back to an old parser only when the old parser is what is installed. An old build will not write `repsDone`. Do not delete the new fields in a rollback script.

---

### Phase 3 — Reports (module 03)

**Goal.** Derive per-plan completion, volume, skip-by-reason, and consistency from the Phase 2 log, and stop counting a skipped-only day as a streak day.

**In scope.** Changes to `WorkoutReport.from` and the report screen / share card. Empty and truncated states. No new collection.

**Out of scope.** Changing `recordOutcome`. Changing `startOfDay` to IST or UTC. A server-side aggregation. Editing historical logs.

#### Definitions (locked)

All figures come from the logs `ReportRepository.logsInRange` already returns. One query on `memberId` + `completedAt`. Maths stays in Dart.

- **Overall completion rate.** Unchanged: `completed / (completed + skipped)` inside the range. Untouched exercises are not failures. 0 when nothing was logged.
- **Per-plan completion rate.** Group by `assignedPlanId`. Same ratio inside each group. Label with `planTitle` when present, else the id. Plans with no log in the range are omitted, not shown as 0%.
- **Volume.** Sum of `setsDone * repsDone` over non-skipped logs. Missing `repsDone` reads as 0 via `readInt`. The screen footnotes "older sessions have no rep count" when any non-skipped log in the range has no `repsDone` field. Do not backfill.
- **Skips by reason.** `Map<String, int>` of `skipReason` on skipped logs. Null or blank becomes `Unspecified`.
- **Consistency.** Days in the range that contain at least one non-skipped log, divided by the number of days in the range. 0 when the range is empty. This is not "planned days": plans are not calendar-scheduled, so the denominator is the range the member selected.
- **Streak.** A day is active only when it contains a non-skipped log. The current test `a skipped exercise still counts as showing up` in `test/workout_report_test.dart` is the bug. Invert it. `_currentStreak` / `_longestStreak` and `DailyActivity.hasActivity` must use completed-only. Several skipped logs on one day still count as one day only if that day also has a completion; if it does not, the day breaks the run.
- **Chart.** `volume_chart.dart` keeps showing sets per day. Add volume (sets × reps) as the figure next to the chart, not a second series, unless the existing chart widget can take a second value without a rewrite. Prefer a labelled total over a new chart type.
- **Share.** `shareSummary` already captures the widget tree (`lib/features/workout_report/presentation/share_summary.dart`). Put the new figures on the widget inside the `RepaintBoundary` so the PNG includes them. No server render. Share stays disabled when `isEmpty`.
- **Empty.** `WorkoutReport.isEmpty` stays. The screen already has an empty path; it must remain the only content when there are no logs, including the new sections (no zeros that look like a real week).
- **Truncation.** One query change is allowed, and it is required. `logsInRange` today orders `completedAt` ascending and `limit`s 2000, so a hit cap would be the oldest 2000 and the newest days — the ones the streak uses — would be missing. Change that query to:

```text
where memberId == uid
where completedAt >= range.start
where completedAt < range.end
orderBy completedAt descending
limit 2000
```

Sort the page ascending in Dart before `WorkoutReport.from`. `firestore.indexes.json` already has `memberId ASC, completedAt DESC`, which is the composite this direction needs. The file does not contain an ascending `completedAt` composite. Do not call this phase index-free, and do not add an ascending index. When `docs.length == 2000`, the screen says "Earlier days in this range were left out. Figures use the latest 2000 logs." It must not say "the first 2000" or imply the requested range is complete. Consistency, per-plan rates, and the chart then use only the returned logs: the consistency denominator is the number of distinct local days spanned by those logs, not the full requested range. Week and month at the stated volume do not hit the cap, so their denominator stays the selected range.

**Files.** `lib/features/workout_report/domain/workout_report.dart`, `lib/features/workout_report/data/report_repository.dart` (the order and the cap caption flag only), `lib/features/workout_report/presentation/report_screen.dart`, `volume_chart.dart` only if the total needs a label hook, `test/workout_report_test.dart`, `test/report_screen_test.dart`, `test/member_journey_test.dart` if it asserts the old streak.

A per-plan index `memberId + assignedPlanId + completedAt` already exists and is not required for this screen, because the screen does not issue a per-plan query.

**Rules / indexes.** No new index. The descending query uses the committed `memberId + completedAt DESC` composite.

**Acceptance.**

- Unit: `completion rate is completed over everything logged` still passes. New tests: two plans in one range produce two rates; volume is sets × reps; a missing `repsDone` adds 0 and does not throw; skips group by reason with a blank bucket; consistency is active days over range length; a day with only skips does not extend `_currentStreak` or `_longestStreak`; a day with a skip and a completion does. Update the inverted streak test in place so the old assertion cannot linger.
- Widget: `test/report_screen_test.dart` pumps a report that includes a per-plan row, a volume total, and a skip reason, and finds them. Empty report does not find the share affordance.
- Device: complete one exercise (8 reps × the sets tapped) and skip the next with `Equipment was busy`. Open week report. Volume matches, the skip is grouped, the streak includes the completion day only. Share sheet image shows those figures.

**Stays green.** Phase 2 snapshot tests and the rules training suite. Booking and auth tests. `logsInRange` remains one query, now descending (assert in review, not with a new emulator test).

**Risk.** Low. The streak change will make some members' streaks shorter the day this ships. That is the correction, not a regression. Severity: low. Mention it in the release note. Do not add a "legacy streak" toggle.

**Rollback.** Revert the Dart report code. Logs are unchanged, so the old maths works on the new fields (it ignores `repsDone`).

---

### Phase 4 — Events (module 04)

**Goal.** Give each event an end, a reminder offset, an RSVP lock after it starts, a lapsed block that is already partly there, and a push when an event with RSVPs is edited.

**In scope.** Data and rules. Client reads stay in `EventRepository`. The daily class reminder in `dailyReminders` stays at 07:00.

**Out of scope.** Booking. Notification topics and the in-app read state (Phase 6). Admin RSVP list UI (Phase 7) — this phase only writes the data that list will read. Phone auth.

#### Data

`events/{id}` gains:

| Field | Type | Rule |
|---|---|---|
| `endsAt` | timestamp | Required on new writes. If the admin leaves it blank, `saveEvent` stores `startsAt + 2 hours`. |
| `reminderMinutesBefore` | int | Default 1440 (24 hours). Clamped 15…10080 (15 minutes to 7 days). |

Existing events have no `endsAt`. A one-shot backfill in `functions/src/scheduled.ts` is the wrong place (it would run forever). `Event.fromFirestore` treats a missing `endsAt` as null. The lock treats a null `endsAt` as a point event (`startsAt` only). The admin screen, on next save, writes `endsAt`. Do not rename `startsAt`.

`EventRepository.upcoming` today is one cursor page: `deletedAt` is null, `startsAt >= now`, `orderBy startsAt`, `paginate` with `startAfter`. A second query on `endsAt` cannot share that cursor. Firestore requires the inequality field to be the first `orderBy`, so the `endsAt` query is ordered by `endsAt`, and `Page.lastDocument` from one query is not a cursor for the other. Load-more would skip or repeat, and an in-progress event (`startsAt < now`, `endsAt >= now`) exists only on the second query.

At this gym's scale, do not paginate either query. Replace `upcoming`'s cursor page with two capped reads, merged in memory:

```text
notDeleted(events).where('startsAt' >= now).orderBy('startsAt').limit(50)
notDeleted(events).where('endsAt' >= now).orderBy('endsAt').limit(50)
```

Drop any doc whose `deletedAt` is non-null (the `isNull` filter already does this; do it again after the merge so a rules change cannot leak one). De-duplicate by id. Sort by `startsAt` ascending. Return `List<Event>`, not `Page`. `UpcomingEventsController.loadMore` becomes a no-op and `hasMore` is false for this phase. The cap of 50 is the whole list, not a silent page: if either query returns 50, the screen says "Showing the first 50. Ask the desk if an event is missing." That replaces the cursor until some later backfill, which this phase does not do, makes a single query possible. The index to add is `deletedAt ASC, endsAt ASC` for the second read. The existing `deletedAt + startsAt` index covers the first.

RSVP lock: the member cannot create or delete an RSVP when `request.time >= startsAt`. The client check uses the same comparison so the button disables before the round trip. "After start" is `startsAt`, not `endsAt`: once it has begun, the list is closed even if the event runs until `endsAt`. In-progress events still appear in the list while `endsAt >= now` so members can read them; the button says the list is closed.

Lapsed block: already in `RsvpController.toggle` and in the RSVP create/delete rule via `isActiveMember`. This phase adds a rules test if one is missing, and does not add a second mechanism. Do not sign the member out.

Reminder: `remindEventRsvps` inside `dailyReminders` (every day 07:00, window `now…now+24h`) cannot honour a short offset. Add `eventReminders` on a 15-minute schedule, `Asia/Kolkata`, in `functions/src/scheduled.ts`. The poll interval is not the eligibility window. A late run, a retry, or a cron that misses a 15-minute slice must still send on the next tick.

Query events with `startsAt` in `(now, now + 7 days]`. Skip a document when `deletedAt` is non-null. Do not add `.where('deletedAt', '==', null)` on this query: a missing `deletedAt` is not a deletion (`BaseFields` reads it as null), and an equality filter would hide those events. Then, for each RSVP of a remaining event:

```text
remindAt = startsAt - reminderMinutesBefore
send only when now >= remindAt AND now < startsAt
```

Claim the send in a transaction before any push. Read the RSVP inside the transaction. If `reminderSentAt` is already set, this invocation lost and must not push. Otherwise write `reminderSentAt` to the server timestamp and commit. Push only after that commit, and only if this invocation wrote the stamp. Two overlapping runs cannot both see a null stamp and both send. Stamp even when the later push is suppressed because `notificationsEnabled` is false (event reminders are non-essential). A later poll must not surprise-send. Rules deny client updates of RSVPs, so the stamp is Admin SDK only.

Delete `remindEventRsvps` from `dailyReminders` in this same PR. There is no second guard and no "leave the 07:00 loop" path. `remindClassBookings` and `warnExpiringMemberships` stay in the 07:00 function.

Edit push: `onDocumentUpdated` on `events/{eventId}` in a new `functions/src/events.ts` exported from `index.ts`. If `title`, `description`, `startsAt`, `endsAt`, `venue`, or `imageUrl` changed, and at least one RSVP exists, push each RSVP member. Copy includes the title and that the details changed. This push is essential: it must be sent even when `notificationsEnabled` is false. This phase is the owner of the `pushToMember` options argument. Add it in `functions/src/shared.ts` with default `essential: false`, so lapse, class reminders, and inactivity keep honouring the toggle until a later phase passes `true`. The edit push passes `essential: true`. Booking confirmation is not this phase's caller. PR 5 does not edit the signature again.

Client reads and the RSVP toggle stay in `EventRepository.rsvp` / `cancelRsvp` / `upcoming` / `watchMyRsvps`. The detail screen (`event_detail_screen.dart`) learns `endsAt` and the lock. Admin `saveEvent` writes the new fields. Admin list of RSVPs is Phase 7.

**Rules.** Replace the `event_rsvps` match. A bare `get(/events/$(eventId))` will not deploy. Use the same full path helper as `memberPath` and `assignedPlanPath`. The time check is on the member branches only. Staff delete stays the existing staff clause, with no time check. Do not AND the time check onto `isStaff()`. Member update stays false, so `reminderSentAt` is function-only.

```text
function eventPath(eventId) {
  return /databases/$(database)/documents/events/$(eventId);
}

match /event_rsvps/{id} {
  allow read: if isStaff() || isSelf(resource.data.memberId);

  allow create: if isSelf(incoming().memberId)
                && isActiveMember(request.auth.uid)
                && get(eventPath(incoming().eventId)).data.startsAt > request.time;

  allow delete: if isStaff()
                || (isSelf(resource.data.memberId)
                    && isActiveMember(request.auth.uid)
                    && get(eventPath(resource.data.eventId)).data.startsAt > request.time);

  allow update: if false;
}
```

**Indexes.** Existing `events` index is `deletedAt + startsAt`. Add `deletedAt ASC, endsAt ASC` for the second upcoming query. RSVP query by `eventId` is already indexed.

**Acceptance.**

- Unit: `test/event_test.dart` — id stability tests stay; add a pure `rsvpWindowOpen(startsAt, now)` (put it next to the model or in the controller's library, not in the widget) that is false at and after `startsAt`. Parse test: missing `endsAt` reads as null and the UI formatter treats it as a point event; `reminderMinutesBefore` defaults to 1440.
- Rules: `rules-tests/content.test.js` — active member RSVP succeeds before start and fails at/after start; member delete fails at/after start; staff delete of that same RSVP still succeeds with no time check; lapsed member fails before start; member cannot update `reminderSentAt`.
- Device: create an event starting in 20 minutes with `reminderMinutesBefore` 15. RSVP. Confirm a reminder still arrives if the 15-minute job runs late (the window is "due and not yet started", not a 15-minute slice). Confirm the button locks once `startsAt` passes (set the device clock, or use an event whose start is one minute ahead and wait). Edit the title from the dashboard. The RSVP'd account receives a push. A lapsed account does not get to RSVP and is not signed out. An in-progress event (`startsAt` past, `endsAt` ahead) is on the list and the RSVP control is closed. Load-more is absent.

**Stays green.** Phase 1 lapse tests, Phase 2 plan transaction, Phase 3 report tests, booking tests, the 07:00 class reminder path (code review: `remindClassBookings` still called from `dailyReminders`).

**Risk.** Medium: two reminder implementations double-send. Severity: medium (members get two pushes). Mitigation: delete the event loop from `dailyReminders` in the same PR as `eventReminders`, and stamp `reminderSentAt`. Risk: a bad backfill is avoided by not running one. Severity if someone adds a migration that rewrites `startsAt`: high. Reviewers reject any write to `startsAt` that is not an admin edit.

**Rollback.** Redeploy the previous functions and rules. New fields are ignored by the old client. `reminderSentAt` on RSVPs is harmless. Restore the 07:00 event loop if the 15-minute job is removed.

---

### Phase 5 — Booking authority move (module 05)

**Goal.** The client stops deciding capacity. A callable transaction books, cancels, promotes, and renumbers; admin session-cancel and remove-member use that same promotion path; the class definition shows thumbnail and instructor; a member can report a broken video.

**This is the riskiest phase.** The current client transaction in `BookingRepository.book` / `cancel` and `BookingDecision` is the live capacity algorithm. `onBookingCancelled` promotes the head of the waitlist but does not renumber the queue, and nothing sends a confirmation when the booking is first created.

#### Target transaction

Shared module `functions/src/booking_decision.ts` (pure) plus `functions/src/bookings.ts` (IO). Port the rules already encoded in `lib/features/group_classes/domain/booking_decision.dart`:

- Room left (`bookedCount < capacity`): status `booked`, position 0, `bookedCount + 1`.
- Otherwise: status `waitlisted`, position `waitlistCount + 1`, `waitlistCount + 1`.
- Member cancel of a `booked` row does not itself decrement `bookedCount`. Promotion either hands the place on (count unchanged) or, if nobody is waiting, decrements it. The comment in `BookingDecision.cancel` is the spec. Keep it true inside the function so the function is not fighting a trigger.
- Member cancel of a `waitlisted` row decrements `waitlistCount` and renumbers.

`onBookingCancelled` today races the client: the client sets status to `cancelled`, the trigger promotes. After the callable owns the write, promotion happens inside the same transaction as the cancel, and the trigger must not also promote. Gate the trigger with a field `promotionHandled: true` written by the callable. The trigger returns immediately when that field is set. While the flag (below) is off, the old client does not set `promotionHandled`, so the trigger still promotes. That is the coexistence rule.

Waitlist renumber, inside the transaction, after a promotion or a waitlist leave: read remaining `status == waitlisted` for the session ordered by `position`, rewrite `position` to 1..n. Cap 50. If the query would exceed 50, fail the callable with `failed-precondition` and write nothing.

Idempotency: booking id stays `Booking.idFor` (`${sessionId}_${memberId}`). `bookSession` takes the member id from `request.auth.uid` only. A `memberId` field on the payload is ignored. A second book of an active row (`booked` or `waitlisted`) returns `already-exists` and does not push.

A `cancelled` row is not restored to its previous status. Restoring `booked` on a session that has since filled would oversell, and the member rules cannot reopen the row anyway: `transaction.set` on an existing booking is an update, and a member update is only `onlyCancelled`. The callable (Admin SDK) writes the same room-left versus waitlist decision as a brand-new book onto that id: new `status`, new `position`, and the matching counter deltas. The old status is discarded.

Pushes run only after `runTransaction` returns, the same way `onBookingCancelled` pushes only after its transaction. A push inside the transaction callback runs again on every retry. Do not send `booking_confirmed` or `booking_promoted` when the outcome is `already-exists`. Do not send them for a waitlist join.

Session document gains `status`: `scheduled` (default when the field is missing) or `cancelled`. `ClassSession` parses a missing `status` as `scheduled`. Also `classTitle` is already read by the reminder (`session.data().classTitle`) but `saveClassSession` does not write it. Write `classTitle` from the parent `group_classes` title when the session is created, so pushes stop saying "your class" when the title was never stored. Do not require a backfill; the push already falls back.

#### Callables

All in `functions/src/bookings.ts`, exported from `functions/src/index.ts`. Same default region as `sendAnnouncement`. `bookSession` and `cancelBooking` call `requireSignedIn` and then `assertMemberCanBook`. `cancelSession` and `removeMemberFromSession` call `assertBookingStaff` and do not apply the lapse predicate to the staff caller. `removeMemberFromSession` may remove a lapsed member.

`assertMemberCanBook` is the only lapse predicate these callables use. It is stricter than a status check and stricter than `isActiveMember` (which treats a missing member document as active so first sign-in can proceed). A booking requires the document:

```text
member document exists
AND membershipStatus == "active"
AND (expiryDate is null OR expiryDate.toMillis() > Date.now())
```

`suspended`, `lapsed`, a missing document, and an `active` document whose `expiryDate` is already past are all `permission-denied` with the string in `AppConstants.lapsedActionMessage`. Checking `membershipStatus == "lapsed"` alone is wrong: `lapseExpiredMemberships` only flips status at 00:30 Asia/Kolkata, and a direct `httpsCallable` skips `BookingController`. The client still checks `AuthSession.isLapsed` first so the message does not wait on a round trip.

`assertBookingStaff(role)` throws `permission-denied` unless `role` is `trainer` or `admin`. It is a pure function in `functions/src/booking_decision.ts` so a test can call it without Firebase. `cancelSession` and `removeMemberFromSession` call it before any read. `requireRole` stays the runtime check; this function is what the unit test sees.

| Callable | Caller | Effect |
|---|---|---|
| `bookSession({ sessionId })` | `request.auth.uid` | Transaction above, including a rebook of a `cancelled` row as a new decision. After commit, if status is `booked` and the outcome was not `already-exists`, essential push "You're booked" with `type: booking_confirmed`, `route: /classes`, `sessionId`. No push for waitlist. |
| `cancelBooking({ sessionId })` | `request.auth.uid`, own row | Transaction: cancel, promote or release, renumber, `promotionHandled: true`. Push `booking_promoted` only after commit, and only when someone was promoted. |
| `cancelSession({ sessionId })` | trainer or admin | Set session `cancelled`. Cancel every `booked` and `waitlisted` row. Do not promote. Set both counters to 0. After commit, essential push to those members that the session was cancelled. `promotionHandled: true` on each row so the trigger does not promote into a dead session. |
| `removeMemberFromSession({ sessionId, memberId })` | trainer or admin | Same transaction as `cancelBooking` for `memberId` from the payload. The staff uid is `request.auth.uid` and is not the booking id. |

Promotion push stays "You're in!" (`type: booking_promoted`) and is essential. The promoted member does not also get `booking_confirmed`.

`pushToMember`'s `options.essential` already exists from Phase 4 (default `false`). This phase passes `essential: true` for booking confirmation, promotion, and session-cancelled. It does not edit the signature. Essential skips the `notificationsEnabled == false` return. Phase 6 will also mirror essential pushes into the in-app list; Phase 5 may ship push-only.

#### Cancelled sessions stay cancelled while the client transaction still exists

`cancelSession` is useless if the live client can book the session again. `BookingRepository.book` today only checks that the session exists, the member's row is not already active, and `bookedCount < capacity`. After `cancelSession` zeroes the counters, that transaction books the session and increments `bookedCount`. `ClassSession` does not read `status`. `watchUpcomingSessions` / `watchSessions` do not filter it. Setting `bookingCallable` back to false returns every install to that transaction. `promotionHandled` stops the trigger from promoting into the dead session. It does not stop a new book.

In the same PR that deploys `cancelSession` (PR 5a, not the later tightening PR):

1. `ClassSession` reads `status`, default `scheduled`. `BookingRepository.book` and `cancel`'s client transaction throw `RepositoryFailure` (`failed-precondition`, "That class was cancelled.") when `status == cancelled`, before any write. Missing `status` stays bookable.
2. `watchSessions` and `watchUpcomingSessions` drop `status == cancelled` in memory after the snapshot. Do not add a Firestore `where` on `status`. Documents written before the field existed must stay on the timetable.
3. Rules, deployed with the function, so binaries that never learned `status` still cannot rebook. Add the helper next to `memberPath`:

```text
function sessionPath(sessionId) {
  return /databases/$(database)/documents/class_sessions/$(sessionId);
}

function sessionNotCancelled(sessionId) {
  return get(sessionPath(sessionId)).data.get('status', 'scheduled') != 'cancelled';
}
```

Booking create gains `&& sessionNotCancelled(incoming().sessionId)`. The member's `onlyCancelled` update stays allowed, including on a cancelled session. `class_sessions` update becomes:

```text
allow update: if isStaff()
              || (isSignedIn()
                  && onlyCountersChanged()
                  && resource.data.get('status', 'scheduled') != 'cancelled');
```

`isStaff()` may still update a cancelled session in this PR. That is unchanged staff power, not the member hole. PR 5c removes client counter writes entirely, including staff. `cancelSession` itself uses the Admin SDK and is not blocked by these rules.

Flag-false is a rollback of a bad callable only after this predicate is deployed. It is not a way to put a cancelled session back on sale. A cancelled session stays unbookable from every client, old or new, because the rules deny the create and the counter update. To reopen it, staff write `status` back to `scheduled` with a counter repair done by the Admin SDK, not by flipping the flag.

#### Client flag and rollback

Firestore document `config/app`, field `bookingCallable` (bool). Rules: any signed-in user may read; only staff may write; default deny covers everything else, so this match must be explicit.

`BookingRepository` reads the flag (memory-cached for 10 seconds). Missing document, read error, or `false` means the **existing** client transaction, which now refuses `status == cancelled`. `true` means `httpsCallable`. A failed flag read must not fail toward the new path.

Rollback of a bad callable: staff set `bookingCallable` to `false`. Next book, after the cache window, uses the old transaction. The trigger still promotes those cancels because `promotionHandled` is absent. No binary rollback required. Cancelled sessions stay cancelled, as above.

After the device checks below pass on a release build with the flag true:

1. Delete `BookingRepository`'s client transaction branches. The in-memory `status == cancelled` filter on the timetable stays.
2. Replace the `class_sessions` and `bookings` matches with the blocks below. Do not write `allow update: if isStaff()` on sessions: that leaves the counter hole for a staff token. Do not write `allow update: if false` on sessions either: `saveClassSession` only `add`s today, but staff must still be able to edit non-counter fields (`instructor`, `startsAt`, `capacity`, `classTitle`, `status`) from a later screen. Counters are the fields that move only through the Admin SDK.

```text
match /class_sessions/{id} {
  function countersUntouched() {
    return !changed().hasAny(['bookedCount', 'waitlistCount'].toSet());
  }

  allow read: if isSignedIn();
  allow create, delete: if isStaff();
  allow update: if isStaff() && countersUntouched();
}

match /bookings/{id} {
  allow read: if isStaff() || isSelf(resource.data.memberId);
  allow create, update, delete: if false;
}
```

3. Leave `onBookingCancelled` in place but it should no-op on `promotionHandled`. Keep it one release as a safety net, then a follow-up can delete it. Not in the same PR as the rule tightening, so a revert of the rules does not also remove the safety net.

Until step 2, a modified client can still book an open session directly. It cannot book a cancelled one. The phase is not accepted at step 1 of the flag. Acceptance includes the rule tightening. There is one flag section. Do not add a second one that drops the cancelled-session refusal or that describes tightening as "member create becomes false" without the matches above.

```mermaid
sequenceDiagram
  participant Member
  participant Repo as BookingRepository
  participant Fn as bookings.ts
  participant FS as Firestore
  participant FCM

  Member->>Repo: book(sessionId)
  Repo->>Repo: lapsed or offline check
  Repo->>Fn: bookSession
  Fn->>FS: txn get session and booking id
  alt session missing or cancelled
    Fn-->>Repo: not-found / failed-precondition
  else already active
    Fn-->>Repo: already-exists
  else bookedCount less than capacity
    Fn->>FS: commit booking booked, bookedCount + 1
    Fn->>FCM: after commit, booking_confirmed
    Fn-->>Repo: booked
  else full
    Fn->>FS: commit booking waitlisted, position n
    Fn-->>Repo: waitlisted
  end

  Member->>Repo: cancel(sessionId)
  Repo->>Fn: cancelBooking
  Fn->>FS: txn cancel row, promotionHandled true
  alt was booked and waitlist non-empty
    Fn->>FS: head becomes booked, position 0, renumber rest
    Fn->>FCM: after commit, booking_promoted
  else was booked and waitlist empty
    Fn->>FS: bookedCount - 1
  else was waitlisted
    Fn->>FS: waitlistCount - 1, renumber
  end
  Fn-->>Repo: ok

  participant Staff
  Staff->>Fn: cancelSession
  Fn->>FS: session cancelled, all active rows cancelled, counters 0
  Fn->>FCM: after commit, session_cancelled
  Note over Fn,FS: no promotion

  Staff->>Fn: removeMemberFromSession
  Fn->>FS: same transaction as cancelBooking
```

#### Thumbnail, instructor, broken video

`GroupClass` already has `thumbnailUrl`. `GroupClassDialog` does not edit it, and does not edit an instructor. `ClassSession.instructor` is per session and stays. Add `instructor` on `group_classes` as the default shown on the class definition (`classes_screen.dart` and `class_detail_screen.dart`). Session instructor still overrides it on the timetable row when non-empty. `saveGroupClass` already writes `thumbnailUrl`; the dialog must set it via the existing `ImageField` / `StorageService.uploadContentImage`. Storage path `classes/{classId}/…` is denied by the catch-all in `storage.rules` today. Add the rule in this phase (do not wait for Phase 8) or the new upload fails:

```text
match /classes/{allPaths=**} {
  allow read: if isSignedIn();
  allow write: if isStaff() && isImageUnder(10);
}
```

Broken-video report: collection `video_reports`, created only from `ClassDetailScreen` / `VideoPlayerView` via `GroupClassRepository.reportBrokenVideo`. Fields: `classId`, `memberId`, `videoId`, `provider`, `createdAt`, base fields. One report per member per class, id `${classId}_${memberId}`. The repository reads first and returns success if the doc exists, because create-only cannot overwrite. This is not a booking write and does not go through the callable. The catch-all denies a collection with no match, so the match ships in the same PR as the repository (PR 5b), with a rules test. Do not copy the announcements match.

```text
match /video_reports/{id} {
  allow read: if isStaff()
              || (isSignedIn() && resource.data.memberId == request.auth.uid);
  allow create: if isSignedIn()
                && isSelf(incoming().memberId)
                && incoming().classId is string
                && incoming().classId.size() > 0
                && incoming().videoId is string
                && id == incoming().classId + '_' + request.auth.uid;
  allow update, delete: if false;
}
```

A member cannot file a report as someone else: the document id is bound to `request.auth.uid`, and `memberId` must be that uid.

**Files.**

- `functions/src/booking_decision.ts` (decision plus `assertMemberCanBook`'s pure inputs and `assertBookingStaff`), `functions/src/bookings.ts`, `functions/src/index.ts`, `functions/test/booking_decision.test.js`. Do not edit `pushToMember`'s signature; Phase 4 owns it.
- `lib/features/group_classes/data/booking_repository.dart` — flag, cancelled-session refusal, timetable filter, then callable.
- `lib/features/group_classes/domain/booking_decision.dart` — kept until the client transaction is deleted; tests stay the contract the TS port must match.
- `lib/features/group_classes/presentation/classes_controller.dart` — still the lapsed check; `book` returns the callable's status.
- `lib/core/models/group_class.dart`, `lib/core/models/class_session.dart` — `instructor` on the class, `status` on the session.
- `lib/admin/presentation/group_class_dialog.dart`, `admin_classes_screen.dart`, `lib/admin/data/admin_repository.dart` — thumbnail, default instructor, and the two staff callables. The roster buttons that call them can be minimal here (one session tile action) so the path exists; Phase 7 finishes the roster UI if this PR is splitting. Prefer the actions in this phase so the callable is not dead code.
- `lib/features/group_classes/presentation/class_detail_screen.dart`, `video_player_view.dart` — report action.
- `lib/features/group_classes/data/group_class_repository.dart` — `reportBrokenVideo`.
- `firestore.rules` (cancelled-session predicate in PR 5a; `video_reports` in PR 5b; full booking lockdown in PR 5c), `storage.rules`, `firestore.indexes.json` only if the waitlist query needs a new index (the existing `sessionId + status + position` index matches the renumber query).
- `rules-tests/bookings.test.js` — PR 5a adds: member create on a `status == cancelled` session fails; member counter update on that session fails; member create on a session with no `status` still succeeds; member `onlyCancelled` on their own row still succeeds. PR 5b adds the `video_reports` cases. PR 5c changes the suite so member create, member update, and staff client counter update fail, and a staff update that changes `instructor` but not the counters still succeeds.

**Acceptance.**

- Unit (TS): `functions` test script runs the same cases as `test/booking_test.dart`: room left confirms, last place confirms, next is waitlisted at position 1, cancel of booked moves no counter by itself, cancel of waitlisted frees a queue slot, renumber closes gaps (1,2,4 becomes 1,2,3). A `cancelled` booking id is decided again from current counters, not restored to `booked`. `assertBookingStaff('member')` and `assertBookingStaff(undefined)` throw; `trainer` and `admin` do not. `assertMemberCanBook` rejects missing, `lapsed`, `suspended`, and `active` with `expiryDate` in the past; it allows `active` with a null or future `expiryDate`. `npm run build` green.
- Unit (Dart): `test/booking_test.dart` stays green while the client path exists. Add a case that `BookingDecision` is not asked to book when the session status is `cancelled` (the repository returns before the decision).
- Rules: as split across PR 5a, 5b, and 5c above. The `video_reports` tests land in PR 5b, not in a later phase.
- Device, flag false: book and cancel behave as today on a `scheduled` session, including promotion push. Device, flag true, on a session with capacity 1: member A books, member B waitlists at position 1, member C waitlists at position 2, A cancels, B becomes booked, C is position 1, B gets one promotion push after the commit, A does not get a confirmation on cancel, B does not get a second confirmation. A second tap by A while booked returns already-exists and does not push. Staff cancel of another session pushes the booked member once and does not promote. With the flag then set false, that cancelled session is absent from the timetable and a book attempt fails, on this build and on a build that does not know `status` (rules). Staff remove of a booked member promotes the head. Airplane mode: book shows a failure and the counter does not change. A member whose `expiryDate` is past but whose `membershipStatus` is still `active` is rejected by the callable and stays signed in. Thumbnail and instructor visible on the class. Broken-video tap writes one `video_reports` doc and a second tap does not write another. A member token cannot create `video_reports/{otherClass}_{otherUid}`.

**Stays green.** Phases 1–4 tests. `onBookingCancelled` still promotes a cancellation that does not set `promotionHandled`. Plan recording and event RSVP are untouched.

**Risk.** High. Double promotion (client decrement plus trigger plus callable) oversells or zeroes `bookedCount`. Severity: high. Mitigation: callable sets `promotionHandled` and does not decrement `bookedCount` when it promotes; trigger no-ops when the flag is set; flag defaults false; tightening is a separate PR after the device check. Risk: `cancelSession` zeroes the counters and the old client books the session again. Severity: critical. Mitigation: the cancelled-session rules and the client filter ship in the same PR as the callable, before any tester is told to cancel a session. Risk: rules tightened before the store build contains the callable client. Severity: high (members cannot book an open session). Mitigation: tightening PR merges only after a release build with the flag true has passed the device script. Rollback of that PR is revert rules; the callable stays. Risk: a push inside the transaction double-sends. Severity: medium. Mitigation: push after commit only.

**Rollback.** Flag to false at any time before the tightening PR. That restores the client transaction for open sessions. It does not make a cancelled session bookable. After tightening, rollback is revert that PR (restore member booking rules and the client transaction, and keep the cancelled-session predicate). Do not restore by weakening the catch-all.

---

### Phase 6 — Notifications (module 06)

**Goal.** Add an all-members topic, batched segment sends, an in-app list for system pushes, read state, and a toggle that blocks non-essential pushes without blocking booking confirmations.

**In scope.** Tokens that already exist (`MessagingService.registerToken` / `unregisterToken` / `onTokenRefresh`, prune inside `pushToTokens`). Audiences that Phase 4 and Phase 5 made real (RSVPs, bookings).

**Out of scope.** Replacing `fcmTokens` with a map or a subcollection. Phone auth. A second push vendor.

#### Behaviour

Topic name: `members-all`. `MessagingService.registerToken` subscribes after a successful token write. `unregisterToken` unsubscribes. A lapsed member stays subscribed; the lapse push itself is essential and is token-based, and marketing-style "all" sends are a product choice. Decision: audience `all` means every non-deleted member document's devices via the topic, including lapsed. Audience `active` is the segment that excludes lapsed. Do not try to unsubscribe lapsed devices inside the daily lapse job in this phase (token list is on the device; the server would have to manage topic membership per token). Topic membership follows sign-in, not membership status.

`sendAnnouncement` today loops `pushToMember` and refuses topics because a topic send cannot prune stale tokens (the comment in `functions/src/announcements.ts` is right). Keep that property for segments:

| Audience | Transport |
|---|---|
| `all` | Topic `members-all`, one send. Does not prune. Stale tokens are pruned later by any token send (`pushToTokens`). |
| `active` | Members with `membershipStatus == active` and `deletedAt == null`. |
| `lapsed` | `membershipStatus == lapsed` and `deletedAt == null`. A soft-deleted lapsed document is not a recipient. |
| `session` | `bookings` where `sessionId` and `status == booked`. Requires `sessionId`. |
| `event` | `event_rsvps` where `eventId`. Requires `eventId`. |
| `manual` | Caller-supplied uid list, cap 200. |

Segment transport: resolve member ids, read `fcmTokens`, build a list of `{ token, memberId }`, chunk **500 tokens**, `sendEachForMulticast`, map stale errors back to `FieldValue.arrayRemove` per member. Do not call `pushToMember` once per member for a broadcast (that is N document reads plus N multicasts). Honour `notificationsEnabled` unless the send is marked essential. Announcement broadcasts are not essential.

`sendAnnouncement` today always writes the `announcements` mirror first. Stop that for every audience except `all`. `announcements` is readable by any signed-in user. A session, lapsed, active, or manual body written there is published to every member, and `AnnouncementsScreen` would show both the mirror and the personal row. For `all`, keep the one mirror document and send to topic `members-all`. For every other audience, write `notifications` only. Do not write `announcements`.

The `lapsed` query is:

```text
members.where('deletedAt', '==', null).where('membershipStatus', '==', 'lapsed')
```

`membersFor` already queries `deletedAt == null` together with a membership filter for the `members` audience. `firestore.indexes.json` has no composite for that pair. Add it in this phase so an index deploy from the file still contains the index the query needs:

```json
{
  "collectionGroup": "members",
  "queryScope": "COLLECTION",
  "fields": [
    { "fieldPath": "deletedAt", "order": "ASCENDING" },
    { "fieldPath": "membershipStatus", "order": "ASCENDING" }
  ]
}
```

Do not deploy indexes with a flag that deletes console indexes missing from this file until those console indexes have been copied in. The new composite has to be in the file either way. Live member documents from `onMemberCreate` store `deletedAt: null`, so the equality matches them. A document that is missing `deletedAt` entirely is not selected; that is acceptable because current writes always set the field.

In-app list. `announcements` stays the world-readable broadcast mirror and nothing else. Do not put "you are booked" there. New collection:

```text
notifications/{id}
  memberId, title, body, type, route, essential: bool,
  readAt: timestamp|null, createdAt, sourceId: string|null
```

`pushToMember` writes this document even when the toggle suppresses the push, and even when the member has zero tokens, so the list matches what the system decided to tell them. Topic sends cannot write one document per member without a fan-out. For audience `all`, the `announcements` mirror remains the only in-app copy. For every other audience, and for every `pushToMember` caller, write a `notifications` doc per member. The inbox row needs a `type` and a `route`. Do not infer either from the notification title.

`lapseExpiredMemberships` is the one scheduled caller that passes `essential: true`. Today it calls `pushToMember` with a title and body and no data, so the default `essential: false` would keep honouring the toggle and Decision 11 would be false. Change that call to:

```text
pushToMember(memberId, notification, { route: "/renew", type: "membership_lapsed" }, { essential: true })
```

Class reminders, event reminders, expiry warnings, and inactivity stay on the default (`essential` omitted or false). Expiry warnings and inactivity currently send no `type`. Add one so the inbox row can route, without making them essential:

- expiry warning: `type: membership_expiry`, `route: /profile`
- inactivity: `type: inactivity`, `route: /plan`

Class and event reminders already send `type` and `route`. Leave those payloads, and leave them non-essential.

Client: `AnnouncementRepository` grows a `watchMine(memberId)` on `notifications` ordered by `createdAt` desc, limit 50, paginated. `AnnouncementsScreen` shows announcements and these rows. Unread means `readAt == null`. Tapping sets `readAt` through the repository (member update allowed only for `readAt` and `updatedAt`). `MemberShell` shows an unread count. `NotificationHandler._openFor` still routes on payload; it also marks read when `notificationId` is in the data payload. Add `notificationId` to the FCM data in `pushToMember`.

Toggle: `Member.notificationsEnabled` and `ProfileScreen._NotificationsToggleTile` already persist via `MemberRepository.setNotificationsEnabled`. `pushToMember` already returns 0 when the flag is false. This phase must not regress that, and must not apply it when `essential` is true. Essential set, locked:

- booking confirmed, booking promoted, session cancelled (Phase 5)
- event edited (Phase 4)
- membership lapsed (`lapseExpiredMemberships`)

Non-essential: announcement segments, class reminder, event reminder, inactivity nudge, expiry warning.

The profile subtitle should say booking and membership alerts still arrive. One string change on `profile_screen.dart`. No change to the phone field.

Admin: `AdminAnnouncementsScreen` audience control gains the new segments and the id pickers (session, event, member multi-select). `AdminRepository.sendAnnouncement` passes the new arguments. Old audiences `members` and `trainers` remain accepted by the callable so existing clients do not break. `members` maps to `active`.

**Rules.**

```text
match /notifications/{id} {
  allow read: if isStaff() || isSelf(resource.data.memberId);
  allow create, delete: if false;
  allow update: if isSelf(resource.data.memberId)
                && changed().hasOnly(['readAt', 'updatedAt']);
}
```

Writes are Admin SDK only.

**Indexes.** `notifications`: `memberId ASC`, `createdAt DESC`. Optional `memberId + readAt` is unnecessary if the badge counts client-side from the loaded page (cap the badge query at 50). At a few hundred members this page is enough.

**Files.** `functions/src/shared.ts` (inbox write inside `pushToMember`; do not change the `essential` default), `functions/src/announcements.ts`, `functions/src/scheduled.ts` (lapse passes `essential: true` and `type: membership_lapsed`; expiry and inactivity gain a non-essential `type` and `route`), `lib/core/services/messaging_service.dart` (topic subscribe only — do not change token array shape), `lib/features/notifications/data/announcement_repository.dart`, `lib/features/notifications/presentation/announcements_screen.dart`, `lib/features/notifications/application/notification_handler.dart`, `lib/features/shell/presentation/member_shell.dart`, `lib/admin/presentation/admin_announcements_screen.dart`, `lib/admin/data/admin_repository.dart`, `lib/core/repositories/base_repository.dart` (`Collections.notifications`), `firestore.rules`, `firestore.indexes.json` (the members `deletedAt + membershipStatus` composite, and `notifications`).

**Acceptance.**

- Unit: a pure chunker test (Dart or TS) that 500 tokens make one batch and 501 make two, and a stale token is paired back to the right member id. `test/booking_test.dart` route mapping: add `booking_confirmed` and `session_cancelled` to `NotificationHandler.routeFor` (both `/classes`) and extend the existing payload tests.
- Rules: member reads own notification, cannot read another, cannot create, can update `readAt` only, cannot change `title`.
- Device: toggle notifications off. Send an announcement to `active` — no push, a `notifications` row appears, and no new `announcements` document is created. Send audience `all` — one `announcements` document and a topic push, and no per-member `notifications` row. Book a class with the Phase 5 flag on — confirmation push still arrives and a row appears. With the toggle still off, expire a test membership (`expiryDate` in the past, then run the lapse job or set `membershipStatus` to `lapsed` and invoke the same push path) and confirm the lapse push still arrives with `type: membership_lapsed`. An expiry-warning push does not arrive while the toggle is off; its inbox row, if the job wrote one, uses `type: membership_expiry`. Mark a row read; badge drops. Confirm `fcmTokens` is still a string array after sign-in (no map).

**Stays green.** Token prune logic in `pushToTokens`. Phase 5 essential booking push. Event reminder stamp. Logout still calls `unregisterToken` before `signOut` (Phase 1). Lapse does not sign the member out.

**Risk.** Medium: topic `all` includes a tester who never got a token prune, so a dead token lingers. Severity: low at this scale. Mitigation: segment sends still prune. Risk: writing a notification document inside `pushToMember` slows the lapse job. Severity: low (hundreds of writes once a day). Mitigation: the job is already one write per member.

**Rollback.** Revert the function and the client list. `notifications` documents can remain. Topic subscription is harmless if the callable stops sending to it.

---

### Phase 7 — Admin gaps (module 08)

**Goal.** Let staff operate the Phase 2, 4, 5, and 6 contracts from the existing Flutter web dashboard, and refuse a member token on `/admin`.

**In scope.** Everything in the module 08 gap list. Staff still need the `role` custom claim. Rules stay default-deny.

**Out of scope.** A new admin frontend. Phone auth. Moving capacity logic back into `AdminRepository` (session cancel and remove-member call the Phase 5 callables). Rewriting member self-serve profile.

#### Screens and repository methods

All data access through `AdminRepository` and `AdminActionController.run`. Dialogs stay presentation-only.

| Gap | Change |
|---|---|
| Member claim rejected | `GoRouter` redirect already sends a non-staff token from `/admin` to `/`. The check is `path.startsWith('/admin')` (`lib/app/router.dart`). `'/admin-denied'.startsWith('/admin')` is true, so a route of that name redirects forever. Do not use it. Add a top-level function in `lib/app/router.dart`: `staffGate` returns `/staff-denied` when the path is exactly `/admin` or starts with `/admin/`, and the role is not staff, and returns null when `path == '/staff-denied'`. The denied screen says the dashboard is for staff and offers a button home. Do not sign them out. `UserRole.isStaff` stays trainer or admin. `AdminShell` also returns that message if it is ever built without a staff role. Rules remain the real control. |
| Logout | `AdminShell` rail trailing control calls `AuthController.signOut`. Same cache and token order as the member profile. No separate admin auth. |
| Duplicate plan | `AdminRepository.duplicatePlan` reads one `workout_plans` doc and writes a new one: title `Copy of ${title}`, new id, `createdBy` staff uid. No assignments copied. Production plans only have `exerciseRefs` until they are re-saved. If `items` is absent or empty, synthesize `items` from `exerciseRefs` and the library defaults (`sets`, `reps`, note `''`) using the same path as `snapshotExercises` / `savePlan`, then derive `exerciseRefs` from those items. A duplicate of an old plan must not drop its exercises. Button on `AdminPlansScreen`. |
| Multi-select assign | `_PickMemberDialog` becomes a multi-select over the current member page plus a load-more. Calls Phase 2 `assignPlan(memberIds:)`. Cap 100, show the cap. One snapshot for the whole batch. |
| Muscle-group manager | Collection `muscle_groups/{id}`: `name`, `sortOrder`, `deletedAt`, base fields. Staff write, signed-in read. `Exercise.muscleGroup` stays a string so existing exercises do not move. The exercise dialog's free-text field becomes a dropdown fed by this collection, with the current string kept if it is not in the list. A section on `AdminExercisesScreen` creates, renames, and soft-deletes groups. Renaming a group does not rewrite exercises (the string would change meaning). Deleting a group does not delete exercises. |
| Soft-delete and restore | `deleteExercise` and `deletePlan` already set `deletedAt`. Add the same for events, group classes, and muscle groups where missing. Restore sets `deletedAt` to null and clears `deletedBy`. Lists gain a "Deleted" filter whose query is `deletedAt > Timestamp(0)` ordered by `deletedAt`, page size 50. Restored docs reappear in `notDeleted` lists. Do not hard-delete. |
| Audit stamps | `BaseFields` gains `updatedBy` and `deletedBy` (nullable strings). `onUpdate({String? by})` writes `updatedAt` always and writes `updatedBy` only when `by` is non-null and non-empty. It must not write `updatedBy: null`. A null key still counts as changed when the stored document lacks the field, and the first profile save, book, or cancel would return permission-denied. Member call sites keep calling `onUpdate()` with no `by`: `MemberRepository.updateProfile`, `toProfileUpdate`, `BookingRepository` (until PR 5c), RSVP create, and `MessagingService` token writes. `AssignedPlan.advanceUpdate` stays exactly `currentIndex`, `status`, `updatedAt`. Do not put `updatedBy` in it. `onDelete({String? by})` may always write `deletedBy` because only staff exercise and plan deletes use it today. Staff repository methods pass the signed-in uid. Add both keys to `touchesProtected`. Old documents read as null. No backfill. Functions `onUpdate()` accepts an optional uid for the paths that already know the caller (`setUserRole`). Do not block the phase on stamping every scheduled job. |
| Event RSVP list | On `AdminEventsScreen`, selecting an event queries `event_rsvps` where `eventId == id`, page 50, and resolves member names with `members/{memberId}` gets. Index `eventId + memberId` already exists. Read-only. Staff remove uses the existing rule that staff may delete an RSVP. |
| Session cancel and remove member | `AdminClassesScreen` session tile: Cancel session, and per booking row Remove. Both call Phase 5 callables via `AdminRepository`. The repository must not write `bookedCount` or `waitlistCount`. `sessionBookings` already lists the roster. |
| Member detail | New route `/admin/members/:uid` under the admin `ShellRoute`. Shows the member fields staff already see, membership controls already on the row, assigned plans (`assigned_plans` where `memberId`, existing index), and a report built by reusing `WorkoutReport.from` on logs from `AdminRepository.memberHistory` (already a completion-log query). Do not create a second report implementation. Link from `_MemberRow`. |

`updatedBy` / `deletedBy` on the client model: `BaseFields.fromMap` reads them. Member `toProfileUpdate` does not send them.

**Rules.** `muscle_groups` staff write, signed-in read. `touchesProtected` extended. No relaxation of booking rules (Phase 5 owns those). `config/app` unchanged.

**Indexes.** `muscle_groups` single-field `name` is automatic. Deleted-items queries are single-field on `deletedAt`. No new composite unless a combined filter fails in review; if it does, add the composite the error names, do not guess a pile of indexes.

**Files.** `lib/admin/presentation/admin_shell.dart`, `admin_members_screen.dart`, `admin_plans_screen.dart`, `admin_exercises_screen.dart`, `admin_events_screen.dart`, `admin_classes_screen.dart`, `lib/admin/data/admin_repository.dart`, `lib/admin/application/admin_controllers.dart`, `lib/core/models/base_fields.dart`, `lib/app/router.dart`, `firestore.rules`, `rules-tests/members.test.js` (member cannot write `updatedBy`), `rules-tests/content.test.js` or a new `rules-tests/admin.test.js` for `muscle_groups`.

**Acceptance.**

- Unit: `duplicatePlan` on a plan that has `items` copies them and changes the title. `duplicatePlan` on a plan that has only `exerciseRefs` still emits one item per ref, with library default sets and reps, and does not emit an empty `items` array. `snapshotExercises` of that copy matches. `BaseFields.onUpdate()` with no `by` does not contain `updatedBy`. `onUpdate(by: uid)` does. `advanceUpdate` keys are still only `currentIndex`, `status`, `updatedAt`. `BaseFields.onDelete` includes `deletedBy` and `deletedAt`. `staffGate` tests, not optional: a member path `/admin/members` returns `/staff-denied`; `/staff-denied` returns null; a trainer path `/admin/members` returns null; `'/staff-denied'.startsWith('/admin')` is irrelevant because `staffGate` does not use that prefix.
- Rules: member token cannot write `muscle_groups`; cannot set `updatedBy` on their own member doc; a member profile update without `updatedBy` still succeeds; a member progress update of `currentIndex` / `status` / `updatedAt` still succeeds; a member progress update that includes `updatedBy` fails. Staff can write `updatedBy`. Member token still cannot write `workout_plans`.
- Device (Chrome, Flutter web, staff claim): logout returns to sign-in and a second account does not see the first account's member list cached (Phase 1 cache clear runs on web only for providers and image cache — Firestore web persistence is not the mobile `clearPersistence` path; confirm the member list reloads). Duplicate a plan that has never had `items`, confirm the copy lists the same exercises. Assign it to two members, see two `assigned_plans` and two cards on each member's home. If that member already has 20 active plans, Home shows "Showing 20 active plans." Soft-delete an exercise, find it under Deleted, restore it, see it in the library. Cancel a session and confirm the member's booking is `cancelled` and `bookedCount` is 0 without the dashboard writing the counter (watch the callable log). Open a member with a plan and see the Phase 3 figures. Sign in as a member, navigate to `/admin/members`, land on `/staff-denied`, still signed in, member shell reachable. Sign in as a trainer and confirm `/admin/members` still opens the shell.

**Stays green.** Phases 1–6. `assignPlan` snapshot tests. Booking callable tests. Member protected-field tests (`expiryDate` still rejected).

**Risk.** Medium: the denied-screen change accidentally blocks trainers. Severity: high if trainers cannot work. Mitigation: the condition stays `role.isStaff`, which is true for `trainer` and `admin` (`UserRole.isStaff`). Test with a trainer claim, not only admin. Risk: member detail issues one query per plan plus logs and blows the 2000 cap. Severity: low. The history query is already paged.

**Rollback.** Revert the admin PR. New `muscle_groups` docs and `updatedBy` fields are inert to the old client.

---

### Phase 8 — Cross-cutting hardening

**Goal.** Add the offline banner, fail closed on authoritative writes, Crashlytics non-fatals, the ten analytics events, image caching, IST schedule display, and confirm the classes storage rule — without changing phase feature behaviour.

**In scope.** The cross-cutting gap list. `storage.rules` `classes/` is added in Phase 5 because uploads need it; this phase only checks it is present and covered by `rules-tests`. If Phase 5 slipped, add it here.

**Out of scope.** New product behaviour. Changing streak maths, booking rules, or phone auth. Collection renames. Turning Firestore persistence off globally (offline reads of history should keep working).

#### Offline and fail-closed

Add `connectivity_plus` (one dependency). A banner on `MemberShell` and `AdminShell` when the interface is down: "You are offline. Saved pages are still readable." Do not invent a queue.

Authoritative writes fail closed when offline, with a `RepositoryFailure` the screen already knows how to show:

- `bookSession` / `cancelBooking` (callable needs a network; also short-circuit before the call)
- `AssignedPlanRepository.recordOutcome` (already a transaction since Phase 2, and transactions do not queue, but the UI currently waits on a timeout — short-circuit)
- Do not fail-closed profile edits or announcement reads.

Message: new `AppConstants.offlineActionMessage`, not the lapse string. The check is the connectivity stream plus a failed call. A false "online" from the OS (captive portal) still fails when the callable or transaction fails; record that as the non-fatal below, and show the same message if the error is `unavailable` / `deadline-exceeded`.

#### Crashlytics

`configureTelemetry` in `lib/core/config/firebase_setup.dart` already records fatal Flutter errors in release, and skips web. Extend `BaseRepository.guard` with an optional `operation` string. On failure, if the kind is not `permissionDenied` (lapse and rules denials are not defects), call `FirebaseCrashlytics.instance.recordError(..., fatal: false)` with `reason: operation`. Call sites pass `bookSession`, `cancelBooking`, `recordOutcome`, `rsvp`, `cancelRsvp`. No PII in the reason. Debug builds stay collection-disabled, as now.

#### Analytics

`FirebaseAnalytics` is already initialised and disabled outside release. Log exactly these events, from the client, once each, not also from Cloud Functions:

| Event | Where | Params (no email, phone, name) |
|---|---|---|
| `login` | `AuthController` when stage first becomes `ready` for a uid | `method` `email` or `phone` |
| `plan_started` | `recordOutcome` success when previous `currentIndex` was 0 | `assigned_plan_id` |
| `exercise_completed` | `recordOutcome` success, not skipped | `assigned_plan_id`, `exercise_index` |
| `exercise_skipped` | skip success | `assigned_plan_id` |
| `report_viewed` | `ReportScreen` after a successful load | `range` `week` / `month` / `custom` |
| `event_rsvp` | RSVP create success, not cancel | `event_id` |
| `class_video_played` | `VideoPlayerView` when the embed controller finishes the first load | `class_id` |
| `class_booked` | callable or legacy book success | `session_id`, `status` `booked` or `waitlisted` |
| `class_cancelled` | cancel success | `session_id` |
| `notification_opened` | `NotificationHandler._openFor` | `type` from the payload |

One helper `lib/core/services/analytics_events.dart` so call sites do not touch `FirebaseAnalytics` directly. No-op when collection is disabled, so tests do not need Firebase.

#### Images

Replace the body of `DfNetworkImage` with `cached_network_image`. Placeholder: `AppColors.surfaceContainerHighest`. Error: the existing icon. Migrate direct `Image.network` / `NetworkImage` uses onto that widget:

- `lib/features/events/presentation/event_detail_screen.dart`
- `lib/features/events/presentation/events_screen.dart`
- `lib/features/group_classes/presentation/classes_screen.dart`
- `lib/features/workout_plan/presentation/exercise_screen.dart`
- `lib/core/widgets/df_chrome.dart` (avatar)
- `lib/features/profile/presentation/profile_screen.dart`
- `lib/features/profile/presentation/edit_profile_screen.dart`
- `lib/admin/presentation/image_field.dart`
- `lib/admin/presentation/admin_members_screen.dart`

Avatars that use `DecorationImage` / `NetworkImage` get a small `dfAvatarImageProvider` in the same file so the cache policy is still one place. Do not change layout.

#### IST

New `lib/core/utils/ist_time.dart`. Repository models are not UTC. `readTimestamp` uses `Timestamp.toDate()`, which returns a local `DateTime`. Adding 5 hours 30 minutes to that value double-shifts a handset already set to IST (09:00 becomes 14:30). Callers pass the model `DateTime` through and must not pre-add the offset.

```dart
String formatIst(DateTime instant) {
  final shifted = instant.toUtc().add(const Duration(hours: 5, minutes: 30));
  // shifted is a UTC DateTime whose calendar fields are the IST wall clock.
  // Format those fields. Do not call toLocal() on the result.
}
```

Format as `d MMM, HH:mm`. Use it for class `startsAt`, event `startsAt` / `endsAt`, and any client-rendered schedule clock. Do not convert stored timestamps. Do not change `startOfDay` in `report_range.dart`. Server reminder copy in `scheduled.ts` already runs with `timeZone: Asia/Kolkata`. `remindClassBookings` says "tomorrow" and does not print a clock, so it needs no change. If a function later formats a clock from `Timestamp.toDate()`, it must use the same `toUtc()` then add 5 hours 30 minutes. The Admin SDK `toDate()` is also a zoned `Date`.

#### Storage

Confirm `storage.rules` contains `match /classes/{allPaths=**}` as specified in Phase 5. Add a `rules-tests` storage case if the suite has a storage file; if it does not, add the case next to the existing storage checks the README describes. Do not widen `exercises/` or `events/`.

**Acceptance.**

- Unit: `formatIst(DateTime.utc(2026, 6, 1, 3, 30))` is 09:00 on 1 Jun. `formatIst(DateTime.parse('2026-06-01T09:00:00+05:30'))` is the same 09:00. Those two inputs are the same instant; one is constructed as UTC and one carries a +05:30 offset. A third case, `DateTime.utc(2026, 6, 1, 23, 30)`, formats as 05:00 on 2 Jun. Do not assert by adding 5 hours 30 minutes to a local `DateTime` from `Timestamp.toDate()` without `toUtc()`. Analytics helper: calling it does not throw when analytics is disabled. Streak and booking decision tests unchanged.
- Device: airplane mode shows the banner; complete and book fail immediately and succeed after reconnect with a single log, not two. A successful complete in a release build is visible as `exercise_completed` in DebugView when the build is temporarily pointed at a debug analytics stream — if that is impractical, the acceptance is a unit test that the helper is called from `recordOutcome`'s success path (inject the helper). Kill network on an image screen: cached thumbnail still paints, a never-seen URL shows the error widget. A class whose stored instant is 03:30 UTC renders as 09:00, not 03:30 and not 14:30.

**Stays green.** Every previous phase test. `resizeForUpload` still 1024 and still the only resizer (`StorageService`). Rules catch-all still denies an unknown collection.

**Risk.** Medium: `cached_network_image` conflicts with a web admin build. Severity: medium if the dashboard stops compiling. Mitigation: the widget's web path uses the package's web support; if the package fails on web, keep `Image.network` behind `kIsWeb` inside `DfNetworkImage` only. One file. Risk: fail-closed check blocks a booking when connectivity_plus is wrong. Severity: medium. Mitigation: only short-circuit when the stream says offline; a flaky "online" still attempts the call.

**Rollback.** Revert the phase. No data migration. The new dependency comes out with the revert.

---

### Phase 9 — iOS release (module 07)

**Goal.** Ship this same codebase to TestFlight and the App Store with email sign-in and push. No phone-OTP project.

**Requires a Mac with Xcode, and the client's Apple Developer account.** Neither is in this repository. The phase is done only when those are available. A Windows-only pass can land the project-file edits and the checklist; it cannot upload.

**In scope.**

- `GoogleService-Info.plist` for the existing iOS app already recorded in `firebase.json`: app id `1:478703260627:ios:1e0f5f995d8cc377381526`, bundle id `com.deepfitness.app`, project `deepfitess-app`. Download from the Firebase console. Add the file to the Runner target's Copy Bundle Resources. Dropping it in the folder is not enough. Do not create a second iOS app in Firebase.
- `CODE_SIGN_ENTITLEMENTS` is **not** set in `ios/Runner.xcodeproj/project.pbxproj` today (confirmed). `ios/Runner/Runner.entitlements` exists and sets `aps-environment` to `development`. Add a Release entitlements file with `production`, point Debug at the development file and Release at the production file. Shipping `development` to the store makes pushes fail silently.
- Deployment target is `IPHONEOS_DEPLOYMENT_TARGET = 13.0` in the three Runner build configurations. Raise the app target to 15.0. There is no `ios/Podfile` in the repo yet; on the Mac, `pod install` will generate one — set `platform :ios, '15.0'` there too. If a plugin refuses 15, stop and report the plugin. Do not jump to 17 without that evidence.
- `ios/Runner/PrivacyInfo.xcprivacy`: `NSPrivacyTracking` false, no tracking domains. Declare only the required-reason APIs the app and plugins actually need (UserDefaults, file timestamp, disk space if the privacy report from the archive says so). Do not copy a blanket manifest.
- UX pass, no feature fork: audit `SafeArea` on tab screens (sign-in already has one); do not set a custom back button that eats the iOS swipe; `HapticFeedback.lightImpact` on complete and book success through one helper; do not lock `textScaler` (Dynamic Type must grow). Fix overflows in the existing widgets. No parallel iOS screens.
- APNs: create an APNs auth key in the Apple portal and upload it in Firebase Cloud Messaging with Key ID and Team ID. Console step, written in the checklist, not in git.
- TestFlight / App Store checklist: version from `pubspec.yaml` (`1.0.1+2`, bump the build number for the upload), privacy policy `docs/privacy-policy.html`, support `docs/support.html`, and `docs/account-deletion.html` edited in this same PR so the page and the callable describe one behaviour. The live page already promises permanent deletion of the authentication record, the profile (name, email, phone, photo, gender, age, height, goal), measurements, every exercise log, and the workout plans assigned to the member. It also still contains `[YOUR LEGAL ENTITY NAME]` and retention placeholders, and it only offers an email request. This phase does not weaken that promise to a soft delete. `deleteOwnAccount` performs it. The callable takes no arguments. The uid is `request.auth.uid` only. It does not touch phone sign-in code.

Order inside the callable, Admin SDK throughout:

1. `auth.revokeRefreshTokens(uid)`, the same call `setUserRole` already uses. An ID token otherwise keeps working for about an hour, and disabling a user does not revoke it.
2. Delete the member's personal rows. `completion_logs` where `memberId == uid` (the append-only rule does not bind the Admin SDK; this is the only deleter), `assigned_plans` where `memberId == uid` including each `progress` subcollection, and `measurements` where `memberId == uid` (`createMember` already writes that collection) go out in batches of 400. Do not delete the shared `exercises` library. Bookings are not part of that batch. `onBookingCancelled` runs on an update from `booked` to `cancelled`, not on a delete. A raw `delete()` of a `booked` row leaves `bookedCount` unchanged and does not promote. A raw `delete()` of a `waitlisted` row leaves `waitlistCount` high and does not renumber.

   Query `bookings` where `memberId == uid`. For each row whose `status` is `booked` or `waitlisted`, run the same Admin SDK transaction as `cancelBooking`, exported as `releaseBooking(sessionId, memberId)` from `functions/src/bookings.ts` and called by both `cancelBooking` and `deleteOwnAccount`. That transaction sets `status` to `cancelled`, writes `promotionHandled: true` (so the trigger does not also promote), promotes or releases, and renumbers. It does not `delete()` the row. After that transaction commits, send `booking_promoted` only when someone was promoted, the same post-commit rule as `cancelBooking`. Then delete the row.

   One exception: if the parent session `status` is `cancelled`, `cancelSession` has already zeroed the counters and forbidden promotion. Do not call the promote path. Write `status: cancelled` and `promotionHandled: true` if the row is not already cancelled, leave both counters at 0, then delete the row.

   Rows that are already `cancelled` are deleted with no counter write and no push. Do not `delete()` a `booked` or `waitlisted` row as the only write.
3. Delete Storage objects under `members/{uid}/profile/` (ignore not-found), including `avatar.jpg`.
4. Overwrite `members/{uid}` rather than deleting it. `isActiveMember` treats a missing member document as active, so a still-valid ID token could book if the document were gone. Set `name` to `''`, `email` to `''`, `phone` to null, `photoUrl` to null, `fcmTokens` to `[]`, `gender`, `age`, `goal`, `heightCm`, `currentWeight` to null, `notificationsEnabled` to false, `membershipStatus` to `suspended`, and `deletedAt` to the server timestamp. Do not write a new status string. `MembershipStatus.fromName` falls back to `active` for an unknown value, which would show a deleted member as active if the token were still alive. `suspended` is a known value and fails `isActiveMember`. Do not write `expiryDate` or `joinedAt`.
5. `auth.deleteUser(uid)`, not `updateUser({ disabled: true })`. A disabled user still owns the email and cannot register again. `deleteUser` frees the email and the phone number. Call it after the revoke and after the Firestore writes.

The client calls `AuthController.signOut` only after the callable returns. Email request on the page stays, for someone who no longer has the app, and is actioned within the 30 days the page already states. The in-app button is the same outcome, immediately.

Page edits in this PR, or the PR does not merge: remove `[YOUR LEGAL ENTITY NAME]` (the client supplies the legal name before the page ships; do not invent one and do not leave the placeholder), replace the backup and support-email placeholder spans with the figures already drafted in the HTML (backups purged within 30 days, support mail kept 12 months), stop listing water intake and diet logs (this app does not store them), and add that the app's Profile screen deletes the account as well as the email request. State that the authentication record is deleted, so the same email can be used to register again, and that exercise logs and assigned plans are deleted and cannot be restored. Keep the shared exercise library on the retained list.
- Email auth and push are the iOS test plan.

**Out of scope.**

- `CFBundleURLTypes` / `REVERSED_CLIENT_ID`. That URL scheme exists so phone OTP can return from the reCAPTCHA web view (`docs/ios-setup.md` step 4). Adding it would be phone-auth scope. Email/password and APNs do not need it. Do not add it.
- Making phone OTP work on iOS. The phone toggle remains on the sign-in screen because Phase 1 froze it. On iOS it may fail without the URL scheme. TestFlight notes say phone sign-in is not part of the iOS test plan. Do not hide the toggle in this phase (that is an edit to the frozen control). If App Review rejects the dead control, that is a follow-up product decision, not a silent fix here.
- A second `Info.plist` usage-string pass beyond camera and photo library, which are already present, plus whatever the archive's privacy report requires.
- Editing `lib/core/services/auth_service.dart` phone methods.

**Files.** `ios/Runner.xcodeproj/project.pbxproj`, `ios/Runner/Runner.entitlements`, `ios/Runner/Runner-Release.entitlements`, `ios/Runner/PrivacyInfo.xcprivacy`, `ios/Runner/GoogleService-Info.plist` (downloaded, not hand-written), `ios/Podfile` once generated, `lib/features/profile/presentation/profile_screen.dart` (delete-account button only), `functions/src/members.ts` (`deleteOwnAccount`), `functions/src/bookings.ts` (`releaseBooking`, shared with `cancelBooking`), `functions/src/index.ts`, `docs/account-deletion.html`. UX overflow fixes only in the widgets that actually overflow on an iPhone SE and a Pro Max.

**Data.** `deleteOwnAccount` deletes the Auth user with `auth.deleteUser` after `revokeRefreshTokens`. It does not disable the user. It deletes the profile photo, `completion_logs`, `assigned_plans` and their `progress` docs, and `measurements`. Active bookings are released through `releaseBooking` and only then deleted. It overwrites profile fields and sets `membershipStatus` to `suspended` and `deletedAt`. It does not write `expiryDate` or `joinedAt`. It does not delete `exercises`.

**Rules.** No client delete of `members` or `completion_logs` is granted. The callable uses the Admin SDK. `MemberRepository.find` already treats `deletedAt` as gone. After `deleteUser`, the same email can register again. Order: revoke, release then delete bookings, delete the other personal rows, overwrite the member doc, `deleteUser`, then the client `signOut`.

**Acceptance.**

- On a Mac: `flutter build ipa` produces an archive with bundle id `com.deepfitness.app`, deployment target 15, and the privacy manifest in the archive report.
- Device (physical iPhone, TestFlight): email sign-up, email sign-in, sign-out. Push from an `active` announcement arrives in the foreground, background, and terminated states, and the tap opens the route. A class time renders in IST. Complete an exercise. No phone-OTP test. Safe area on home, plan, classes, events, profile at the largest Dynamic Type that does not require scrolling the primary button off an SE without a way back.
- `flutter test` green on the machine that can run it. iOS-only files have no Dart tests beyond the delete-account callable's rules: a member cannot set `deletedAt` themselves (`touchesProtected` already includes `deletedAt` — add a rules test if missing).
- Emulator, `deleteOwnAccount`: a `booked` member with one person `waitlisted` is deleted. The waitlisted member becomes `booked`, `bookedCount` is unchanged, `waitlistCount` drops by one, the deleted member's booking doc is gone, and one `booking_promoted` push is sent after the commit. A `waitlisted` row is deleted and the queue is renumbered. An already-`cancelled` row is deleted and the counters do not change. A `booked` row on a session whose `status` is `cancelled` is deleted without promoting and without moving the counters off 0. The implementation is not a raw `delete()` of an active booking.

**Stays green.** The Android debug build. All previous phases. Phone normaliser tests. The member app on Android still books, reports, and receives pushes.

**Risk.** High: wrong `aps-environment` or missing APNs key. Severity: high (iOS push silently dead). Mitigation: production entitlements on the Release configuration, and a physical-device push before submit. Risk: `GoogleService-Info.plist` committed with the wrong bundle id. Severity: high. Mitigation: the file's `BUNDLE_ID` must equal `com.deepfitness.app`, checked in review. Risk: `deleteOwnAccount` deletes logs for the wrong uid. Severity: high. Mitigation: no uid argument; the only uid is `request.auth.uid`. Risk: deleting the member document lets `isActiveMember` treat the leftover token as active. Severity: high. Mitigation: overwrite and set `suspended` instead of deleting the document, and revoke refresh tokens before `deleteUser`. Risk: a raw booking delete leaves a seat taken with nobody on the roster. Severity: high. Mitigation: `releaseBooking` before the delete, and `promotionHandled` so `onBookingCancelled` does not promote a second time.

**Rollback.** Do not release the phased App Store rollout beyond TestFlight until the push test passes. Pulling TestFlight does not affect Android. Revert `deleteOwnAccount` if it mis-fires; it is a new callable and is not on a scheduler.

## API / Interface Changes

### Client repositories

`AssignedPlanRepository.recordOutcome` adds `repsDone` and runs a transaction. Signature gains `repsDone` and `exerciseIndex`.

`BookingRepository.book` / `cancel` keep their Dart signatures. Internally they branch on `config/app.bookingCallable`, then only the callable remains.

`AdminRepository.assignPlan` takes `List<String> memberIds` (a single-id wrapper can remain so call sites read clearly). New methods: `duplicatePlan`, `restoreDocument`, `cancelSession`, `removeMemberFromSession`, `muscleGroups` CRUD. `sendAnnouncement` gains optional `segment`, `sessionId`, `eventId`, `memberIds`.

### Callables

Existing, unchanged signatures: `setUserRole`, `createMember`, `sendAnnouncement` (gains optional fields; old payloads still work).

New:

```text
bookSession({ sessionId: string })
  -> { status: "booked" | "waitlisted", position: number }

cancelBooking({ sessionId: string }) -> { ok: true }

cancelSession({ sessionId: string }) -> { cancelled: number }

removeMemberFromSession({ sessionId: string, memberId: string }) -> { ok: true }

deleteOwnAccount() -> { ok: true }
  uid is request.auth.uid only; the payload is ignored
  revokeRefreshTokens
  releaseBooking for each booked or waitlisted row, then delete the row
  delete logs, plans, progress, measurements, and the profile photo
  overwrite members/{uid} to membershipStatus suspended
  auth.deleteUser — not updateUser({ disabled: true })
```

`pushToMember(memberId, notification, data, { essential?: boolean })`. Default `essential` false.

### Routes

`/staff-denied` added. It must not sit under the `/admin` prefix. `/admin/members/:uid` added under the admin shell. Member routes unchanged. `/plan` still exists; the selected assignment is a `StateProvider`, not a route change, so old notification routes to `/plan` keep working. `lib/app/router.dart` is not edited in Phase 2.

## Data Model Changes

No collection is renamed. No live field is renamed.

| Location | Change | Migration |
|---|---|---|
| `workout_plans.items` | new array | Absent means "derive from `exerciseRefs`" |
| `assigned_plans.exercises[].note` | new | Default `''` |
| `assigned_plans/{id}/progress/{index}` | new subcollection | Written only on new completions |
| `completion_logs` | `exerciseId`, `exerciseIndex`, `repsDone`, `planTitle`; new ids deterministic | Old logs untouched; missing `repsDone` is 0 volume |
| `events.endsAt`, `events.reminderMinutesBefore` | new | Missing `endsAt`: treat as point event until next admin save. Default reminder 1440 |
| `event_rsvps.reminderSentAt` | new | Function-written |
| `class_sessions.status`, `class_sessions.classTitle` | new | Missing status means `scheduled` |
| `group_classes.instructor` | new | Default `''`. Session instructor still wins when set |
| `video_reports/{classId}_{memberId}` | new | None |
| `notifications/{id}` | new | None |
| `muscle_groups/{id}` | new | None. Exercise strings stay |
| `config/app.bookingCallable` | new | Missing means false until Phase 5 tightening, then the field is unused |
| `members.fcmTokens` | unchanged string array | Topic subscription is additional |
| `members.joinedAt`, `expiryDate` | unchanged | — |
| Base `updatedBy`, `deletedBy` | new optional | Null on old docs |

Soft delete stays `deletedAt` on catalog documents: exercises, workout plans, events, group classes, and muscle groups. Restore clears it. The only hard delete of a member's own content is `deleteOwnAccount`. It deletes `completion_logs`, `assigned_plans` and `progress`, `measurements`, the profile photo, and that member's `bookings` after `releaseBooking` has repaired the session. It then calls `auth.deleteUser` after `revokeRefreshTokens`. It does not call `updateUser({ disabled: true })`. The `members/{uid}` document is overwritten to `suspended` and is not deleted.

## Alternatives Considered

### 1. Rewrite the member app against the PDF field names

Rejected. The Android app is live on `joinedAt`, `expiryDate`, `fcmTokens`, `assigned_plans`, `completion_logs`, and `event_rsvps`. A rename needs a dual-write migration and a forced upgrade. The PDF names are a document mismatch, not a product change. Mapping table above is the whole compatibility strategy.

### 2. Leave booking as a client transaction and only add the confirmation push

Rejected. Two devices can still race inside the rules: a member may increment `bookedCount` whenever they are signed in (`onlyCountersChanged`). The rules do not check that the new counter equals the number of booking docs. The spec's callable is the fix. Keeping the client path behind `config/app.bookingCallable` is the migration, not the destination. A Cloud Tasks queue was considered and rejected: one gym does not need a queue, and a queue is another place capacity can drift.

### 3. Store report aggregates on the member document

Rejected. `WorkoutReport` is already derived from one query so the figures cannot disagree with the log. A stored aggregate would have to be updated in the same transaction as the log and would still be wrong for custom ranges. The log is the only source. Cost at a few hundred members and a 2000-document cap is acceptable on a handset.

### 4. New admin web app

Rejected. `lib/admin` is already the dashboard: shell, paged lists, dialogs, callables. A second app would fork auth and rules testing. Member-claim rejection is a redirect plus a screen, not a new origin.

### 5. In-app notification rows inside `announcements`

Rejected. Any signed-in member can read every announcement. Booking confirmations would leak who is in a class. Member-scoped `notifications` is the smaller rule change.

## Security & Privacy Considerations

**Trust boundary.** Security rules and custom claims, not the router. The `/admin` redirect is convenience. The comment in `router.dart` already says so. Phase 7 does not weaken it.

**Default deny.** New collections (`progress` is a subcollection and needs its own match, `video_reports`, `notifications`, `muscle_groups`, `config`) each get an explicit match. Forgetting one fails closed, which is correct, but it fails the feature — every phase that adds a collection adds the match and a rules test in the same PR.

**Membership.** `isActiveMember` checks `membershipStatus == active` and `expiryDate > request.time` when the date is set. A missing member document is treated as active so first sign-in can proceed. Do not "simplify" that; the comment in `firestore.rules` explains the first-sign-in case. Lapse is not a sign-out. Action-level blocks cover complete, skip, RSVP, and book. Reads of own logs, plans, and history stay allowed.

**Append-only logs.** `completion_logs` update and delete stay false for everyone, including staff. Reports are fiction if a log can be edited. Progress subcollection is create-only for the same reason.

**Booking.** Until Phase 5 tightening, a hostile client can still write counters. That is the known hole this program closes. After tightening, only the Admin SDK writes `bookings` and session counters. Callables check the member is the auth uid (except staff remove) and is not lapsed.

**Push data.** FCM data payloads carry ids and a route, not names beyond the notification title the user will see. Analytics params are ids and enums. Crashlytics reasons are operation names.

**Account deletion.** `deleteOwnAccount` is the signed-in user only. It does not accept a uid argument. The published page already tells the member that logs, profile, and the authentication record are removed. The callable does that with the Admin SDK, which is the only path allowed to delete `completion_logs`. Client rules stay append-only. Active bookings go through `releaseBooking` before the row is deleted, so `bookedCount`, `waitlistCount`, and the waitlist stay consistent. The member document is overwritten and marked `suspended`, not removed, so a not-yet-expired ID token cannot pass `isActiveMember`. `revokeRefreshTokens` runs before `deleteUser`. The user is deleted, not disabled, so the email can be registered again. Catalog soft-delete (`deletedAt` on exercises and plans) is a different operation and is unchanged.

**Storage.** Profile photos: member can write only `members/{uid}/profile`, image, under 5 MB, after a 1024 px resize. Content images: staff, under 10 MB. `classes/` joins `exercises/` and `events/`. No public read.

**Secrets.** `GoogleService-Info.plist` and `google-services.json` are client identifiers, not private keys. The APNs `.p8` is uploaded to Firebase and is not committed.

**Threat.** A member token calls `cancelSession`. Mitigation: `assertBookingStaff` before any read, and `requireRole(request, "trainer", "admin")` at runtime. PR 5a tests `assertBookingStaff('member')` and `assertBookingStaff(undefined)`. Do not ship `cancelSession` without that test. The cancelled-session rules are the control for a member who never calls the function and instead runs the old transaction.

## Observability

**Logs.** Existing `logger.info` / `logger.error` in `functions/src/scheduled.ts` stay. Callables log one line per outcome: `bookSession`, session id, status, not the member's name. Failures log the `HttpsError` code. `eventReminders` logs how many stamps it wrote. Do not log FCM tokens.

**Crashlytics.** Fatals already wired in `configureTelemetry`. Phase 8 adds non-fatals with an operation name on authoritative write failures, release only, not web, not for permission-denied.

**Analytics.** The ten events in Phase 8. Collection stays off in debug and when `USE_EMULATOR` is set.

**Alerts.** No paging vendor is in the repo. Minimum: Firebase console alert on function error rate for `bookSession`, `cancelBooking`, and `lapseExpiredMemberships`. The lapse job must keep running if reminders throw; that isolation already exists (`for` of jobs with per-job catch). Do not merge the lapse job back into `dailyReminders`.

**Local.** `flutter run --dart-define=USE_EMULATOR=true` points Auth, Firestore, Functions, and Storage at the ports in `firebase.json`. Rules tests use the emulators and JDK 21, one file at a time (`rules-tests/README.md`).

## Rollout Plan

One PR per phase, plus the Phase 5 and Phase 7 splits in the PR plan. Each PR is releasable to the existing Android internal track.

1. Phase 0–4 are client-compatible. Ship them in order. Old clients ignore new fields.
2. Phase 5a deploys callables, the cancelled-session rules, and the client refusal, with `bookingCallable` absent (treated as false). Open sessions behave as today. A session that staff cancel cannot be booked by an old binary.
3. A build with the flag set true on `config/app` goes to an internal tester. Run the capacity script in Phase 5 acceptance, including a flag-false attempt to book the cancelled session. Rollback of the callable is the flag. Rollback does not put that session back on sale.
4. Phase 5c (delete the client transaction for open sessions, deny all client booking writes and all client counter writes) ships only after that script passes. Rollback of 5c is revert, and the revert keeps the cancelled-session predicate. Do not flip the flag true for all members before the store build that contains the callable client is what they are running. Sequence: ship the binary that knows the flag, then set the flag, then tighten rules.
5. Phases 6–8 ship as normal binary releases. Phase 6 topic subscribe happens on next sign-in; no forced upgrade required for token sends to keep working.
6. Phase 9 is TestFlight, then App Store, from a Mac. Android is not blocked on it.

Feature flags: only `config/app.bookingCallable`. Do not add Remote Config for this program.

Forced upgrade: not required, except that Phase 5c must not deploy while a material share of installs still use the client transaction. The gym's install base is small enough to confirm by the version in Crashlytics (`1.0.1+2` today) before tightening.

## Key Decisions

1. **Keep live field names.** `joinedAt`, `expiryDate`, `fcmTokens` (string array), `assigned_plans`, `completion_logs`, `event_rsvps`. The PDF names are a mapping, not a migration. A rename would break the shipping Android app.

2. **Phone OTP is frozen.** `startPhoneSignIn`, `confirmPhoneCode`, `normalizePhone`, `verify_code_screen.dart`, and the mobile toggle stay. Module 01 is an email verification gate. "OTP on phone change" is out of scope even though a gap note mentions it.

3. **No `CFBundleURLTypes` on iOS.** That scheme serves phone reCAPTCHA return. iOS goal is email plus push. The phone toggle is left in place and is not part of the iOS test plan.

4. **Admin stays the Flutter web dashboard** under `lib/admin`, same project, same `GoRouter`, same `role` claim. Member rejection is a screen, not a new app.

5. **Booking authority moves to Cloud Functions in its own phase**, behind `config/app.bookingCallable` defaulting false, with `promotionHandled` so the old trigger and the new transaction do not both promote. The same PR that deploys `cancelSession` denies booking creates and counter updates on a session whose `status` is `cancelled` (missing status stays `scheduled`). Flag-false does not put a cancelled session back on sale. The client transaction for open sessions is deleted only after a device check, in a separate PR that also closes client counter writes. A cancelled booking row is decided again from current capacity. It is not restored to its old status. Pushes go out only after the transaction commits. `bookSession` uses `request.auth.uid` only.

6. **Completion logs stay the only report source.** Progress subcollection is a per-item record for the plan UI. Volume is computed as `setsDone * repsDone`, not stored. Pre-phase logs contribute 0 volume.

7. **Catalog soft delete is `deletedAt`.** Restore clears it. `updatedBy` is written only when the caller passes a uid. Member `hasOnly` updates, including `advanceUpdate`, omit it. `deletedBy` is staff-delete only. Hard delete of exercises and plans is not introduced. The member's own account deletion is the exception in Decision 18. `BaseRepository.notDeleted` stays the list filter.

8. **Lapse is not a sign-out.** Blocks stay action-level (`lapsedActionMessage`, `isActiveMember`). History remains readable.

9. **One transaction for complete or skip.** Log + progress doc + `currentIndex` / `status`. Deterministic log id `${assignedPlanId}_${index}`. Template edits do not rewrite snapshots.

10. **Multiple active plans are legal.** Home lists them. The newest remains the default for `/plan` with no selection. Assigning does not cancel the previous plan.

11. **Essential pushes ignore `notificationsEnabled`.** Booking confirmed, promoted, session cancelled, event edited, membership lapsed. The lapse job passes `essential: true` and `type: membership_lapsed` explicitly. Nothing infers essential from a title. Expiry warnings, inactivity, class reminders, and event reminders stay non-essential and still carry a `type` and a `route`. The in-app row is written either way. Booking confirmation cannot be switched off.

12. **`announcements` is not the per-member inbox.** It is world-readable. Only audience `all` writes that mirror. Every other audience writes `notifications` only. System rows go to `notifications`.

13. **Topic `members-all` is only the `all` broadcast.** Segments use token multicast in chunks of 500 so stale tokens still prune. Topic sends do not prune; that limitation is accepted.

14. **IST is a display conversion for schedules.** Stored timestamps stay UTC instants. `formatIst` calls `toUtc()` and then adds 5 hours 30 minutes, because `Timestamp.toDate()` is already a local `DateTime`. Callers must not pre-add the offset. Report `startOfDay` stays device-local, as `report_range.dart` already specifies. Do not "fix" report buckets onto UTC.

15. **`endsAt` defaults to start plus two hours** when staff leave it blank, so a new event always has an end. RSVP locks at `startsAt`, not at `endsAt`. Reminder default is 1440 minutes, delivered by a 15-minute job, not only by the 07:00 job.

16. **Do not change the Cloud Functions region** and do not rename the Firebase project `deepfitess-app`.

17. **Waitlist renumber cap is 50, assign cap is 100, report cap is the newest 2000, Home shows at most 20 active plans.** Past the waitlist cap the callable fails. A capped report says earlier days were left out and computes figures on the returned logs only. Home that hits 20 says "Showing 20 active plans." No silent truncation.

18. **Account deletion matches `docs/account-deletion.html`.** The callable deletes the Auth user with `auth.deleteUser` after `revokeRefreshTokens`. It does not disable the user. It deletes the profile photo, exercise logs, assigned plans, and measurements. Active bookings are released through `releaseBooking` (promote or free the seat, renumber, `promotionHandled: true`) and only then deleted. The member document is overwritten to `suspended` plus `deletedAt`, not deleted. It does not accept a uid. The page is updated in the same PR, including removal of the legal-entity and retention placeholders. Catalog soft-delete is unchanged. Client rules for `completion_logs` stay append-only.

## Open Questions

None. The product choices that looked open are locked above: field names, phone OTP, admin host, booking authority (including cancelled-session rules shipping with the callable), report source, the newest-2000 report cap, catalog soft delete, account deletion matching the published page, lapse behaviour, essential-push set, consistency denominator (days in the selected range, or the days spanned by the returned logs when the cap is hit), default event length (two hours), reminder default (24 hours, sent whenever due and not yet started), and iOS without the reCAPTCHA URL scheme. The legal entity name on the deletion page is supplied by the client in PR 9. It is not an open product question, and the PR must not ship the placeholder.

## Risks

| Risk | Severity | Mitigation |
|---|---|---|
| Client transaction and callable both promote | High | `promotionHandled`; flag default false; trigger no-ops when set |
| `cancelSession` resets counters and the old client books again | Critical | Cancelled-session rules and client filter ship with the callable. Flag-false does not reopen it |
| Rules tightened before clients are updated | High | Tightening is a separate PR after a device check on the new binary |
| iOS push silent (`development` APS or missing APNs key) | High | Release entitlements `production`; physical-device test before submit |
| Streaks drop because skips no longer count | Low | Intended; say so in the release note |
| Historical volume shows 0 | Low | Footnote on the report; no invented reps |
| Double event reminder | Medium | Remove the 07:00 event loop in the same PR as the 15-minute job; stamp `reminderSentAt` |
| Phase "fix" edits phone auth | High | Do-not-touch list; review reject |
| `cached_network_image` breaks web admin | Medium | Web fallback inside `DfNetworkImage` only |

## References

- Repository: `lib/app/router.dart`, `lib/core/repositories/base_repository.dart`, `lib/core/models/base_fields.dart`, `lib/core/constants/app_constants.dart`, `firestore.rules`, `storage.rules`, `firestore.indexes.json`, `functions/src/index.ts`
- Booking today: `lib/features/group_classes/data/booking_repository.dart`, `lib/features/group_classes/domain/booking_decision.dart`, `functions/src/bookings.ts` (`onBookingCancelled` only)
- Reports today: `lib/features/workout_report/domain/workout_report.dart`, `lib/features/workout_report/data/report_repository.dart`
- Lapse job: `functions/src/scheduled.ts` `lapseExpiredMemberships` (schedule `every day 00:30`, `Asia/Kolkata`, fields `expiryDate` and `membershipStatus`)
- Email signup: `lib/features/auth/presentation/sign_in_screen.dart` `_submitEmail`, `lib/core/utils/validators.dart`
- Logout cache: `AuthController._clearLocalCaches`
- iOS current state: `ios/Runner/Info.plist` (camera, photo, `remote-notification`), `ios/Runner/Runner.entitlements` (`aps-environment` development), `ios/Runner.xcodeproj/project.pbxproj` (target 13.0, no `CODE_SIGN_ENTITLEMENTS`), `docs/ios-setup.md`
- Rules harness: `rules-tests/README.md`
- Firebase project id `deepfitess-app` and iOS app id in `firebase.json`
- Package version `1.0.1+2` in `pubspec.yaml`
- Spec PDF dated 30 Nov 2026 (field names mapped, not adopted)
- This file is the phase contract. `docs/module-status.md` is not.

## PR Plan

Each PR is independently reviewable. The `Depends on` line is the merge order. Do not combine phases to "save a review". The feature diagram still shows that events do not need the plan schema. The PR chain is stricter than that diagram for one reason: the plan transaction (PR 2) and the booking callable (PR 5a) must not be in the same review, and `pushToMember`'s `essential` argument has one owner. That owner is PR 4. PR 5a consumes it and does not edit the signature. PR 4 depends on PR 3. PR 5a depends on PR 4. Parallel review of PR 4 and PR 5a is not allowed.

### PR 0 — Phase 0 baseline note

- **Title:** Document extension points and the do-not-touch list
- **Files:** `docs/phase-architecture.md` only
- **Depends on:** none
- **Description:** Add the freeze list, live-versus-PDF field mapping, and extension-point table. No code, rules, or dependency changes. Later PRs implement against it.

### PR 1 — Phase 1 email and lapse gate

- **Title:** Verify email signup, logout cache clear, and lapsed action blocks
- **Files:** `test/auth_test.dart` and, only if a check fails, the email branch of `lib/features/auth/presentation/sign_in_screen.dart`, `lib/core/utils/validators.dart`, `lib/features/auth/application/auth_controller.dart` (`signOut`, `_clearLocalCaches`), `lib/features/auth/data/member_repository.dart` (`createProfile`)
- **Depends on:** PR 0
- **Description:** Verification gate for module 01 email scope. Does not edit phone sign-in, `verify_code_screen.dart`, or the phone fields. Does not remove the `phone` write inside `createProfile`. Acceptance quotes the existing test titles in Phase 1, plus one Android pass: email signup, logout, lapsed member still signed in and blocked on complete / RSVP / book.

### PR 2 — Phase 2 plan contract

- **Title:** Snapshot per-item sets, reps, and note, and record progress in one transaction
- **Files:** `lib/core/models/workout_plan.dart`, `assigned_plan.dart`, `completion_log.dart`, `lib/admin/domain/plan_assignment.dart`, `lib/admin/data/admin_repository.dart`, `lib/admin/presentation/admin_plans_screen.dart` (per-item editors only), `lib/features/workout_plan/data/assigned_plan_repository.dart`, `assigned_plan_controller.dart`, `plan_screen.dart`, `exercise_screen.dart`, `lib/features/home/presentation/home_screen.dart`, `lib/core/widgets/df_network_image.dart`, `firestore.rules`, `firestore.indexes.json`, `rules-tests/training.test.js`, `test/plan_assignment_test.dart`, `test/assigned_plan_test.dart`, `test/member_journey_test.dart`
- **Depends on:** PR 1
- **Description:** Template `items`, snapshot `note`, deterministic completion log with `repsDone`, progress subcollection with the full rules match in Phase 2, transactional unlock. The transaction is the app write path, not the security boundary: `onlyProgressChanged` still allows a lone index update. All active plans on Home, capped at 20 with an explicit "Showing 20 active plans." Locked-tile still. Selected plan is a `StateProvider`. `lib/app/router.dart` is intentionally not in this PR. Multi-member repository method included; multi-select UI is PR 7a. No report maths.

### PR 3 — Phase 3 reports

- **Title:** Per-plan rate, volume, skip reasons, consistency, and streak fix
- **Files:** `lib/features/workout_report/domain/workout_report.dart`, `lib/features/workout_report/data/report_repository.dart`, `report_screen.dart`, `volume_chart.dart` if needed, `test/workout_report_test.dart`, `test/report_screen_test.dart`
- **Depends on:** PR 2
- **Description:** Derive the new figures from `completion_logs` only. One query change: `orderBy completedAt` descending, limit 2000, sort ascending in Dart, using the existing `memberId + completedAt DESC` index. A hit cap says earlier days were left out. Invert the skipped-day streak test. Share PNG includes the new figures. Empty state unchanged in behaviour. No schema changes.

### PR 4 — Phase 4 events

- **Title:** Event end, reminder offset, RSVP lock, and edit push
- **Files:** `lib/core/models/event.dart`, `lib/features/events/data/event_repository.dart`, `events_controller.dart`, `event_detail_screen.dart`, `lib/admin/data/admin_repository.dart` (`saveEvent`), `lib/admin/presentation/admin_events_screen.dart`, `functions/src/scheduled.ts`, `functions/src/shared.ts` (`essential` option), `functions/src/index.ts` if a new module is added, `firestore.rules`, `firestore.indexes.json`, `test/event_test.dart`, `rules-tests/content.test.js`
- **Depends on:** PR 3
- **Description:** Sole owner of `pushToMember(..., { essential })`, default false. `endsAt` (default start + 2 hours on save). Upcoming events are two limit-50 reads merged and sorted in memory, not two cursors. `reminderMinutesBefore` default 1440. The 15-minute job sends whenever `now` is at or after the remind instant and still before `startsAt`, claims `reminderSentAt` in a transaction, and stamps even if the push is later suppressed. Delete `remindEventRsvps` from `dailyReminders` in this PR. `remindClassBookings` stays. RSVP denied at and after `startsAt`. Essential push when an event with RSVPs is edited. Skip soft-deleted events in the reminder. Client reads stay in the repository.

### PR 5a — Phase 5 callables behind the flag

- **Title:** Add booking callables without changing the default client path
- **Files:** `functions/src/booking_decision.ts`, `functions/src/bookings.ts`, `functions/src/index.ts`, `functions/test/booking_decision.test.js`, `functions/package.json` (test script), `lib/features/group_classes/data/booking_repository.dart` (flag, cancelled refusal, in-memory timetable filter), `lib/core/models/class_session.dart` (`status`), `firestore.rules` (`config/app`, `sessionNotCancelled` on booking create and on `onlyCountersChanged`), `rules-tests/bookings.test.js` (cancelled-session cases only)
- **Depends on:** PR 4
- **Description:** `bookSession` (uid from `request.auth` only), `cancelBooking`, `cancelSession`, `removeMemberFromSession`. Rebook of a cancelled row uses the same capacity decision, not the old status. Pushes after commit. `assertMemberCanBook` and `assertBookingStaff` are tested. Waitlist renumber. `promotionHandled` so the existing trigger does not double-promote. Client keeps the transaction for open sessions unless `config/app.bookingCallable` is true, and that transaction refuses `status == cancelled`. The rules do the same for old binaries. This is not the full lockdown. Do not edit `pushToMember`'s signature. Pass `essential: true` using the argument PR 4 added.

### PR 5b — Phase 5 class definition and broken-video report

- **Title:** Class thumbnail, default instructor, and broken-video report
- **Files:** `lib/core/models/group_class.dart`, `class_session.dart`, `lib/admin/presentation/group_class_dialog.dart`, `admin_classes_screen.dart`, `lib/admin/data/admin_repository.dart`, `lib/features/group_classes/presentation/classes_screen.dart`, `class_detail_screen.dart`, `video_player_view.dart`, `group_class_repository.dart`, `storage.rules`, `firestore.rules` (`video_reports`), `lib/core/repositories/base_repository.dart` (`Collections`)
- **Depends on:** PR 5a (session actions call the staff callables)
- **Description:** Staff can set thumbnail and default instructor. Session instructor still overrides. Storage allows `classes/{id}/` images under 10 MB. Members can file one `video_reports` doc per class. The `video_reports` match in Phase 5 and its rules tests land in this PR, not later. Minimal roster buttons for cancel session and remove member so the callables are reachable. Those buttons are safe only because PR 5a already denies rebooking a cancelled session.

### PR 5c — Phase 5 close the client transaction

- **Title:** Make the booking callable the only writer of capacity
- **Files:** `lib/features/group_classes/data/booking_repository.dart` (delete the transaction branch), `firestore.rules` (deny member booking writes and all client counter writes), `rules-tests/bookings.test.js`, and the Dart decision tests only if they would go red — keep `booking_decision.dart` tests until the TS suite covers the same cases, then stop calling the Dart decision from production code
- **Depends on:** PR 5a and PR 5b, and on the Phase 5 device script passing with the flag true on a release build that contains 5a/5b
- **Description:** Replaces the `class_sessions` and `bookings` matches with the full blocks in Phase 5. Staff may still update non-counter session fields. Nobody may write `bookedCount` or `waitlistCount` from a client. Booking create, update, and delete are false. Removes the open-session client transaction. Keeps the cancelled-session behaviour. Do not merge on the same day as 5a. Rollback of this PR is a revert, not the flag, and the revert keeps `sessionNotCancelled`.

### PR 6 — Phase 6 notifications

- **Title:** Topic, segmented multicast, and per-member notification inbox
- **Files:** `functions/src/announcements.ts`, `functions/src/shared.ts`, `functions/src/scheduled.ts`, `lib/core/services/messaging_service.dart`, `lib/features/notifications/**`, `lib/features/shell/presentation/member_shell.dart`, `lib/features/profile/presentation/profile_screen.dart` (toggle subtitle only), `lib/admin/presentation/admin_announcements_screen.dart`, `lib/admin/data/admin_repository.dart`, `firestore.rules`, `firestore.indexes.json` (members `deletedAt + membershipStatus`, and `notifications`), `lib/core/repositories/base_repository.dart`, `test/booking_test.dart` (route map cases)
- **Depends on:** PR 4 and PR 5a. May merge before PR 5c; must not reintroduce a client booking write
- **Description:** Subscribe devices to `members-all`. Audience `all` uses the topic and is the only audience that writes `announcements`. Segments `active`, `lapsed` (`deletedAt == null`), `session`, `event`, and `manual` use 500-token batches, write `notifications` only, and prune stale tokens. `lapseExpiredMemberships` passes `essential: true`, `type: membership_lapsed`, `route: /renew`. Expiry warnings and inactivity gain a non-essential type and route. Read/unread via `readAt`. Booking confirmation still sends.

### PR 7a — Phase 7 admin content operations

- **Title:** Admin logout, member-claim denial, plan duplicate, multi-assign, muscle groups, restore, audit stamps
- **Files:** `lib/admin/presentation/admin_shell.dart`, `admin_plans_screen.dart`, `admin_exercises_screen.dart`, `lib/admin/data/admin_repository.dart`, `lib/core/models/base_fields.dart`, `lib/app/router.dart` (`staffGate`, route `/staff-denied`), `firestore.rules`, `rules-tests/members.test.js`, `rules-tests/training.test.js` (progress update still succeeds without `updatedBy`), new `rules-tests` coverage for `muscle_groups`, a Dart test for `staffGate`
- **Depends on:** PR 2 (assign contract and `items`)
- **Description:** `/staff-denied` via `staffGate`, not a path under `/admin`. Logout through `AuthController.signOut`. `duplicatePlan` synthesizes `items` from `exerciseRefs` when `items` is missing. Multi-select assign up to 100. `muscle_groups` with the exercise string left in place. Soft-delete filter and restore. `onUpdate` adds `updatedBy` only when `by` is non-null. `advanceUpdate` does not gain the key. Member profile and progress updates without it still pass the rules tests.

### PR 7b — Phase 7 admin roster and member detail

- **Title:** Event RSVP list, session roster actions, and member detail
- **Files:** `lib/admin/presentation/admin_events_screen.dart`, `admin_classes_screen.dart`, `admin_members_screen.dart`, `lib/admin/data/admin_repository.dart`, `lib/app/router.dart` (`/admin/members/:uid`)
- **Depends on:** PR 4, PR 5a, PR 7a, and PR 3 (member detail reuses `WorkoutReport`)
- **Description:** RSVP list for an event, cancel session and remove member only via the Phase 5 callables (no direct counter writes), member detail with assignments and the existing report maths.

### PR 8 — Phase 8 hardening

- **Title:** Offline banner, fail-closed writes, Crashlytics, analytics, image cache, IST labels
- **Files:** `pubspec.yaml`, `lib/features/shell/presentation/member_shell.dart`, `lib/admin/presentation/admin_shell.dart`, `lib/core/constants/app_constants.dart`, `lib/core/repositories/base_repository.dart`, `lib/core/config/firebase_setup.dart`, `lib/core/services/analytics_events.dart`, `lib/core/widgets/df_network_image.dart`, the `Image.network` call sites listed in Phase 8, `lib/core/utils/ist_time.dart`, schedule presentation files, `storage.rules` only if the classes match is missing, tests for IST formatting
- **Depends on:** PR 3, PR 6, PR 7b, PR 5c
- **Description:** No feature changes. Authoritative writes fail closed offline. Ten analytics events. Non-fatal Crashlytics with an operation name. Disk-cached images with placeholder and error. `formatIst` is `toUtc()` plus 5 hours 30 minutes, covered by the UTC and `+05:30` unit cases. Report day buckets unchanged.

### PR 9 — Phase 9 iOS

- **Title:** iOS 15 target, push entitlements, privacy manifest, and account deletion
- **Files:** `ios/Runner.xcodeproj/project.pbxproj`, `ios/Runner/Runner.entitlements`, `ios/Runner/Runner-Release.entitlements`, `ios/Runner/PrivacyInfo.xcprivacy`, `ios/Runner/GoogleService-Info.plist` (from the console, not invented), `ios/Podfile` when generated, `functions/src/members.ts`, `functions/src/bookings.ts` (`releaseBooking`), `functions/src/index.ts`, `lib/features/profile/presentation/profile_screen.dart` (delete-account action only), `docs/account-deletion.html`, overflow fixes discovered on device
- **Depends on:** PR 8
- **Description:** Same codebase, email and push. No phone URL scheme, no phone-OTP work. Production `aps-environment` on Release. Deployment target 15. `deleteOwnAccount` matches the deletion page: revoke, `releaseBooking` then delete bookings, delete logs, plans, measurements, and the profile photo, overwrite the member doc to `suspended`, then `auth.deleteUser`. It does not disable the Auth user. The page loses its placeholders in this PR. Requires a Mac and the client's Apple Developer account; the plist, the legal entity name, and the APNs key are supplied by the client, not invented in review.
