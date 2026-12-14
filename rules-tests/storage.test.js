import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteObject, getBytes, ref, uploadBytes } from 'firebase/storage';
import { createTestEnv } from './helpers.js';

let env;

beforeAll(async () => {
  env = await createTestEnv();
});

afterAll(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearStorage();
});

const storageAs = (role, uid = `${role}-1`) =>
  env.authenticatedContext(uid, { role }).storage();

const png = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const image = { contentType: 'image/png' };

describe('class imagery (classes/)', () => {
  test('staff upload a class thumbnail', async () => {
    await assertSucceeds(
      uploadBytes(ref(storageAs('trainer'), 'classes/yoga/thumb.png'), png, image),
    );
    await assertSucceeds(
      uploadBytes(ref(storageAs('admin'), 'classes/yoga/thumb.png'), png, image),
    );
  });

  test('a member cannot upload one', async () => {
    await assertFails(
      uploadBytes(ref(storageAs('member'), 'classes/yoga/thumb.png'), png, image),
    );
  });

  test('an image over 2 MB is rejected', async () => {
    const over = new Uint8Array(2 * 1024 * 1024 + 1);
    await assertFails(
      uploadBytes(ref(storageAs('admin'), 'exercises/ex-1/big.jpg'), over, {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('only images are accepted, even from staff', async () => {
    await assertFails(
      uploadBytes(ref(storageAs('admin'), 'classes/yoga/notes.txt'), png, {
        contentType: 'text/plain',
      }),
    );
  });

  test('any signed-in member reads it; nobody signed out does', async () => {
    await env.withSecurityRulesDisabled((context) =>
      uploadBytes(ref(context.storage(), 'classes/yoga/thumb.png'), png, image),
    );
    await assertSucceeds(
      getBytes(ref(storageAs('member'), 'classes/yoga/thumb.png')),
    );
    await assertFails(
      getBytes(ref(env.unauthenticatedContext().storage(), 'classes/yoga/thumb.png')),
    );
  });

  test('an unknown top-level path is still denied to staff', async () => {
    await assertFails(
      uploadBytes(ref(storageAs('admin'), 'anything/else.png'), png, image),
    );
  });
});

describe('home banner (banners/)', () => {
  test('staff upload the home banner', async () => {
    await assertSucceeds(
      uploadBytes(ref(storageAs('admin'), 'banners/home/card.jpg'), png, image),
    );
    await assertSucceeds(
      uploadBytes(ref(storageAs('trainer'), 'banners/home/card.jpg'), png, image),
    );
  });

  test('a member cannot upload one', async () => {
    await assertFails(
      uploadBytes(ref(storageAs('member'), 'banners/home/card.jpg'), png, image),
    );
  });

  test('an image over 2 MB is rejected', async () => {
    const over = new Uint8Array(2 * 1024 * 1024 + 1);
    await assertFails(
      uploadBytes(ref(storageAs('admin'), 'banners/home/big.jpg'), over, {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('any signed-in member reads it', async () => {
    await env.withSecurityRulesDisabled((context) =>
      uploadBytes(ref(context.storage(), 'banners/home/card.jpg'), png, image),
    );
    await assertSucceeds(
      getBytes(ref(storageAs('member'), 'banners/home/card.jpg')),
    );
  });
});

describe('private progress photos (members/{uid}/progress/)', () => {
  test('owner can upload, read, and delete their own progress photo', async () => {
    const ownerRef = ref(storageAs('member', 'member-1'), 'members/member-1/progress/p1.png');
    await assertSucceeds(uploadBytes(ownerRef, png, image));
    await assertSucceeds(getBytes(ownerRef));
    await assertSucceeds(deleteObject(ownerRef));
  });

  test('non-images are rejected', async () => {
    await assertFails(
      uploadBytes(
        ref(storageAs('member', 'member-1'), 'members/member-1/progress/notes.txt'),
        png,
        { contentType: 'text/plain' },
      ),
    );
  });

  test('other members, trainers, admins, and anon cannot read, upload, or delete', async () => {
    await env.withSecurityRulesDisabled((context) =>
      uploadBytes(ref(context.storage(), 'members/member-1/progress/p1.png'), png, image),
    );
    await assertFails(
      getBytes(ref(storageAs('member', 'member-2'), 'members/member-1/progress/p1.png')),
    );
    await assertFails(
      getBytes(ref(storageAs('trainer'), 'members/member-1/progress/p1.png')),
    );
    await assertFails(
      getBytes(ref(storageAs('admin'), 'members/member-1/progress/p1.png')),
    );
    await assertFails(
      getBytes(ref(env.unauthenticatedContext().storage(), 'members/member-1/progress/p1.png')),
    );
    await assertFails(
      uploadBytes(ref(storageAs('admin'), 'members/member-1/progress/p2.png'), png, image),
    );
    await assertFails(
      deleteObject(ref(storageAs('admin'), 'members/member-1/progress/p1.png')),
    );
  });
});

describe('member profile avatars (members/{uid}/profile/) and gym imagery (gym/)', () => {
  test('member and admin can upload member avatar; another member or trainer cannot', async () => {
    const refPath = 'members/member-1/profile/avatar.png';
    await assertSucceeds(uploadBytes(ref(storageAs('member', 'member-1'), refPath), png, image));
    await assertSucceeds(uploadBytes(ref(storageAs('admin'), refPath), png, image));
    await assertFails(uploadBytes(ref(storageAs('member', 'member-2'), refPath), png, image));
    await assertFails(uploadBytes(ref(storageAs('trainer'), refPath), png, image));
  });

  test('staff upload gym imagery; members cannot', async () => {
    await assertSucceeds(uploadBytes(ref(storageAs('admin'), 'gym/main/photo.png'), png, image));
    await assertFails(uploadBytes(ref(storageAs('member'), 'gym/main/photo.png'), png, image));
  });
});
