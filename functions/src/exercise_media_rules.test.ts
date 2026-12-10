import assert from "node:assert/strict";
import { test } from "node:test";

import { r2CanonicalRequest } from "./r2_put";
import {
  exerciseMediaKey,
  exerciseMediaUrl,
  parseExerciseMedia,
} from "./exercise_media_rules";

const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
const mp4 = Buffer.concat([
  Buffer.from([0, 0, 0, 0x18]),
  Buffer.from("ftypisom"),
]);

test("the R2 signature request keeps the required blank line", () => {
  const text = r2CanonicalRequest({
    path: "/deepfitness-media/exercises/poster/u1.jpg",
    canonicalHeaders: "host:example.r2.cloudflarestorage.com\nx-amz-date:20261210T000000Z\n",
    signedHeaders: "host;x-amz-date",
    payloadHash: "abc",
  });
  assert.equal(
    text,
    "PUT\n/deepfitness-media/exercises/poster/u1.jpg\n\n" +
      "host:example.r2.cloudflarestorage.com\n" +
      "x-amz-date:20261210T000000Z\n\n" +
      "host;x-amz-date\nabc",
  );
});

test("media keys sit beside the animation pack", () => {
  assert.equal(exerciseMediaKey("poster", "uabc"), "exercises/poster/uabc.jpg");
  assert.equal(exerciseMediaKey("video", "uabc"), "exercises/video/uabc.mp4");
  assert.equal(
    exerciseMediaUrl("https://cdn.example/", "exercises/poster/uabc.jpg"),
    "https://cdn.example/exercises/poster/uabc.jpg",
  );
});

test("a photo, a video, or both are accepted", () => {
  const photo = parseExerciseMedia({ imageBase64: jpeg.toString("base64") });
  assert.equal(photo.ok, true);
  if (photo.ok) assert.equal(photo.files.image?.length, jpeg.length);

  const clip = parseExerciseMedia({ videoBase64: mp4.toString("base64") });
  assert.equal(clip.ok, true);
  if (clip.ok) assert.ok(clip.files.video);

  const both = parseExerciseMedia({
    imageBase64: jpeg.toString("base64"),
    videoBase64: mp4.toString("base64"),
  });
  assert.equal(both.ok, true);
});

test("empty, huge, and wrong file types are refused", () => {
  const msg = (raw: unknown) => {
    const result = parseExerciseMedia(raw);
    return result.ok ? null : result.message;
  };
  assert.equal(msg({}), "Add a photo, a video, or both.");
  assert.equal(msg({ imageBase64: Buffer.from("hello").toString("base64") }), "Choose a photo.");
  assert.equal(msg({ videoBase64: jpeg.toString("base64") }), "Choose an MP4 video.");
  assert.equal(msg({ imageBase64: "a".repeat(2_800_001) }), "That photo is over 2 MB.");
  const big = Buffer.alloc(2 * 1024 * 1024 + 1, 0);
  big[0] = 0xff;
  big[1] = 0xd8;
  big[2] = 0xff;
  assert.equal(
    msg({ imageBase64: big.toString("base64") }),
    "That photo is over 2 MB.",
  );
});
