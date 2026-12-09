import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  Timestamp,
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';
import {
  asAdmin,
  asAnon,
  asMember,
  asTrainer,
  createTestEnv,
  seed,
} from './helpers.js';

let env;

const future = () => Timestamp.fromMillis(Date.now() + 86_400_000);
const past = () => Timestamp.fromMillis(Date.now() - 86_400_000);

beforeAll(async () => {
  env = await createTestEnv();
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

describe('member stats', () => {
  beforeEach(async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'member_stats/member-1'), {
        totalSessions: 12,
        currentStreak: 3,
        longestStreak: 7,
      }),
    );
  });

  test('owner and staff read stats; other members and anon cannot', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'member_stats/member-1')));
    await assertSucceeds(getDoc(doc(asTrainer(env), 'member_stats/member-1')));
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'member_stats/member-1')),
    );
    await assertFails(getDoc(doc(asAnon(env), 'member_stats/member-1')));
  });

  test('no client can write or forge stats', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'member_stats/member-1'), {
        totalSessions: 999,
      }),
    );
    await assertFails(
      setDoc(doc(asAdmin(env), 'member_stats/member-1'), {
        totalSessions: 999,
      }),
    );
  });
});

describe('leaderboards', () => {
  beforeEach(async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'leaderboards/2026-12/entries/member-1'), {
        memberId: 'member-1',
        displayName: 'Asha K.',
        sessions: 14,
      }),
    );
  });

  test('signed-in members read leaderboard entries; anon and client writes fail', async () => {
    await assertSucceeds(
      getDoc(doc(asMember(env, 'member-2'), 'leaderboards/2026-12/entries/member-1')),
    );
    await assertFails(
      getDoc(doc(asAnon(env), 'leaderboards/2026-12/entries/member-1')),
    );
    await assertFails(
      setDoc(doc(asMember(env), 'leaderboards/2026-12/entries/member-1'), {
        sessions: 999,
      }),
    );
    await assertFails(
      setDoc(doc(asAdmin(env), 'leaderboards/2026-12/entries/member-1'), {
        sessions: 999,
      }),
    );
  });
});

describe('measurements (weight log)', () => {
  beforeEach(async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'members/member-1'), {
        membershipStatus: 'suspended',
        expiryDate: past(),
      });
      await setDoc(doc(db, 'members/member-2'), {
        membershipStatus: 'active',
        expiryDate: future(),
      });
      await setDoc(doc(db, 'measurements/m-1'), {
        memberId: 'member-1',
        weight: 74.5,
        measuredAt: past(),
      });
    });
  });

  test('owner and staff read; other member and anon cannot', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'measurements/m-1')));
    await assertSucceeds(getDoc(doc(asTrainer(env), 'measurements/m-1')));
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'measurements/m-1')),
    );
    await assertFails(getDoc(doc(asAnon(env), 'measurements/m-1')));
  });

  test('owner can add and delete weights even with lapsed membership', async () => {
    const added = await assertSucceeds(
      addDoc(collection(asMember(env), 'measurements'), {
        memberId: 'member-1',
        weight: 73.2,
        measuredAt: Timestamp.now(),
        notes: 'Morning check-in',
      }),
    );
    await assertSucceeds(deleteDoc(added));
  });

  test('rejects invalid weight, cross-member create, and updates', async () => {
    await assertFails(
      addDoc(collection(asMember(env), 'measurements'), {
        memberId: 'member-2',
        weight: 70,
        measuredAt: Timestamp.now(),
      }),
    );
    await assertFails(
      addDoc(collection(asMember(env), 'measurements'), {
        memberId: 'member-1',
        weight: -5,
        measuredAt: Timestamp.now(),
      }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'measurements/m-1'), { weight: 70 }),
    );
  });
});

describe('progress photos (strictly private)', () => {
  beforeEach(async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'members/member-1'), {
        membershipStatus: 'suspended',
        expiryDate: past(),
      });
      await setDoc(doc(db, 'progress_photos/p-1'), {
        memberId: 'member-1',
        storagePath: 'members/member-1/progress/p-1.jpg',
        takenAt: past(),
        weightKg: 74,
      });
    });
  });

  test('only owning member can read or query; trainer and admin are denied', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'progress_photos/p-1')));
    await assertSucceeds(
      getDocs(
        query(
          collection(asMember(env), 'progress_photos'),
          where('memberId', '==', 'member-1'),
        ),
      ),
    );
    await assertFails(getDoc(doc(asTrainer(env), 'progress_photos/p-1')));
    await assertFails(getDoc(doc(asAdmin(env), 'progress_photos/p-1')));
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'progress_photos/p-1')),
    );
    await assertFails(getDoc(doc(asAnon(env), 'progress_photos/p-1')));
  });

  test('owner can create and delete their own photo metadata regardless of expiry', async () => {
    await assertSucceeds(
      setDoc(doc(asMember(env), 'progress_photos/p-2'), {
        memberId: 'member-1',
        storagePath: 'members/member-1/progress/p-2.jpg',
        takenAt: Timestamp.now(),
        weightKg: 73.5,
      }),
    );
    await assertSucceeds(deleteDoc(doc(asMember(env), 'progress_photos/p-2')));
  });

  test('rejects mismatched storagePath, updates, and staff deletes', async () => {
    await assertFails(
      setDoc(doc(asMember(env), 'progress_photos/p-bad'), {
        memberId: 'member-1',
        storagePath: 'members/member-2/progress/p-bad.jpg',
        takenAt: Timestamp.now(),
      }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'progress_photos/p-1'), { weightKg: 68 }),
    );
    await assertFails(deleteDoc(doc(asAdmin(env), 'progress_photos/p-1')));
  });
});

describe('exercise notes', () => {
  beforeEach(async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'members/member-1'), {
        membershipStatus: 'suspended',
        expiryDate: past(),
      });
      await setDoc(doc(db, 'exercise_notes/member-1_squat'), {
        memberId: 'member-1',
        exerciseId: 'squat',
        text: 'Brace before descent.',
      });
    });
  });

  test('owner can get non-existent deterministic doc, list, upsert, and delete', async () => {
    await assertSucceeds(
      getDoc(doc(asMember(env), 'exercise_notes/member-1_bench')),
    );
    await assertSucceeds(
      getDocs(
        query(
          collection(asMember(env), 'exercise_notes'),
          where('memberId', '==', 'member-1'),
        ),
      ),
    );
    await assertSucceeds(
      setDoc(doc(asMember(env), 'exercise_notes/member-1_bench'), {
        memberId: 'member-1',
        exerciseId: 'bench',
        text: 'Tuck elbows slightly.',
      }),
    );
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'exercise_notes/member-1_bench'), {
        memberId: 'member-1',
        exerciseId: 'bench',
        text: 'Pause on chest.',
      }),
    );
    await assertSucceeds(
      deleteDoc(doc(asMember(env), 'exercise_notes/member-1_bench')),
    );
  });

  test('denies other members, staff, wrong document ids, and oversized text', async () => {
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'exercise_notes/member-1_squat')),
    );
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'exercise_notes/member-1_new')),
    );
    await assertFails(
      getDoc(doc(asTrainer(env), 'exercise_notes/member-1_squat')),
    );
    await assertFails(
      setDoc(doc(asMember(env), 'exercise_notes/wrong-id'), {
        memberId: 'member-1',
        exerciseId: 'squat',
        text: 'Hi',
      }),
    );
    await assertFails(
      setDoc(doc(asMember(env), 'exercise_notes/member-1_deadlift'), {
        memberId: 'member-1',
        exerciseId: 'deadlift',
        text: 'x'.repeat(501),
      }),
    );
  });

  test('clearing a note that was never saved is allowed for its owner only', async () => {
    // The app clears an empty note by deleting it, whether or not one
    // exists. A missing note is judged by its id.
    await assertSucceeds(
      deleteDoc(doc(asMember(env), 'exercise_notes/member-1_never-saved')),
    );
    await assertFails(
      deleteDoc(
        doc(asMember(env, 'member-2'), 'exercise_notes/member-1_never-saved'),
      ),
    );
    await assertFails(
      deleteDoc(doc(asMember(env, 'member-2'), 'exercise_notes/member-1_squat')),
    );
  });
});
