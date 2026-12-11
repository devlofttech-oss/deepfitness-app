import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  addDoc,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import {
  asAdmin,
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
  await seed(env, async (db) => {
    await setDoc(doc(db, 'exercises/ex-1'), { name: 'Squat', deletedAt: null });
    await setDoc(doc(db, 'assigned_plans/plan-1'), {
      memberId: 'member-1',
      planId: 'template-1',
      title: 'Leg day',
      exercises: [{ exerciseId: 'ex-1', name: 'Squat', sets: 3, reps: 10 }],
      currentIndex: 0,
      status: 'active',
      deletedAt: null,
    });
  });
});

describe('exercise library', () => {
  test('any signed-in member reads it', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'exercises/ex-1')));
  });

  test('a member cannot write it', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'exercises/ex-1'), { name: 'Mine now' }),
    );
  });

  test('staff write it', async () => {
    await assertSucceeds(
      updateDoc(doc(asTrainer(env), 'exercises/ex-1'), { name: 'Back squat' }),
    );
  });
});

describe('assigned plans', () => {
  test('a member reads their own plan', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'assigned_plans/plan-1')));
  });

  test('a member cannot read another member plan', async () => {
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'assigned_plans/plan-1')),
    );
  });

  test('a member advances their own progress', async () => {
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1'), {
        currentIndex: 1,
        status: 'active',
        updatedAt: new Date(),
      }),
    );
  });

  test('a member wraps recurring progress with lastCompletedDateKey', async () => {
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1'), {
        currentIndex: 0,
        status: 'active',
        lastCompletedDateKey: '2026-12-11',
        updatedAt: new Date(),
      }),
    );
  });

  test('a member progress update that carries updatedBy is refused', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1'), {
        currentIndex: 1,
        status: 'active',
        updatedAt: new Date(),
        updatedBy: 'member-1',
      }),
    );
  });

  test('a member cannot swap the exercise snapshot', async () => {
    // If this were allowed, a member could rewrite what they were asked
    // to do and every report built on it.
    await assertFails(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1'), {
        exercises: [],
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot reassign the plan to themselves', async () => {
    await assertFails(
      updateDoc(doc(asMember(env, 'member-2'), 'assigned_plans/plan-1'), {
        memberId: 'member-2',
      }),
    );
  });

  test('a member cannot retitle the plan while advancing it', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1'), {
        currentIndex: 1,
        title: 'Something else',
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot assign themselves a plan', async () => {
    await assertFails(
      addDoc(collection(asMember(env), 'assigned_plans'), {
        memberId: 'member-1',
        title: 'Self serve',
        exercises: [],
        currentIndex: 0,
        status: 'active',
      }),
    );
  });

  test('staff assign and remove plans', async () => {
    await assertSucceeds(
      addDoc(collection(asTrainer(env), 'assigned_plans'), {
        memberId: 'member-1',
        title: 'Push day',
        exercises: [],
        currentIndex: 0,
        status: 'active',
        deletedAt: null,
      }),
    );
    await assertSucceeds(
      deleteDoc(doc(asAdmin(env), 'assigned_plans/plan-1')),
    );
  });
});

describe('completion logs', () => {
  // What the app writes for one finished exercise.
  const log = (extra = {}) => ({
    memberId: 'member-1',
    assignedPlanId: 'plan-1',
    exerciseName: 'Squat',
    exerciseId: 'squat',
    exerciseIndex: 0,
    planTitle: 'Strength block',
    setsDone: 3,
    repsDone: 8,
    skipped: false,
    sets: [{ reps: 8, weightKg: 60 }],
    volumeKg: 480,
    week: 1,
    day: 1,
    completedAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    createdBy: 'member-1',
    deletedAt: null,
    ...extra,
  });

  test('a member writes their own log', async () => {
    await assertSucceeds(
      setDoc(doc(asMember(env), 'completion_logs/plan-1_0'), log()),
    );
  });

  test('a member writes a scheduled recurring log with scheduledDateKey', async () => {
    await assertSucceeds(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_2026-12-11_0'),
        log({ scheduledDateKey: '2026-12-11' }),
      ),
    );
  });

  test('a skip with its reason is a valid log', async () => {
    await assertSucceeds(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_1'),
        log({
          exerciseIndex: 1,
          setsDone: 0,
          repsDone: 0,
          skipped: true,
          skipReason: 'Equipment in use',
          skipNote: 'Rack taken',
          sets: [],
          volumeKg: 0,
        }),
      ),
    );
  });

  test('a log cannot arrive already counted or crowned', async () => {
    // statsAppliedAt would make the stats trigger skip the log and keep
    // whatever isPersonalBest the client claimed.
    await assertFails(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_2'),
        log({ statsAppliedAt: serverTimestamp() }),
      ),
    );
    await assertFails(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_3'),
        log({ isPersonalBest: true }),
      ),
    );
  });

  test('a log cannot be backdated or written in another name', async () => {
    await assertFails(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_4'),
        log({ completedAt: new Date('2026-01-01T06:00:00Z') }),
      ),
    );
    await assertFails(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_5'),
        log({ createdBy: 'member-2' }),
      ),
    );
    await assertFails(
      setDoc(
        doc(asMember(env), 'completion_logs/plan-1_6'),
        log({ setsDone: 500 }),
      ),
    );
  });

  test('a member cannot write a log as somebody else', async () => {
    await assertFails(
      addDoc(collection(asMember(env, 'member-2'), 'completion_logs'), {
        memberId: 'member-1',
        assignedPlanId: 'plan-1',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      }),
    );
  });

  test('a log cannot be edited after the fact', async () => {
    // Append-only is what makes the reports trustworthy: a log that
    // could be rewritten would make every number negotiable.
    await seed(env, (db) =>
      setDoc(doc(db, 'completion_logs/log-1'), {
        memberId: 'member-1',
        assignedPlanId: 'plan-1',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      }),
    );

    await assertFails(
      updateDoc(doc(asMember(env), 'completion_logs/log-1'), { setsDone: 99 }),
    );
    await assertFails(
      deleteDoc(doc(asMember(env), 'completion_logs/log-1')),
    );
  });

  test('not even an admin can edit a log', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'completion_logs/log-2'), {
        memberId: 'member-1',
        assignedPlanId: 'plan-1',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      }),
    );

    await assertFails(
      updateDoc(doc(asAdmin(env), 'completion_logs/log-2'), { setsDone: 0 }),
    );
  });

  test('a member reads their own logs and nobody else', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'completion_logs/log-3'), {
        memberId: 'member-1',
        assignedPlanId: 'plan-1',
        exerciseName: 'Squat',
        setsDone: 3,
        skipped: false,
      }),
    );

    await assertSucceeds(
      getDoc(doc(asMember(env), 'completion_logs/log-3')),
    );
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'completion_logs/log-3')),
    );
    await assertSucceeds(
      getDoc(doc(asTrainer(env), 'completion_logs/log-3')),
    );
  });
});

describe('plan progress', () => {
  const progress = (overrides = {}) => ({
    memberId: 'member-1',
    exerciseIndex: 0,
    exerciseId: 'ex-1',
    exerciseName: 'Squat',
    outcome: 'completed',
    setsDone: 3,
    repsDone: 10,
    note: '',
    skipReason: null,
    completedAt: new Date(),
    deletedAt: null,
    ...overrides,
  });

  beforeEach(async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'assigned_plans/plan-2'), {
        memberId: 'member-2',
        title: 'Not yours',
        exercises: [{ exerciseId: 'ex-1', name: 'Squat' }],
        currentIndex: 0,
        status: 'active',
        deletedAt: null,
      });
      await setDoc(doc(db, 'members/lapsed-1'), {
        name: 'Lapsed',
        membershipStatus: 'lapsed',
        deletedAt: null,
      });
      await setDoc(doc(db, 'assigned_plans/plan-lapsed'), {
        memberId: 'lapsed-1',
        title: 'Lapsed plan',
        exercises: [{ exerciseId: 'ex-1', name: 'Squat' }],
        currentIndex: 0,
        status: 'active',
        deletedAt: null,
      });
    });
  });

  test('a member records the exercise at currentIndex', async () => {
    await assertSucceeds(
      setDoc(doc(asMember(env), 'assigned_plans/plan-1/progress/0'), progress()),
    );
  });

  test('a member reads a record before it exists, for the transaction guard', async () => {
    await assertSucceeds(
      getDoc(doc(asMember(env), 'assigned_plans/plan-1/progress/0')),
    );
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'assigned_plans/plan-1/progress/0')),
    );
  });

  test('a member queries their own records and nobody else', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'assigned_plans/plan-1/progress/0'), progress()),
    );
    await assertSucceeds(
      getDocs(
        query(
          collection(asMember(env), 'assigned_plans/plan-1/progress'),
          where('memberId', '==', 'member-1'),
        ),
      ),
    );
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'assigned_plans/plan-1/progress/0')),
    );
  });

  test('a record cannot be changed or removed', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'assigned_plans/plan-1/progress/0'), progress()),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1/progress/0'), {
        setsDone: 99,
      }),
    );
    await assertFails(
      deleteDoc(doc(asMember(env), 'assigned_plans/plan-1/progress/0')),
    );
  });

  test('a locked exercise cannot be recorded', async () => {
    await assertFails(
      setDoc(
        doc(asMember(env), 'assigned_plans/plan-1/progress/1'),
        progress({ exerciseIndex: 1 }),
      ),
    );
  });

  test('the id must match the exercise index', async () => {
    await assertFails(
      setDoc(
        doc(asMember(env), 'assigned_plans/plan-1/progress/1'),
        progress({ exerciseIndex: 0 }),
      ),
    );
  });

  test("a member cannot record on another member's plan", async () => {
    await assertFails(
      setDoc(doc(asMember(env), 'assigned_plans/plan-2/progress/0'), progress()),
    );
  });

  test('a lapsed member cannot record', async () => {
    await assertFails(
      setDoc(
        doc(asMember(env, 'lapsed-1'), 'assigned_plans/plan-lapsed/progress/0'),
        progress({ memberId: 'lapsed-1' }),
      ),
    );
  });

  test('the app transaction writes log, record and advance together, once', async () => {
    const db = asMember(env);
    const record = () =>
      runTransaction(db, async (tx) => {
        const planRef = doc(db, 'assigned_plans/plan-1');
        const progressRef = doc(db, 'assigned_plans/plan-1/progress/0');
        const plan = await tx.get(planRef);
        const existing = await tx.get(progressRef);
        if (existing.exists() || plan.data().currentIndex !== 0) {
          throw new Error('already recorded');
        }
        tx.set(doc(db, 'completion_logs/plan-1_0'), {
          memberId: 'member-1',
          assignedPlanId: 'plan-1',
          exerciseName: 'Squat',
          exerciseId: 'ex-1',
          exerciseIndex: 0,
          planTitle: 'Leg day',
          setsDone: 3,
          repsDone: 10,
          skipped: false,
          completedAt: serverTimestamp(),
          deletedAt: null,
        });
        tx.set(progressRef, progress());
        tx.update(planRef, {
          currentIndex: 1,
          status: 'completed',
          updatedAt: new Date(),
        });
      });

    await assertSucceeds(record());
    await expect(record()).rejects.toThrow();

    // And the fixed log id refuses a second write outright.
    await assertFails(
      setDoc(doc(db, 'completion_logs/plan-1_0'), { memberId: 'member-1' }),
    );
  });

  test('the offline WriteBatch writes log, record and advance together, once', async () => {
    const db = asMember(env);
    const runBatch = () => {
      const batch = writeBatch(db);
      batch.set(doc(db, 'completion_logs/plan-1_0'), {
        memberId: 'member-1',
        assignedPlanId: 'plan-1',
        exerciseName: 'Squat',
        exerciseId: 'ex-1',
        exerciseIndex: 0,
        planTitle: 'Leg day',
        setsDone: 3,
        repsDone: 10,
        skipped: false,
        completedAt: serverTimestamp(),
        deletedAt: null,
      });
      batch.set(doc(db, 'assigned_plans/plan-1/progress/0'), progress());
      batch.update(doc(db, 'assigned_plans/plan-1'), {
        currentIndex: 1,
        status: 'completed',
        updatedAt: new Date(),
      });
      return batch.commit();
    };

    await assertSucceeds(runBatch());
    await assertFails(runBatch());
  });

  test('the accepted hole: a member can still advance the index alone', async () => {
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'assigned_plans/plan-1'), {
        currentIndex: 1,
        status: 'active',
        updatedAt: new Date(),
      }),
    );
  });
});

describe('muscle groups', () => {
  test('any signed-in user reads them', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'muscle_groups/legs'), { name: 'Legs', sortOrder: 0 }),
    );
    await assertSucceeds(getDoc(doc(asMember(env), 'muscle_groups/legs')));
  });

  test('a member cannot write them', async () => {
    await assertFails(
      setDoc(doc(asMember(env), 'muscle_groups/legs'), { name: 'Legs' }),
    );
  });

  test('staff create, rename and soft-delete them, with a stamp', async () => {
    const db = asTrainer(env);
    await assertSucceeds(
      setDoc(doc(db, 'muscle_groups/legs'), {
        name: 'Legs',
        sortOrder: 0,
        deletedAt: null,
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db, 'muscle_groups/legs'), {
        name: 'Lower body',
        updatedBy: 'trainer-1',
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db, 'muscle_groups/legs'), {
        deletedAt: new Date(),
        deletedBy: 'trainer-1',
      }),
    );
  });
});

describe('staff stamps on content', () => {
  test('staff may write updatedBy on a plan template; a member still cannot write one', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'workout_plans/tpl-1'), { title: 'Legs', deletedAt: null }),
    );
    await assertSucceeds(
      updateDoc(doc(asTrainer(env), 'workout_plans/tpl-1'), {
        title: 'Legs v2',
        updatedBy: 'trainer-1',
      }),
    );
    await assertFails(
      updateDoc(doc(asMember(env), 'workout_plans/tpl-1'), { title: 'Mine' }),
    );
  });
});
