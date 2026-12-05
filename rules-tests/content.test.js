import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  setDoc,
  updateDoc,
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

beforeAll(async () => {
  env = await createTestEnv();
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed(env, async (db) => {
    await setDoc(doc(db, 'events/event-1'), {
      title: 'Open day',
      startsAt: new Date('2027-03-01'),
      deletedAt: null,
    });
    await setDoc(doc(db, 'announcements/note-1'), {
      title: 'Closed Monday',
      audience: 'all',
      sentAt: new Date(),
    });
  });
});

describe('events and RSVPs', () => {
  test('members read events, nobody signed out does', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'events/event-1')));
    await assertFails(getDoc(doc(asAnon(env), 'events/event-1')));
  });

  test('a member cannot edit an event', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'events/event-1'), { title: 'Cancelled' }),
    );
  });

  test('staff manage events', async () => {
    await assertSucceeds(
      updateDoc(doc(asTrainer(env), 'events/event-1'), { venue: 'Main hall' }),
    );
  });

  test('a member RSVPs for themselves and can withdraw', async () => {
    const db = asMember(env);
    await assertSucceeds(
      setDoc(doc(db, 'event_rsvps/event-1_member-1'), {
        eventId: 'event-1',
        memberId: 'member-1',
      }),
    );
    await assertSucceeds(
      deleteDoc(doc(db, 'event_rsvps/event-1_member-1')),
    );
  });

  test('a member cannot RSVP as somebody else', async () => {
    await assertFails(
      setDoc(
        doc(asMember(env, 'member-2'), 'event_rsvps/event-1_member-1'),
        { eventId: 'event-1', memberId: 'member-1' },
      ),
    );
  });

  test('an RSVP cannot be edited, only made or withdrawn', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'event_rsvps/event-1_member-1'), {
        eventId: 'event-1',
        memberId: 'member-1',
      }),
    );

    await assertFails(
      updateDoc(doc(asMember(env), 'event_rsvps/event-1_member-1'), {
        eventId: 'event-2',
      }),
    );
  });

  test('a member cannot stamp an RSVP as reminded', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'event_rsvps/event-1_member-1'), {
        eventId: 'event-1',
        memberId: 'member-1',
      }),
    );

    await assertFails(
      updateDoc(doc(asMember(env), 'event_rsvps/event-1_member-1'), {
        reminderSentAt: new Date(),
      }),
    );
  });
});

describe('RSVP lock at the start time', () => {
  beforeEach(async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'events/past-1'), {
        title: 'Yesterday',
        startsAt: new Date(Date.now() - 86_400_000),
        deletedAt: null,
      });
      await setDoc(doc(db, 'event_rsvps/past-1_member-1'), {
        eventId: 'past-1',
        memberId: 'member-1',
      });
    });
  });

  test('a member cannot RSVP once the event has started', async () => {
    await assertFails(
      setDoc(doc(asMember(env, 'member-2'), 'event_rsvps/past-1_member-2'), {
        eventId: 'past-1',
        memberId: 'member-2',
      }),
    );
  });

  test('a member cannot withdraw once the event has started', async () => {
    await assertFails(
      deleteDoc(doc(asMember(env), 'event_rsvps/past-1_member-1')),
    );
  });

  test('staff can still remove an RSVP after the start', async () => {
    await assertSucceeds(
      deleteDoc(doc(asTrainer(env), 'event_rsvps/past-1_member-1')),
    );
  });

  test('a lapsed member cannot RSVP even before the start', async () => {
    await seed(env, (db) =>
      setDoc(doc(db, 'members/member-1'), {
        name: 'Asha',
        role: 'member',
        membershipStatus: 'lapsed',
      }),
    );

    await assertFails(
      setDoc(doc(asMember(env), 'event_rsvps/event-1_member-1'), {
        eventId: 'event-1',
        memberId: 'member-1',
      }),
    );
  });
});

describe('announcements', () => {
  test('a member reads them', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'announcements/note-1')));
  });

  test('nobody writes them from a client, not even an admin', async () => {
    // They are written by sendAnnouncement with the Admin SDK, which
    // bypasses these rules. A client write would be an announcement
    // with no push behind it.
    await assertFails(
      updateDoc(doc(asAdmin(env), 'announcements/note-1'), { title: 'Edit' }),
    );
    await assertFails(
      setDoc(doc(asAdmin(env), 'announcements/note-2'), { title: 'New' }),
    );
  });
});

describe('collections nobody declared', () => {
  test('an undeclared collection is denied even to an admin', async () => {
    // The catch-all at the bottom of the rules. A new collection has to
    // arrive with its own rules rather than inherit an open default.
    await assertFails(
      setDoc(doc(asAdmin(env), 'secret_notes/note-1'), { body: 'hello' }),
    );
    await assertFails(getDoc(doc(asMember(env), 'secret_notes/note-1')));
  });
});

describe('notifications inbox', () => {
  beforeEach(async () => {
    await seed(env, async (db) => {
      await setDoc(doc(db, 'notifications/n-1'), {
        memberId: 'member-1',
        title: "You're booked",
        body: 'Yoga',
        type: 'booking_confirmed',
        route: '/classes',
        essential: true,
        readAt: null,
        createdAt: new Date(),
      });
    });
  });

  test('a member reads their own rows', async () => {
    await assertSucceeds(getDoc(doc(asMember(env), 'notifications/n-1')));
  });

  test('a member cannot read somebody else\'s row', async () => {
    await assertFails(
      getDoc(doc(asMember(env, 'member-2'), 'notifications/n-1')),
    );
  });

  test('staff can read any row', async () => {
    await assertSucceeds(getDoc(doc(asTrainer(env), 'notifications/n-1')));
  });

  test('nobody creates or deletes a row from a client', async () => {
    await assertFails(
      setDoc(doc(asMember(env), 'notifications/n-2'), {
        memberId: 'member-1',
        title: 'Fake',
      }),
    );
    await assertFails(
      setDoc(doc(asAdmin(env), 'notifications/n-3'), {
        memberId: 'member-1',
        title: 'Fake',
      }),
    );
    await assertFails(deleteDoc(doc(asMember(env), 'notifications/n-1')));
  });

  test('a member marks their own row read', async () => {
    await assertSucceeds(
      updateDoc(doc(asMember(env), 'notifications/n-1'), {
        readAt: new Date(),
        updatedAt: new Date(),
      }),
    );
  });

  test('a member cannot change the title or mark another member\'s row', async () => {
    await assertFails(
      updateDoc(doc(asMember(env), 'notifications/n-1'), { title: 'Edited' }),
    );
    await assertFails(
      updateDoc(doc(asMember(env, 'member-2'), 'notifications/n-1'), {
        readAt: new Date(),
      }),
    );
  });
});
