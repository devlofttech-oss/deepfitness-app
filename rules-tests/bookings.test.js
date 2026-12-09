import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  runTransaction,
  setDoc,
  updateDoc,
} from 'firebase/firestore';
import {
  asAdmin,
  asMember,
  asTrainer,
  createTestEnv,
  seed,
} from './helpers.js';

// Skipped when testing firestore.transition.rules, whose booking rules
// are the pre-lockdown ones covered by transition-bookings.test.js.
const transition = (process.env.RULES_FILE ?? '').includes('transition');

let env;

beforeAll(async () => {
  env = await createTestEnv();
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, async (db) => {
    await setDoc(doc(db, 'class_sessions/session-1'), {
      classId: 'class-1',
      capacity: 2,
      bookedCount: 0,
      waitlistCount: 0,
      startsAt: new Date('2027-01-01'),
      deletedAt: null,
    });
  });
});

describe.skipIf(transition)('class sessions', () => {
  test('a member reads the timetable', async () => {
    await assertSucceeds(
      getDoc(doc(asMember(env), 'class_sessions/session-1')),
    );
  });

  test('a member can no longer move the counters', async () => {
    // Booking runs in the bookSession callable now; a client that writes
    // the counter itself could hand out places that do not exist.
    await assertFails(
      updateDoc(doc(asMember(env), 'class_sessions/session-1'), {
        bookedCount: 1,
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot raise the capacity to let themselves in', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'class_sessions/session-1'), {
        capacity: 99,
      }),
    );
  });

  test('a member cannot move the session', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'class_sessions/session-1'), {
        startsAt: new Date('2027-06-01'),
      }),
    );
  });

  test('staff cannot move the counters from a client either', async () => {
    await assertFails(
      updateDoc(doc(asAdmin(env), 'class_sessions/session-1'), {
        bookedCount: 2,
        updatedAt: new Date(),
      }),
    );
  });

  test('staff still edit a session when the counters stay put', async () => {
    await assertSucceeds(
      updateDoc(doc(asTrainer(env), 'class_sessions/session-1'), {
        instructor: 'Asha',
        updatedAt: new Date(),
      }),
    );
  });

  test('staff create and remove sessions', async () => {
    await assertSucceeds(
      setDoc(doc(asTrainer(env), 'class_sessions/session-2'), {
        classId: 'class-1',
        capacity: 10,
        bookedCount: 0,
        waitlistCount: 0,
        startsAt: new Date('2027-02-01'),
        deletedAt: null,
      }),
    );
    await assertSucceeds(
      deleteDoc(doc(asAdmin(env), 'class_sessions/session-1')),
    );
  });
});

describe.skipIf(transition)('bookings', () => {
  const ownRow = {
    sessionId: 'session-1',
    memberId: 'member-1',
    status: 'booked',
    position: 0,
  };

  test('a member can no longer write a booking themselves', async () => {
    await assertFails(
      setDoc(doc(asMember(env), 'bookings/session-1_member-1'), ownRow),
    );
  });

  test('a member can no longer cancel by writing their own row', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'bookings/session-1_member-1'), ownRow),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'bookings/session-1_member-1'), {
        status: 'cancelled',
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot promote themselves off the waitlist', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'bookings/session-1_member-1'), {
        ...ownRow,
        status: 'waitlisted',
        position: 3,
      }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'bookings/session-1_member-1'), {
        status: 'booked',
        updatedAt: new Date(),
      }),
    );
  });

  test('staff do not write bookings from a client either', async () => {
    // Removing a member goes through removeMemberFromSession, which also
    // promotes the waitlist; a raw write would skip that.
    await seed(env, (db) =>
      setDoc(doc(db, 'bookings/session-1_member-1'), ownRow),
    );
    await assertFails(
      updateDoc(doc(asAdmin(env), 'bookings/session-1_member-1'), {
        status: 'cancelled',
      }),
    );
    await assertFails(
      deleteDoc(doc(asAdmin(env), 'bookings/session-1_member-1')),
    );
  });

  test('a member reads only their own bookings', async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'bookings/session-1_member-9'), {
        ...ownRow,
        memberId: 'member-9',
      });
      await setDoc(doc(db, 'bookings/session-1_member-1'), ownRow);
    });

    await assertFails(
      getDoc(doc(asMember(env), 'bookings/session-1_member-9')),
    );
    await assertSucceeds(
      getDoc(doc(asMember(env), 'bookings/session-1_member-1')),
    );
    await assertSucceeds(
      getDoc(doc(asTrainer(env), 'bookings/session-1_member-9')),
    );
  });

  test('owner and staff read denormalized class metadata written by server', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'bookings/session-1_member-1'), {
        ...ownRow,
        startsAt: new Date('2027-01-01'),
        classId: 'class-1',
        classTitle: 'Kettlebell flow',
        instructor: 'Rohan',
        durationMins: 45,
        category: 'Kettlebell flow',
      }),
    );

    await assertSucceeds(
      getDoc(doc(asMember(env), 'bookings/session-1_member-1')),
    );
    await assertSucceeds(
      getDoc(doc(asTrainer(env), 'bookings/session-1_member-1')),
    );
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'bookings/session-1_member-1')),
    );
  });

  test('the old client booking transaction is refused', async () => {
    // The shape older app builds commit, booking and counter together.
    const db = asMember(env);
    await assertFails(
      runTransaction(db, async (transaction) => {
        const sessionRef = doc(db, 'class_sessions/session-1');
        const snapshot = await transaction.get(sessionRef);
        transaction.set(doc(db, 'bookings/session-1_member-1'), ownRow);
        transaction.update(sessionRef, {
          bookedCount: snapshot.data().bookedCount + 1,
          waitlistCount: snapshot.data().waitlistCount,
          updatedAt: new Date(),
        });
      }),
    );
  });
});

describe('announcement log', () => {
  test('staff read what was sent; members and clients cannot', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'announcement_log/a1'), {
        title: 'Closed Monday',
        audience: 'active',
      }),
    );
    await assertSucceeds(getDoc(doc(asTrainer(env), 'announcement_log/a1')));
    await assertFails(getDoc(doc(asMember(env), 'announcement_log/a1')));
    await assertFails(
      setDoc(doc(asAdmin(env), 'announcement_log/a2'), { title: 'x' }),
    );
  });
});

describe('app config', () => {
  test('any signed-in user reads it, only staff write it', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'config/app'), { bookingCallable: false }),
    );
    await assertSucceeds(getDoc(doc(asMember(env), 'config/app')));
    await assertFails(
      setDoc(doc(asMember(env), 'config/app'), { bookingCallable: true }),
    );
    await assertSucceeds(
      setDoc(doc(asAdmin(env), 'config/app'), { bookingCallable: true }),
    );
  });
});

describe('video reports', () => {
  const report = (memberId, classId = 'class-1') => ({
    classId,
    memberId,
    videoId: 'abc123',
    provider: 'youtube',
    createdAt: new Date(),
  });

  test('a member reports a broken video once', async () => {
    const db = asMember(env);
    await assertSucceeds(
      setDoc(doc(db, 'video_reports/class-1_member-1'), report('member-1')),
    );
    // A second write is an update, which nobody may make.
    await assertFails(
      setDoc(doc(db, 'video_reports/class-1_member-1'), report('member-1')),
    );
  });

  test('a member cannot report in somebody else\'s name', async () => {
    await assertFails(
      setDoc(
        doc(asMember(env), 'video_reports/class-2_member-9'),
        report('member-9', 'class-2'),
      ),
    );
    await assertFails(
      setDoc(
        doc(asMember(env), 'video_reports/class-2_member-9'),
        report('member-1', 'class-2'),
      ),
    );
  });

  test('a report needs a class', async () => {
    await assertFails(
      setDoc(doc(asMember(env), 'video_reports/_member-1'), report('member-1', '')),
    );
  });

  test('a member can check for their own report before filing it', async () => {
    await assertSucceeds(
      getDoc(doc(asMember(env), 'video_reports/class-1_member-1')),
    );
  });

  test('staff read reports, other members do not', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'video_reports/class-1_member-1'), report('member-1')),
    );
    await assertSucceeds(
      getDoc(doc(asTrainer(env), 'video_reports/class-1_member-1')),
    );
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'video_reports/class-1_member-1')),
    );
  });
});
