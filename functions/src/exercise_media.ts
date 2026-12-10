import { randomBytes } from "node:crypto";

import { logger } from "firebase-functions";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { defineSecret, defineString } from "firebase-functions/params";

import {
  EXERCISE_MEDIA_PUBLIC_BASE,
  exerciseMediaKey,
  exerciseMediaUrl,
  parseExerciseMedia,
} from "./exercise_media_rules";
import { putR2Object } from "./r2_put";
import { requireRole } from "./shared";

const r2AccountId = defineSecret("R2_ACCOUNT_ID");
const r2AccessKeyId = defineSecret("R2_ACCESS_KEY_ID");
const r2SecretAccessKey = defineSecret("R2_SECRET_ACCESS_KEY");
const r2Bucket = defineString("R2_BUCKET", { default: "deepfitness-media" });
const r2PublicBase = defineString("R2_PUBLIC_BASE", {
  default: EXERCISE_MEDIA_PUBLIC_BASE,
});

/**
 * Stores an admin photo and/or video in the same Cloudflare R2 folders as
 * the animation pack: `exercises/poster/` and `exercises/video/`.
 *
 * The dashboard compresses the photo first. The video must already be an
 * MP4 of at most 2 MB. The R2 token never reaches the browser.
 */
export const uploadExerciseMedia = onCall(
  {
    secrets: [r2AccountId, r2AccessKeyId, r2SecretAccessKey],
    timeoutSeconds: 60,
    memory: "512MiB",
  },
  async (request) => {
    requireRole(request, "admin");
    const parsed = parseExerciseMedia(request.data);
    if (!parsed.ok) throw new HttpsError("invalid-argument", parsed.message);

    const accountId = r2AccountId.value().trim();
    const accessKeyId = r2AccessKeyId.value().trim();
    const secretAccessKey = r2SecretAccessKey.value().trim();
    if (!accountId || !accessKeyId || !secretAccessKey) {
      throw new HttpsError(
        "failed-precondition",
        "Exercise storage is not configured.",
      );
    }

    const id = `u${randomBytes(8).toString("hex")}`;
    const bucket = r2Bucket.value();
    const base = r2PublicBase.value();
    const cacheControl = "public, max-age=31536000, immutable";
    const saved: { posterUrl?: string; videoUrl?: string } = {};

    const store = async (
      kind: "poster" | "video",
      body: Buffer,
      contentType: string,
    ) => {
      const key = exerciseMediaKey(kind, id);
      try {
        await putR2Object({
          accountId,
          accessKeyId,
          secretAccessKey,
          bucket,
          key,
          body,
          contentType,
          cacheControl,
        });
      } catch (error) {
        logger.error("Exercise media upload failed.", error);
        throw new HttpsError("internal", "Could not store that file.");
      }
      return exerciseMediaUrl(base, key);
    };

    if (parsed.files.image) {
      saved.posterUrl = await store("poster", parsed.files.image, "image/jpeg");
    }
    if (parsed.files.video) {
      saved.videoUrl = await store("video", parsed.files.video, "video/mp4");
    }

    logger.info("Exercise media stored.", {
      poster: Boolean(saved.posterUrl),
      video: Boolean(saved.videoUrl),
    });
    return saved;
  },
);
