import { afterAll, beforeAll, beforeEach, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { getBytes, ref, uploadBytes } from 'firebase/storage';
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
