/**
 * Checks an admin exercise upload before it is written next to the
 * animation pack on Cloudflare R2.
 *
 * Photos are JPEG, already resized by the dashboard. Videos are MP4 and
 * are not re-encoded here: the pack clips were compressed offline, and a
 * phone clip is refused once it is over two megabytes.
 */

export const EXERCISE_MEDIA_PUBLIC_BASE =
  "https://pub-7ab93360540842b3a2a95eb59e2757ec.r2.dev";

/** Same ceiling as the dashboard and the Firebase Storage rules. */
export const MAX_EXERCISE_MEDIA_BYTES = 2 * 1024 * 1024;

const MAX_BASE64_CHARS = 2_800_000;

export interface ExerciseMediaFiles {
  image?: Buffer;
  video?: Buffer;
}

export function exerciseMediaKey(kind: "poster" | "video", id: string): string {
  return kind === "poster"
    ? `exercises/poster/${id}.jpg`
    : `exercises/video/${id}.mp4`;
}

export function exerciseMediaUrl(base: string, key: string): string {
  return `${base.replace(/\/+$/, "")}/${key}`;
}

export function isJpeg(bytes: Buffer): boolean {
  return bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
}

export function isMp4(bytes: Buffer): boolean {
  return bytes.length > 11 && bytes.subarray(4, 8).toString("ascii") === "ftyp";
}

export function parseExerciseMedia(
  raw: unknown,
): { ok: true; files: ExerciseMediaFiles } | { ok: false; message: string } {
  const data = (raw ?? {}) as Record<string, unknown>;
  const image = decodeMedia(data.imageBase64, "photo", isJpeg, "Choose a photo.");
  if (!image.ok) return image;
  const video = decodeMedia(data.videoBase64, "video", isMp4, "Choose an MP4 video.");
  if (!video.ok) return video;
  if (!image.buf && !video.buf) {
    return { ok: false, message: "Add a photo, a video, or both." };
  }
  return {
    ok: true,
    files: {
      ...(image.buf ? { image: image.buf } : {}),
      ...(video.buf ? { video: video.buf } : {}),
    },
  };
}

function decodeMedia(
  value: unknown,
  label: string,
  accept: (bytes: Buffer) => boolean,
  typeMessage: string,
): { ok: true; buf?: Buffer } | { ok: false; message: string } {
  if (value == null || value === "") return { ok: true };
  if (typeof value !== "string" || value.length > MAX_BASE64_CHARS) {
    return { ok: false, message: `That ${label} is over 2 MB.` };
  }
  const buf = Buffer.from(value, "base64");
  if (buf.length === 0 || buf.length > MAX_EXERCISE_MEDIA_BYTES) {
    return { ok: false, message: `That ${label} is over 2 MB.` };
  }
  if (!accept(buf)) return { ok: false, message: typeMessage };
  return { ok: true, buf };
}
