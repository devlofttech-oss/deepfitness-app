import assert from "node:assert/strict";
import { test } from "node:test";

import {
  appStatusFromErp,
  buildReferralCode,
  canCreateMemberRole,
  derivePlanLabel,
  isProvisionedAccount,
  leaderboardDisplayName,
  nextMemberNumber,
  parseErpDate,
  parseErpMemberChanges,
  parseErpMemberLookup,
  parseLoginUpdate,
  parseMemberBodyProfile,
  planMemberBackfill,
  planStaffDirectoryBackfill,
  staffCardFrom,
  toE164,
  trainerLinkFrom,
} from "./member_rules";

test("only accounts with an invite marker or existing member doc survive", () => {
  assert.equal(isProvisionedAccount({ hasInvite: true, hasMemberDoc: false }), true);
  assert.equal(isProvisionedAccount({ hasInvite: false, hasMemberDoc: true }), true);
  assert.equal(isProvisionedAccount({ hasInvite: false, hasMemberDoc: false }), false);
});

test("only admins can call createMember", () => {
  assert.equal(canCreateMemberRole("admin"), true);
  assert.equal(canCreateMemberRole("trainer"), false);
  assert.equal(canCreateMemberRole("member"), false);
  assert.equal(canCreateMemberRole(undefined), false);
});

test("member numbers start at 1001 and increment sequentially", () => {
  assert.equal(nextMemberNumber(undefined), 1001);
  assert.equal(nextMemberNumber(0), 1001);
  assert.equal(nextMemberNumber(1041), 1042);
});

test("referral code uses the first name letters and member number", () => {
  assert.equal(buildReferralCode("Arjun Rao", 1042), "ARJUN1042");
  assert.equal(buildReferralCode("  K.  ", 1005), "DF1005");
  assert.equal(buildReferralCode("", 1001), "DF1001");
});

test("plan label prefers explicit label and otherwise derives from span", () => {
  assert.equal(derivePlanLabel("VIP Annual", 0, 100), "VIP Annual");
  const day = 86_400_000;
  assert.equal(derivePlanLabel(null, 0, 365 * day), "Annual");
  assert.equal(derivePlanLabel(null, 0, 180 * day), "Half-Yearly");
  assert.equal(derivePlanLabel(null, 0, 90 * day), "Quarterly");
  assert.equal(derivePlanLabel(null, 0, 30 * day), "Monthly");
  assert.equal(derivePlanLabel(null, 0, 7 * day), "Pass");
  assert.equal(derivePlanLabel(null, null, null), null);
});

test("body profile accepts the same ranges as the member setup screen", () => {
  const parsed = parseMemberBodyProfile({
    goal: "lose_weight",
    heightCm: 172,
    weight: 69.2,
    preferredUnit: "lb",
  });
  assert.equal(parsed.ok, true);
  if (!parsed.ok) return;
  assert.equal(parsed.profile.goal, "lose_weight");
  assert.equal(parsed.profile.heightCm, 172);
  assert.equal(parsed.profile.weightKg, 69.2);
  assert.equal(parsed.profile.preferredUnit, "lb");

  assert.equal(
    parseMemberBodyProfile({ goal: "Fitness", heightCm: 172, weight: 69 }).ok,
    false
  );
  assert.equal(
    parseMemberBodyProfile({ goal: "build_muscle", heightCm: 79, weight: 69 }).ok,
    false
  );
  assert.equal(
    parseMemberBodyProfile({ goal: "build_muscle", heightCm: 172, weight: 24 }).ok,
    false
  );
  assert.equal(
    parseMemberBodyProfile({
      goal: "build_muscle",
      heightCm: "180",
      weight: "70",
    }).ok,
    true
  );
});

test("leaderboard display name shows first name and surname initial", () => {
  assert.equal(leaderboardDisplayName("Meera Krishnan"), "Meera K.");
  assert.equal(leaderboardDisplayName("Arjun"), "Arjun");
  assert.equal(leaderboardDisplayName("   "), "Member");
});

const DAY = 86_400_000;
const ts = (ms: number) => ({ toMillis: () => ms });

test("member backfill numbers old members by join date above the counter", () => {
  const plan = planMemberBackfill(
    [
      { id: "b", data: { role: "member", name: "Ravi Kumar", joinedAt: ts(2 * DAY), deletedAt: null } },
      { id: "a", data: { role: "member", name: "Meera", joinedAt: ts(1 * DAY), deletedAt: null } },
      { id: "c", data: { role: "member", name: "Has One", memberNumber: 1005, referralCode: "HAS1005", planLabel: "Annual", deletedAt: null } },
    ],
    1003
  );
  assert.deepEqual(plan.patches, [
    { id: "a", patch: { memberNumber: 1006, referralCode: "MEERA1006" } },
    { id: "b", patch: { memberNumber: 1007, referralCode: "RAVI1007" } },
  ]);
  assert.equal(plan.counter, 1007);
});

test("member backfill never rewrites existing values and skips staff and deleted docs", () => {
  const plan = planMemberBackfill(
    [
      { id: "kept", data: { role: "member", name: "Asha", memberNumber: 1001, referralCode: "CUSTOM", planLabel: "Promo", deletedAt: null } },
      { id: "coded", data: { role: "member", name: "Asha", memberNumber: 1002, deletedAt: null } },
      { id: "trainer", data: { role: "trainer", name: "Coach", deletedAt: null } },
      { id: "gone", data: { role: "member", name: "Gone", deletedAt: ts(5) } },
    ],
    undefined
  );
  assert.deepEqual(plan.patches, [
    { id: "coded", patch: { referralCode: "ASHA1002" } },
  ]);
  assert.equal(plan.counter, 1002);
});

test("member backfill derives the plan label from the membership span", () => {
  const plan = planMemberBackfill(
    [
      { id: "q", data: { role: "member", name: "Q", memberNumber: 1001, referralCode: "DF1001", joinedAt: ts(0), expiryDate: ts(90 * DAY), deletedAt: null } },
      { id: "none", data: { role: "member", name: "N", memberNumber: 1002, referralCode: "DF1002", deletedAt: null } },
    ],
    1002
  );
  assert.deepEqual(plan.patches, [{ id: "q", patch: { planLabel: "Quarterly" } }]);
});

test("member backfill starts at 1001 on an empty counter", () => {
  const plan = planMemberBackfill(
    [{ id: "x", data: { role: "member", name: "Zed", planLabel: "Monthly", deletedAt: null } }],
    null
  );
  assert.deepEqual(plan.patches, [{ id: "x", patch: { memberNumber: 1001, referralCode: "ZED1001" } }]);
  assert.equal(plan.counter, 1001);
});

test("staff directory backfill adds missing or stale cards and drops non-staff", () => {
  const coach = { role: "trainer", name: "Coach Raj", phone: "+911", deletedAt: null };
  const admin = { role: "admin", name: "Owner", phone: "+912", deletedAt: null };
  const plan = planStaffDirectoryBackfill(
    [
      { id: "coach", data: coach },
      { id: "admin", data: admin },
      { id: "demoted", data: { role: "member", name: "Ex", deletedAt: null } },
      { id: "fired", data: { role: "trainer", name: "Fired", deletedAt: ts(1) } },
    ],
    [
      { id: "coach", data: { ...staffCardFrom(coach) } },
      { id: "admin", data: { name: "Old name", phone: "+912", whatsapp: "+912", photoUrl: null, role: "admin" } },
      { id: "demoted", data: { name: "Ex", role: "trainer" } },
      { id: "fired", data: { name: "Fired", role: "trainer" } },
    ]
  );
  assert.deepEqual(plan.upserts, [{ id: "admin", card: staffCardFrom(admin) }]);
  assert.deepEqual(plan.removals, ["demoted", "fired"]);
});

test("trainer link follows the picked coach, else the assigner", () => {
  const coach = { id: "coach-1", data: { role: "trainer", name: "Coach Vinay", deletedAt: null } };
  const member = { role: "member", trainerId: "admin-1", trainerName: "Owner", deletedAt: null };
  assert.deepEqual(
    trainerLinkFrom({ coachId: "coach-1", assignedBy: "admin-1" }, coach, member),
    { trainerId: "coach-1", trainerName: "Coach Vinay" }
  );
  assert.deepEqual(
    trainerLinkFrom({ assignedBy: "coach-1" }, coach, member),
    { trainerId: "coach-1", trainerName: "Coach Vinay" }
  );
});

test("trainer link changes nothing when it would not be true or new", () => {
  const coach = { id: "coach-1", data: { role: "trainer", name: "Coach Vinay", deletedAt: null } };
  const member = { role: "member", deletedAt: null };
  // Already linked under the same name.
  assert.equal(
    trainerLinkFrom({ coachId: "coach-1" }, coach,
      { ...member, trainerId: "coach-1", trainerName: "Coach Vinay" }),
    null
  );
  // The coach account is not staff, is deleted, or is a different doc.
  assert.equal(trainerLinkFrom({ coachId: "coach-1" },
    { id: "coach-1", data: { role: "member", name: "X", deletedAt: null } }, member), null);
  assert.equal(trainerLinkFrom({ coachId: "coach-1" },
    { id: "coach-1", data: { role: "trainer", name: "X", deletedAt: ts(1) } }, member), null);
  assert.equal(trainerLinkFrom({ coachId: "coach-2" }, coach, member), null);
  // The member is gone, or is staff.
  assert.equal(trainerLinkFrom({ coachId: "coach-1" }, coach, undefined), null);
  assert.equal(trainerLinkFrom({ coachId: "coach-1" }, coach, { role: "trainer", deletedAt: null }), null);
  // No one to link to.
  assert.equal(trainerLinkFrom({}, coach, member), null);
});

test("login update accepts an email, a password, or both", () => {
  assert.deepEqual(parseLoginUpdate({ uid: "m1", email: "  Meera@Example.COM " }), {
    ok: true,
    update: { uid: "m1", email: "meera@example.com", requirePasswordChange: false },
  });
  assert.deepEqual(parseLoginUpdate({ uid: "m1", password: "secret1" }), {
    ok: true,
    update: { uid: "m1", password: "secret1", requirePasswordChange: true },
  });
  assert.deepEqual(
    parseLoginUpdate({ uid: "m1", email: "a@b.co", password: "secret1", requirePasswordChange: false }),
    { ok: true, update: { uid: "m1", email: "a@b.co", password: "secret1", requirePasswordChange: false } }
  );
});

test("login update refuses empty, bad or missing values", () => {
  const msg = (raw: unknown) => {
    const r = parseLoginUpdate(raw);
    return r.ok ? null : r.message;
  };
  assert.equal(msg({ email: "a@b.co" }), "Pick a member.");
  assert.equal(msg({ uid: "m1" }), "Change the email, the password, or both.");
  assert.equal(msg({ uid: "m1", email: " ", password: "" }), "Change the email, the password, or both.");
  assert.equal(msg({ uid: "m1", email: "not-an-email" }), "Enter a valid email address.");
  assert.equal(msg({ uid: "m1", password: "12345" }), "Choose a password of at least six characters.");
  assert.equal(msg({ uid: "m1", password: "x".repeat(129) }), "That password is too long.");
});

test("toE164 takes Indian 10-digit numbers and international ones", () => {
  assert.equal(toE164("98765 43210"), "+919876543210");
  assert.equal(toE164("09876543210"), "+919876543210");
  assert.equal(toE164("+44 20 7946 0958"), "+442079460958");
  assert.equal(toE164("  "), undefined);
  assert.equal(toE164(undefined), undefined);
  assert.equal(toE164("12345"), null);
});

test("ERP statuses map onto the app's membership status", () => {
  assert.equal(appStatusFromErp("Active"), "active");
  assert.equal(appStatusFromErp("Frozen"), "suspended");
  assert.equal(appStatusFromErp("expired"), "lapsed");
  assert.equal(appStatusFromErp(""), null);
  assert.equal(appStatusFromErp("Pending"), null);
  assert.equal(appStatusFromErp(undefined), null);
});

test("an ERP lookup needs an app uid, an ERP id or an email", () => {
  assert.deepEqual(parseErpMemberLookup({ appUid: " u1 ", erpMemberId: "e1" }), {
    ok: true,
    lookup: { appUid: "u1", erpMemberId: "e1" },
  });
  // The email before the edit finds the member, not the new one.
  assert.deepEqual(
    parseErpMemberLookup({ email: "new@x.co", previousEmail: "Old@X.co" }),
    { ok: true, lookup: { email: "old@x.co" } }
  );
  assert.equal(parseErpMemberLookup({}).ok, false);
});

test("an ERP edit keeps blank fields and normalises the rest", () => {
  const parsed = parseErpMemberChanges({
    name: " Asha Rao ",
    email: "Asha@Example.com",
    phone: "9876543210",
    password: "",
    photoUrl: "",
    planLabel: "Gym - Quarterly",
    joinDate: "2026-12-01",
    expiryDate: "2027-03-31",
    status: "Frozen",
    gender: "Female",
    goal: "build_muscle",
    heightCm: "165",
    emergencyContact: "Ravi 9999999999",
    erpGymId: "gym-1",
  });
  assert.equal(parsed.ok, true);
  if (!parsed.ok) return;
  const c = parsed.changes;
  assert.equal(c.name, "Asha Rao");
  assert.equal(c.email, "asha@example.com");
  assert.equal(c.phone, "+919876543210");
  assert.equal(c.password, undefined);
  assert.equal(c.photoUrl, undefined);
  assert.equal(c.planLabel, "Gym - Quarterly");
  assert.equal(c.joinedAt?.toISOString(), "2026-11-30T18:30:00.000Z");
  assert.equal(c.expiryDate?.toISOString(), "2027-03-31T18:29:59.999Z");
  assert.equal(c.membershipStatus, "suspended");
  assert.equal(c.gender, "Female");
  assert.equal(c.goal, "build_muscle");
  assert.equal(c.heightCm, 165);
  assert.deepEqual(c.emergencyContact, {
    name: "Ravi 9999999999",
    relationship: "",
    phone: "",
  });
  assert.equal(c.erpGymId, "gym-1");
});

test("an ERP edit with only some fields changes only those", () => {
  const parsed = parseErpMemberChanges({ status: "Active", expiryDate: "2027-01-01" });
  assert.equal(parsed.ok, true);
  if (!parsed.ok) return;
  assert.deepEqual(Object.keys(parsed.changes).sort(), ["expiryDate", "membershipStatus"]);
});

test("an ERP edit rejects bad values instead of dropping them", () => {
  assert.equal(parseErpMemberChanges({ email: "not-an-email" }).ok, false);
  assert.equal(parseErpMemberChanges({ phone: "123" }).ok, false);
  assert.equal(parseErpMemberChanges({ password: "12345" }).ok, false);
  assert.equal(parseErpMemberChanges({ password: "x".repeat(129) }).ok, false);
  assert.equal(parseErpMemberChanges({ heightCm: 400 }).ok, false);
  assert.equal(parseErpMemberChanges({ goal: "fly" }).ok, false);
  assert.equal(parseErpMemberChanges({ expiryDate: "someday" }).ok, false);
  assert.equal(parseErpMemberChanges({ joinDate: "not-a-date" }).ok, false);
  assert.equal(parseErpMemberChanges({ joinDate: "2026-02-30" }).ok, false);
  assert.equal(parseErpDate("2026-12-30", "start")?.toISOString(), "2026-12-29T18:30:00.000Z");
  assert.equal(parseErpDate("2026-12-30", "end")?.toISOString(), "2026-12-30T18:29:59.999Z");
  assert.equal(parseErpDate("2026-02-30", "end"), null);
  assert.equal(parseErpDate("", "start"), null);
  const cleared = parseErpMemberChanges({ photoUrl: null });
  assert.equal(cleared.ok && cleared.changes.photoUrl, null);
  const kept = parseErpMemberChanges({ photoUrl: "" });
  assert.equal(kept.ok && "photoUrl" in kept.changes, false);
  const withPassword = parseErpMemberChanges({ password: "secret12" });
  assert.equal(withPassword.ok && withPassword.changes.password, "secret12");
});
