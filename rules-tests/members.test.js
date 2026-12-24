import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import {
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';
import {
  asAdmin,
  asAnon,
  asClaimless,
  asMember,
  asTrainer,
  createTestEnv,
  seed,
} from './helpers.js';

let env;

beforeAll(async () => {
  env = await createTestEnv();
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, (db) =>
    setDoc(doc(db, 'members/member-1'), {
      name: 'Asha',
      membershipStatus: 'active',
      expiryDate: new Date('2027-01-01'),
      deletedAt: null,
    }),
  );
});

describe('members', () => {
  test('a member reads their own document', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'members/member-1')));
  });

  test('a member cannot read somebody else', async () => {
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'members/member-1')),
    );
  });

  test('staff read any member', async () => {
    await assertSucceeds(getDoc(doc(asTrainer(env), 'members/member-1')));
    await assertSucceeds(getDoc(doc(asAdmin(env), 'members/member-1')));
  });

  test('nobody signed out reads anything', async () => {
    await assertFails(getDoc(doc(asAnon(env), 'members/member-1')));
  });

  test('a member updates their photoUrl and settings, but cannot edit name/phone/email/emergencyContact', async () => {
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        photoUrl: 'https://example.com/avatar.jpg',
        updatedAt: new Date(),
      }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), { name: 'Asha K' }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), { phone: '+919999999999' }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), { email: 'new@example.com' }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        emergencyContact: { name: 'Priya', relationship: 'Sister', phone: '123' },
      }),
    );
  });

  test('a member cannot mark their own account deleted', async () => {
    // Only deleteOwnAccount (Admin SDK) writes deletedAt; a member setting
    // it themselves could hide from staff lists without closing anything.
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        deletedAt: new Date(),
      }),
    );
  });

  test('a member cannot extend their own membership', async () => {
    // The whole point of the protected-field rule.
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        expiryDate: new Date('2030-01-01'),
      }),
    );
  });

  test('a member cannot change their own membership status', async () => {
    // Must differ from the seeded value. The rule denies a *change*, and
    // affectedKeys() does not report a key written back as-is, so writing
    // 'active' over 'active' is a no-op the rules allow -- and the test
    // would fail on a rule that is behaving correctly.
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        membershipStatus: 'lapsed',
      }),
    );
  });

  test('a member cannot smuggle a protected field alongside a legal one', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        name: 'Asha K',
        expiryDate: new Date('2030-01-01'),
      }),
    );
  });

  test('a member cannot rewrite their own audit trail', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        createdBy: 'somebody-else',
      }),
    );
  });

  test('a member cannot stamp updatedBy or deletedBy on themselves', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        name: 'Asha K',
        updatedBy: 'admin-1',
      }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        deletedBy: 'member-1',
      }),
    );
  });

  test('a profile photo update without updatedBy still succeeds', async () => {
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        photoUrl: 'https://example.com/a.jpg',
        updatedAt: new Date(),
      }),
    );
  });

  test('an admin edit may stamp updatedBy', async () => {
    await assertSucceeds(
      updateDoc(doc(asAdmin(env), 'members/member-1'), {
        trainerId: 'trainer-1',
        trainerName: 'Coach',
        updatedBy: 'admin-1',
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot soft delete themselves out of the roll', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), {
        deletedAt: new Date(),
      }),
    );
  });

  test('an app admin cannot set membership: the ERP owns it', async () => {
    await assertFails(
      updateDoc(doc(asAdmin(env), 'members/member-1'), {
        membershipStatus: 'lapsed',
        expiryDate: new Date('2020-01-01'),
      }),
    );
  });

  test('an app admin cannot edit a gym member\'s identity or profile', async () => {
    for (const patch of [
      { name: 'Renamed' },
      { email: 'new@example.com' },
      { phone: '+919876543210' },
      { photoUrl: 'https://example.com/p.jpg' },
      { planLabel: 'Annual' },
      { emergencyContact: null },
      { heightCm: 170 },
      { deletedAt: new Date() },
    ]) {
      await assertFails(updateDoc(doc(asAdmin(env), 'members/member-1'), patch));
    }
  });

  test('an app admin still edits trainer and admin profiles', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'members/trainer-9'), {
        name: 'Coach',
        role: 'trainer',
        deletedAt: null,
      }),
    );
    await assertSucceeds(
      updateDoc(doc(asAdmin(env), 'members/trainer-9'), {
        name: 'Coach Vikram',
        phone: '+919876543210',
        bio: 'Strength',
        specialty: 'Powerlifting',
      }),
    );
  });

  test('a trainer cannot set membership', async () => {
    // Trainers read the roll; they do not sell memberships.
    await assertFails(
      updateDoc(doc(asTrainer(env), 'members/member-1'), {
        membershipStatus: 'active',
      }),
    );
  });

  test('a self sign-up cannot create its own profile', async () => {
    // Members are created only by an admin. A token from the Auth REST
    // API, with no claim and no document, writes nothing.
    await assertFails(
      setDoc(doc(asClaimless(env, 'new-1'), 'members/new-1'), {
        name: 'New person',
      }),
    );
    await assertFails(
      setDoc(
        doc(asClaimless(env, 'new-3'), 'members/new-3'),
        { name: 'New', email: 'a@b.co', updatedAt: new Date() },
        { merge: true },
      ),
    );
  });

  test('a member with a claim cannot create a profile either', async () => {
    await assertFails(
      setDoc(doc(asMember(env, 'member-5'), 'members/member-5'), {
        name: 'Second me',
      }),
    );
  });

  test('an admin creates a member', async () => {
    await assertSucceeds(
      setDoc(doc(asAdmin(env), 'members/member-6'), { name: 'Made by admin' }),
    );
  });

  test('a self sign-up reads nothing a member can read', async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'exercises/ex-1'), { name: 'Squat' });
      await setDoc(doc(db, 'events/evt-1'), { title: 'Run' });
      await setDoc(doc(db, 'class_sessions/s-1'), { classTitle: 'Bell' });
    });
    const stranger = asClaimless(env, 'new-7');
    await assertFails(getDoc(doc(stranger, 'exercises/ex-1')));
    await assertFails(getDoc(doc(stranger, 'events/evt-1')));
    await assertFails(getDoc(doc(stranger, 'class_sessions/s-1')));
  });

  test('a self sign-up cannot log a workout or RSVP', async () => {
    const { addDoc, collection } = await import('firebase/firestore');
    const stranger = asClaimless(env, 'new-8');
    await assertFails(
      addDoc(collection(stranger, 'completion_logs'), {
        memberId: 'new-8',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      }),
    );
    await assertFails(
      setDoc(doc(stranger, 'event_rsvps/evt-1_new-8'), {
        eventId: 'evt-1',
        memberId: 'new-8',
      }),
    );
  });

  test('an older account with a document but no claim still signs in', async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'members/legacy-1'), { name: 'Old', deletedAt: null });
      await setDoc(doc(db, 'exercises/ex-1'), { name: 'Squat' });
    });
    await assertSucceeds(getDoc(doc(asClaimless(env, 'legacy-1'), 'exercises/ex-1')));
    await assertSucceeds(getDoc(doc(asClaimless(env, 'legacy-1'), 'members/legacy-1')));
  });

  test('nobody reads or writes an invite marker', async () => {
    await seed(env, (db) => setDoc(doc(db, 'member_invites/member-1'), { createdBy: 'admin-1' }));
    await assertFails(getDoc(doc(asMember(env), 'member_invites/member-1')));
    await assertFails(getDoc(doc(asAdmin(env), 'member_invites/member-1')));
    await assertFails(setDoc(doc(asAdmin(env), 'member_invites/x'), { createdBy: 'a' }));
  });

  test('a member clears their own password flag but cannot set it', async () => {
    await seed(env, (db) =>
      updateDoc(doc(db, 'members/member-1'), { mustChangePassword: true }),
    );
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'members/member-1'), { mustChangePassword: false }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'members/member-1'), { mustChangePassword: true }),
    );
  });

  test('a new sign-in cannot create somebody else', async () => {
    await assertFails(
      setDoc(doc(asClaimless(env, 'new-1'), 'members/member-9'), {
        name: 'Not mine',
      }),
    );
  });

  test('a new sign-in cannot hand itself a membership', async () => {
    await assertFails(
      setDoc(doc(asClaimless(env, 'new-2'), 'members/new-2'), {
        name: 'Chancer',
        membershipStatus: 'active',
        expiryDate: new Date('2030-01-01'),
      }),
    );
  });

  test('nobody deletes a member document from a client, admins included', async () => {
    const { deleteDoc } = await import('firebase/firestore');
    await assertFails(deleteDoc(doc(asMember(env), 'members/member-1')));
    await assertFails(deleteDoc(doc(asTrainer(env), 'members/member-1')));
    await assertFails(deleteDoc(doc(asAdmin(env), 'members/member-1')));
  });

  test('a lapsed member cannot complete workouts, RSVP, or book a class', async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'members/lapsed-1'), {
        name: 'Lapsed',
        membershipStatus: 'lapsed',
        expiryDate: new Date('2020-01-01'),
        deletedAt: null,
      });
      await setDoc(doc(db, 'assigned_plans/plan-lapsed'), {
        memberId: 'lapsed-1',
        title: 'Push',
        exercises: [],
        currentIndex: 0,
        status: 'active',
        deletedAt: null,
      });
    });

    const lapsed = asMember(env, 'lapsed-1');
    const { addDoc, collection } = await import('firebase/firestore');

    await assertFails(
      updateDoc(doc(lapsed, 'assigned_plans/plan-lapsed'), {
        currentIndex: 1,
        status: 'active',
        updatedAt: new Date(),
      }),
    );
    await assertFails(
      addDoc(collection(lapsed, 'completion_logs'), {
        memberId: 'lapsed-1',
        assignedPlanId: 'plan-lapsed',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      }),
    );
    await assertFails(
      setDoc(doc(lapsed, 'event_rsvps/evt-1_lapsed-1'), {
        eventId: 'evt-1',
        memberId: 'lapsed-1',
      }),
    );
    await assertFails(
      setDoc(doc(lapsed, 'bookings/session-1_lapsed-1'), {
        sessionId: 'session-1',
        memberId: 'lapsed-1',
        status: 'booked',
        position: 0,
      }),
    );
  });

  test('a member completes one-time onboarding once, then cannot edit body/goal fields afterward', async () => {
    const db = asMember(env);
    // First-time onboarding succeeds when profileCompletedAt was null.
    await assertSucceeds(
      updateDoc(doc(db, 'members/member-1'), {
        goal: 'build_muscle',
        heightCm: 175,
        currentWeight: 72.5,
        preferredUnit: 'lb',
        themeMode: 'light',
        notificationPrefs: {
          reminders: true,
          announcements: false,
          leaderboard: true,
        },
        notificationsEnabled: true,
        showOnLeaderboard: true,
        profileCompletedAt: new Date(),
        updatedAt: new Date(),
      }),
    );
    // Once profileCompletedAt is set, goal/height/weight are locked for the member.
    await assertFails(
      updateDoc(doc(db, 'members/member-1'), { goal: 'lose_weight' }),
    );
    await assertFails(
      updateDoc(doc(db, 'members/member-1'), { heightCm: 180 }),
    );
    await assertFails(
      updateDoc(doc(db, 'members/member-1'), { currentWeight: 80 }),
    );
    // Settings preferences remain editable.
    await assertSucceeds(
      updateDoc(doc(db, 'members/member-1'), {
        themeMode: 'dark',
        preferredUnit: 'kg',
        showOnLeaderboard: false,
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot edit staff-owned v2 fields or invalid enum values', async () => {
    const db = asMember(env);
    for (const bad of [
      { memberNumber: 9999 },
      { planLabel: 'Lifetime VIP' },
      { referralCode: 'FREE100' },
      { trainerId: 'trainer-1' },
      { trainerName: 'Coach' },
      { role: 'admin' },
      { unknownField: 'hack' },
      { preferredUnit: 'stone' },
      { themeMode: 'neon' },
      { showOnLeaderboard: 'yes' },
      { emergencyContact: { name: 'A', hack: true } },
      { notificationPrefs: { reminders: true, extra: false } },
    ]) {
      await assertFails(updateDoc(doc(db, 'members/member-1'), bad));
    }
  });

  test('nobody reads or writes config/counters from a client', async () => {
    await seed(env, (db) => setDoc(doc(db, 'config/counters'), { memberNumber: 1005 }));
    await assertFails(getDoc(doc(asMember(env), 'config/counters')));
    await assertFails(getDoc(doc(asAdmin(env), 'config/counters')));
    await assertFails(setDoc(doc(asAdmin(env), 'config/counters'), { memberNumber: 1 }));
  });
});
