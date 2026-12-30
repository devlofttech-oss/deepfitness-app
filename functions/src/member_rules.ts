/**
 * Pure helper rules for member provisioning, identifiers, and public display.
 * Kept free of Firebase so every rule is unit-tested with `node --test`.
 */

/** Base offset before the first member number (`1001`). */
export const INITIAL_MEMBER_NUMBER_BASE = 1000;

/**
 * Whether an Auth user created by `onCreate` was provisioned by an admin
 * (`member_invites/{uid}`) or predates the invite marker (`members/{uid}`).
 */
export function isProvisionedAccount(state: {
  hasInvite: boolean;
  hasMemberDoc: boolean;
}): boolean {
  return state.hasInvite || state.hasMemberDoc;
}

/** Only an admin may call `createMember`. */
export function canCreateMemberRole(role: unknown): boolean {
  return role === "admin";
}

/** Goal keys stored on `members.goal`. Same set as the app's body step. */
export const MEMBER_GOALS = [
  "lose_weight",
  "build_muscle",
  "get_stronger",
  "stay_active",
] as const;

export type MemberGoalKey = (typeof MEMBER_GOALS)[number];

export const BODY_HEIGHT_CM_MIN = 80;
export const BODY_HEIGHT_CM_MAX = 250;
export const BODY_WEIGHT_KG_MIN = 25;
export const BODY_WEIGHT_KG_MAX = 300;

/** Body details the admin enters so the member skips the in-app setup screen. */
export type MemberBodyProfile = {
  goal: MemberGoalKey;
  heightCm: number;
  weightKg: number;
  preferredUnit: "kg" | "lb";
};

function finiteNumber(value: unknown): number | null {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string" && value.trim() !== "") {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  return null;
}

/**
 * Checks the body step of member setup. Weight is always kilograms.
 * `preferredUnit` is only how the app displays it.
 */
export function parseMemberBodyProfile(raw: {
  goal?: unknown;
  heightCm?: unknown;
  weight?: unknown;
  preferredUnit?: unknown;
}): { ok: true; profile: MemberBodyProfile } | { ok: false; message: string } {
  const goal = typeof raw.goal === "string" ? raw.goal.trim() : "";
  if (!(MEMBER_GOALS as readonly string[]).includes(goal)) {
    return {
      ok: false,
      message:
        "Choose a goal: lose weight, build muscle, get stronger, or stay active.",
    };
  }

  const heightCm = finiteNumber(raw.heightCm);
  if (
    heightCm == null ||
    heightCm < BODY_HEIGHT_CM_MIN ||
    heightCm > BODY_HEIGHT_CM_MAX
  ) {
    return { ok: false, message: "Height must be between 80 and 250 cm." };
  }

  const weightKg = finiteNumber(raw.weight);
  if (
    weightKg == null ||
    weightKg < BODY_WEIGHT_KG_MIN ||
    weightKg > BODY_WEIGHT_KG_MAX
  ) {
    return { ok: false, message: "Weight must be between 25 and 300 kg." };
  }

  const unit =
    raw.preferredUnit == null || raw.preferredUnit === ""
      ? "kg"
      : String(raw.preferredUnit);
  if (unit !== "kg" && unit !== "lb") {
    return { ok: false, message: "Weight unit must be kg or lb." };
  }

  return {
    ok: true,
    profile: {
      goal: goal as MemberGoalKey,
      heightCm,
      weightKg,
      preferredUnit: unit,
    },
  };
}

/** Allocates the next sequential member number from `config/counters.memberNumber`. */
export function nextMemberNumber(current: unknown): number {
  const n =
    typeof current === "number" && Number.isFinite(current)
      ? Math.trunc(current)
      : 0;
  return (n > 0 ? n : INITIAL_MEMBER_NUMBER_BASE) + 1;
}

/**
 * Builds a unique, human-friendly referral code from the member's first name
 * and allocated member number (e.g. `ARJUN1042`).
 */
export function buildReferralCode(name: string, memberNumber: number): string {
  const firstWord = name.trim().split(/\s+/)[0] ?? "";
  const letters = firstWord.replace(/[^a-zA-Z]/g, "").toUpperCase().slice(0, 6);
  const prefix = letters.length >= 2 ? letters : "DF";
  return `${prefix}${memberNumber}`;
}

/**
 * Derives a membership plan label from an explicit staff label or the length
 * between `joinedAt` and `expiryDate` when `planLabel` is missing.
 */
export function derivePlanLabel(
  explicitLabel: unknown,
  joinedAtMs: number | null,
  expiryAtMs: number | null
): string | null {
  if (typeof explicitLabel === "string" && explicitLabel.trim().length > 0) {
    return explicitLabel.trim();
  }
  if (
    joinedAtMs == null ||
    expiryAtMs == null ||
    !Number.isFinite(joinedAtMs) ||
    !Number.isFinite(expiryAtMs) ||
    expiryAtMs <= joinedAtMs
  ) {
    return null;
  }
  const days = (expiryAtMs - joinedAtMs) / 86_400_000;
  if (days >= 330) return "Annual";
  if (days >= 160) return "Half-Yearly";
  if (days >= 75) return "Quarterly";
  if (days >= 20) return "Monthly";
  return "Pass";
}

/**
 * Formats a member's full name as first name plus surname initial for the
 * leaderboard (`"Meera Krishnan"` -> `"Meera K."`).
 */
export function leaderboardDisplayName(fullName: unknown): string {
  const parts = String(fullName ?? "")
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  if (parts.length === 0) return "Member";
  if (parts.length === 1) return parts[0];
  const lastInitial = parts[parts.length - 1][0]?.toUpperCase() ?? "";
  return lastInitial ? `${parts[0]} ${lastInitial}.` : parts[0];
}

/** The public card `staff_directory/{uid}` mirrors from a trainer/admin doc. */
export interface StaffCard {
  name: string;
  phone: string | null;
  whatsapp: string | null;
  photoUrl: string | null;
  role: "trainer" | "admin";
  bio: string | null;
  specialty: string | null;
}

/** Card for a live trainer/admin `members/{uid}` doc; null for anyone else. */
export function staffCardFrom(
  data: Record<string, unknown> | undefined
): StaffCard | null {
  if (!data || data.deletedAt != null) return null;
  const role = data.role;
  if (role !== "trainer" && role !== "admin") return null;
  const bio = typeof data.bio === "string" ? data.bio.trim() : "";
  const specialty = typeof data.specialty === "string" ? data.specialty.trim() : "";
  return {
    name: String(data.name ?? "").trim(),
    phone: typeof data.phone === "string" ? data.phone : null,
    whatsapp:
      typeof data.whatsapp === "string"
        ? data.whatsapp
        : typeof data.phone === "string"
          ? data.phone
          : null,
    photoUrl: typeof data.photoUrl === "string" ? data.photoUrl : null,
    role,
    bio: bio || null,
    specialty: specialty || null,
  };
}

/** True when two staff cards show the same thing. */
export function sameStaffCard(
  a: Partial<StaffCard> | null | undefined,
  b: StaffCard
): boolean {
  if (!a) return false;
  return (
    a.name === b.name &&
    (a.phone ?? null) === b.phone &&
    (a.whatsapp ?? null) === b.whatsapp &&
    (a.photoUrl ?? null) === b.photoUrl &&
    a.role === b.role &&
    (a.bio ?? null) === b.bio &&
    (a.specialty ?? null) === b.specialty
  );
}

/** Milliseconds from a Firestore Timestamp, Date or number; null otherwise. */
export function millisOf(value: unknown): number | null {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (value instanceof Date) return value.getTime();
  if (
    value != null &&
    typeof (value as { toMillis?: unknown }).toMillis === "function"
  ) {
    return (value as { toMillis: () => number }).toMillis();
  }
  return null;
}

export interface BackfillDoc {
  id: string;
  data: Record<string, unknown>;
}

export interface MemberBackfillPlan {
  /** Field patches per `members/{id}`; only missing fields are filled. */
  patches: { id: string; patch: Record<string, unknown> }[];
  /** Value `config/counters.memberNumber` must hold afterwards. */
  counter: number;
}

function validMemberNumber(value: unknown): number | null {
  return typeof value === "number" && Number.isInteger(value) && value > 0
    ? value
    : null;
}

/**
 * Plans the one-off backfill of `memberNumber`, `referralCode` and `planLabel`
 * on member docs created before `createMember` allocated them.
 *
 * Only live `role: member` docs are touched, and only fields that are missing:
 * existing numbers and codes are never rewritten. New numbers are handed out
 * in `joinedAt` order (then id) above both the stored counter and the highest
 * number already in use, so nothing collides with `createMember`.
 */
export function planMemberBackfill(
  members: BackfillDoc[],
  storedCounter: unknown
): MemberBackfillPlan {
  const live = members.filter(
    (m) => m.data.deletedAt == null && m.data.role === "member"
  );

  let counter = validMemberNumber(storedCounter) ?? 0;
  for (const m of members) {
    const n = validMemberNumber(m.data.memberNumber);
    if (n != null && n > counter) counter = n;
  }

  const ordered = [...live].sort((a, b) => {
    const ja = millisOf(a.data.joinedAt) ?? Number.MAX_SAFE_INTEGER;
    const jb = millisOf(b.data.joinedAt) ?? Number.MAX_SAFE_INTEGER;
    return ja !== jb ? ja - jb : a.id.localeCompare(b.id);
  });

  const patches: MemberBackfillPlan["patches"] = [];
  for (const m of ordered) {
    const patch: Record<string, unknown> = {};

    let number = validMemberNumber(m.data.memberNumber);
    if (number == null) {
      counter = nextMemberNumber(counter);
      number = counter;
      patch.memberNumber = number;
    }

    const code = m.data.referralCode;
    if (typeof code !== "string" || code.trim().length === 0) {
      patch.referralCode = buildReferralCode(String(m.data.name ?? ""), number);
    }

    const label = m.data.planLabel;
    if (typeof label !== "string" || label.trim().length === 0) {
      const derived = derivePlanLabel(
        null,
        millisOf(m.data.joinedAt),
        millisOf(m.data.expiryDate)
      );
      if (derived != null) patch.planLabel = derived;
    }

    if (Object.keys(patch).length > 0) patches.push({ id: m.id, patch });
  }

  return { patches, counter };
}

export interface StaffDirectoryPlan {
  upserts: { id: string; card: StaffCard }[];
  removals: string[];
}

/**
 * Plans the one-off sync of `staff_directory` from `members`: a card for every
 * live trainer/admin that is missing or stale, and removal of cards whose
 * member is gone or no longer staff.
 */
export function planStaffDirectoryBackfill(
  members: BackfillDoc[],
  directory: BackfillDoc[]
): StaffDirectoryPlan {
  const existing = new Map(directory.map((d) => [d.id, d.data]));
  const staffIds = new Set<string>();
  const upserts: StaffDirectoryPlan["upserts"] = [];

  for (const m of members) {
    const card = staffCardFrom(m.data);
    if (!card) continue;
    staffIds.add(m.id);
    if (!sameStaffCard(existing.get(m.id) as Partial<StaffCard>, card)) {
      upserts.push({ id: m.id, card });
    }
  }

  const removals = directory
    .map((d) => d.id)
    .filter((id) => !staffIds.has(id));
  return { upserts, removals };
}

/**
 * The trainer a new `assigned_plans` doc links its member to (§9.2b): the
 * coach picked in the assigner (`coachId`), else whoever assigned it
 * (`assignedBy`). Only a live trainer/admin can become a trainer, and only a
 * live member is relinked. Null when nothing should change, including when
 * the member already points at that coach under the same name.
 */
export function trainerLinkFrom(
  plan: Record<string, unknown>,
  coach: BackfillDoc | null,
  member: Record<string, unknown> | undefined
): { trainerId: string; trainerName: string } | null {
  const pick = (v: unknown) => (typeof v === "string" ? v.trim() : "");
  const coachId = pick(plan.coachId) || pick(plan.assignedBy);
  if (!coachId || !coach || coach.id !== coachId) return null;

  const card = staffCardFrom(coach.data);
  if (!card) return null;
  if (!member || member.deletedAt != null || member.role !== "member") {
    return null;
  }

  const trainerName = card.name || "your trainer";
  if (member.trainerId === coachId && member.trainerName === trainerName) {
    return null;
  }
  return { trainerId: coachId, trainerName };
}

export interface LoginUpdate {
  uid: string;
  /** New sign-in email, trimmed and lower-cased; absent keeps the current. */
  email?: string;
  /** New password; absent keeps the current. Never stored or logged. */
  password?: string;
  /** Send the member to "choose your own password" at next sign-in. */
  requirePasswordChange: boolean;
}

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/**
 * Validates an admin's `updateMemberLogin` request. At least one of email
 * or password must change. Passwords follow `createMember`: six characters
 * at least (Firebase's own floor), 128 at most.
 */
export function parseLoginUpdate(
  raw: unknown
): { ok: true; update: LoginUpdate } | { ok: false; message: string } {
  const data = (raw ?? {}) as Record<string, unknown>;
  const uid = typeof data.uid === "string" ? data.uid.trim() : "";
  if (!uid) return { ok: false, message: "Pick a member." };

  let email: string | undefined;
  if (data.email != null && String(data.email).trim() !== "") {
    email = String(data.email).trim().toLowerCase();
    if (!EMAIL_PATTERN.test(email)) {
      return { ok: false, message: "Enter a valid email address." };
    }
  }

  let password: string | undefined;
  if (data.password != null && String(data.password) !== "") {
    password = String(data.password);
    if (password.length < 6) {
      return { ok: false, message: "Choose a password of at least six characters." };
    }
    if (password.length > 128) {
      return { ok: false, message: "That password is too long." };
    }
  }

  if (!email && !password) {
    return { ok: false, message: "Change the email, the password, or both." };
  }

  return {
    ok: true,
    update: {
      uid,
      ...(email ? { email } : {}),
      ...(password ? { password } : {}),
      requirePasswordChange:
        password != null && data.requirePasswordChange !== false,
    },
  };
}

/**
 * Normalises a phone number to E.164. A bare 10-digit number (or one with a
 * leading 0) is taken as Indian. Blank gives `undefined`; anything else that
 * is not a phone number gives `null`.
 */
export function toE164(raw: unknown): string | undefined | null {
  const trimmed = typeof raw === "string" ? raw.trim() : "";
  if (!trimmed) return undefined;
  const cleaned = trimmed.replace(/[\s\-()]/g, "");
  if (/^\+[1-9]\d{6,14}$/.test(cleaned)) return cleaned;
  if (/^\d{10}$/.test(cleaned)) return `+91${cleaned}`;
  if (/^0\d{10}$/.test(cleaned)) return `+91${cleaned.slice(1)}`;
  return null;
}

/** The app's `membershipStatus` values. */
export type AppMembershipStatus = "active" | "lapsed" | "suspended";

/**
 * Maps an ERP member `status` onto the app's `membershipStatus`:
 * Active -> active, Frozen -> suspended, Expired -> lapsed. Anything else
 * (blank, or a status the app has no word for) leaves the app as it is.
 */
export function appStatusFromErp(raw: unknown): AppMembershipStatus | null {
  switch (typeof raw === "string" ? raw.trim().toLowerCase() : "") {
    case "active":
      return "active";
    case "frozen":
      return "suspended";
    case "expired":
      return "lapsed";
    default:
      return null;
  }
}

/** Which app member an ERP request is about. */
export interface ErpMemberLookup {
  /** `members/{uid}` in the app, as the ERP stored it (`appUid`). */
  appUid?: string;
  /** The ERP's own member document id, stored on the app doc. */
  erpMemberId?: string;
  /** Sign-in email before this change, for members linked by neither id. */
  email?: string;
}

/** The fields an ERP edit may change on an app member. Absent = unchanged. */
export interface ErpMemberChanges {
  name?: string;
  email?: string;
  phone?: string;
  /** New password. Never stored or logged. */
  password?: string;
  /** New photo; `null` removes it (sent only when the ERP removed it). */
  photoUrl?: string | null;
  planLabel?: string | null;
  joinedAt?: Date;
  expiryDate?: Date;
  membershipStatus?: AppMembershipStatus;
  gender?: string | null;
  goal?: MemberGoalKey;
  heightCm?: number;
  emergencyContact?: { name: string; relationship: string; phone: string } | null;
  erpGymId?: string;
}

const DATE_ONLY_PATTERN = /^\d{4}-\d{2}-\d{2}$/;

/**
 * Parses a date string from the ERP. Date-only `YYYY-MM-DD` values are
 * interpreted in IST (`+05:30`): `"start"` gives 00:00:00.000 IST (for
 * joining dates) and `"end"` gives 23:59:59.999 IST (for expiry dates, so a
 * member stays active through the full expiry day).
 * Full ISO timestamps are parsed as-is.
 */
export function parseErpDate(
  raw: unknown,
  boundary: "start" | "end" = "start"
): Date | null {
  if (typeof raw !== "string") return null;
  const s = raw.trim();
  if (!s) return null;
  if (DATE_ONLY_PATTERN.test(s)) {
    const [y, m, d] = s.split("-").map(Number);
    const check = new Date(Date.UTC(y, m - 1, d));
    if (
      check.getUTCFullYear() !== y ||
      check.getUTCMonth() !== m - 1 ||
      check.getUTCDate() !== d
    ) {
      return null;
    }
    const suffix = boundary === "end" ? "T23:59:59.999+05:30" : "T00:00:00.000+05:30";
    const parsed = new Date(`${s}${suffix}`);
    return Number.isNaN(parsed.getTime()) ? null : parsed;
  }
  const parsed = new Date(s);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

function trimmed(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** Reads which member an ERP update or delete is about. */
export function parseErpMemberLookup(
  raw: unknown
): { ok: true; lookup: ErpMemberLookup } | { ok: false; message: string } {
  const data = (raw ?? {}) as Record<string, unknown>;
  const appUid = trimmed(data.appUid);
  const erpMemberId = trimmed(data.erpMemberId);
  const email = (trimmed(data.previousEmail) || trimmed(data.email)).toLowerCase();
  if (!appUid && !erpMemberId && !email) {
    return { ok: false, message: "Say which member: appUid, erpMemberId or email." };
  }
  return {
    ok: true,
    lookup: {
      ...(appUid ? { appUid } : {}),
      ...(erpMemberId ? { erpMemberId } : {}),
      ...(email ? { email } : {}),
    },
  };
}

/**
 * Validates an ERP member edit. Blank fields are left alone, so the ERP can
 * send its whole form every time. A field that is present but wrong is an
 * error, never silently dropped.
 */
export function parseErpMemberChanges(
  raw: unknown
): { ok: true; changes: ErpMemberChanges } | { ok: false; message: string } {
  const data = (raw ?? {}) as Record<string, unknown>;
  const changes: ErpMemberChanges = {};

  const name = trimmed(data.name);
  if (name) changes.name = name;

  const email = trimmed(data.email).toLowerCase();
  if (email) {
    if (!EMAIL_PATTERN.test(email)) {
      return { ok: false, message: "Enter a valid email address." };
    }
    changes.email = email;
  }

  const phone = toE164(data.phone);
  if (phone === null) {
    return {
      ok: false,
      message: "Enter a valid 10-digit mobile number or +country format.",
    };
  }
  if (phone) changes.phone = phone;

  if (data.password != null && String(data.password) !== "") {
    const password = String(data.password);
    if (password.length < 6) {
      return { ok: false, message: "Choose a password of at least six characters." };
    }
    if (password.length > 128) {
      return { ok: false, message: "That password is too long." };
    }
    changes.password = password;
  }

  // Blank keeps the photo: the member may have set one in the app. Only an
  // explicit null, sent when the ERP removed its photo, clears it.
  if (data.photoUrl === null) {
    changes.photoUrl = null;
  } else {
    const photoUrl = trimmed(data.photoUrl);
    if (photoUrl) changes.photoUrl = photoUrl;
  }

  if (data.planLabel !== undefined) {
    changes.planLabel = trimmed(data.planLabel) || null;
  }

  const joinDate = trimmed(data.joinDate);
  if (joinDate) {
    const parsed = parseErpDate(joinDate, "start");
    if (!parsed) {
      return { ok: false, message: "The joining date is not a date." };
    }
    changes.joinedAt = parsed;
  }

  const expiry = trimmed(data.expiryDate);
  if (expiry) {
    const parsed = parseErpDate(expiry, "end");
    if (!parsed) {
      return { ok: false, message: "The expiry date is not a date." };
    }
    changes.expiryDate = parsed;
  }

  const status = appStatusFromErp(data.status);
  if (status) changes.membershipStatus = status;

  if (data.gender !== undefined) {
    changes.gender = trimmed(data.gender) || null;
  }

  const goal = trimmed(data.goal);
  if (goal) {
    if (!(MEMBER_GOALS as readonly string[]).includes(goal)) {
      return { ok: false, message: "That is not a known goal." };
    }
    changes.goal = goal as MemberGoalKey;
  }

  if (data.heightCm != null && data.heightCm !== "") {
    const heightCm = finiteNumber(data.heightCm);
    if (
      heightCm == null ||
      heightCm < BODY_HEIGHT_CM_MIN ||
      heightCm > BODY_HEIGHT_CM_MAX
    ) {
      return { ok: false, message: "Height must be between 80 and 250 cm." };
    }
    changes.heightCm = heightCm;
  }

  if (data.emergencyContact !== undefined) {
    const contact = trimmed(data.emergencyContact);
    changes.emergencyContact = contact
      ? { name: contact, relationship: "", phone: "" }
      : null;
  }

  const erpGymId = trimmed(data.erpGymId);
  if (erpGymId) changes.erpGymId = erpGymId;

  return { ok: true, changes };
}
