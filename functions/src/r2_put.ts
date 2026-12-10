import { createHash, createHmac, type BinaryLike } from "node:crypto";
import https from "node:https";

/**
 * Writes one object to Cloudflare R2 with the S3 API.
 *
 * R2 speaks SigV4. The region name it expects is the literal `auto`.
 */
export function putR2Object(options: {
  accountId: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucket: string;
  key: string;
  body: Buffer;
  contentType: string;
  cacheControl: string;
}): Promise<void> {
  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, "");
  const dateStamp = amzDate.slice(0, 8);
  const host = `${options.accountId}.r2.cloudflarestorage.com`;
  const path = `/${options.bucket}/${encodeKey(options.key)}`;
  const payloadHash = createHash("sha256").update(options.body).digest("hex");
  const canonicalHeaders =
    `cache-control:${options.cacheControl}\n` +
    `content-type:${options.contentType}\n` +
    `host:${host}\n` +
    `x-amz-content-sha256:${payloadHash}\n` +
    `x-amz-date:${amzDate}\n`;
  const signedHeaders =
    "cache-control;content-type;host;x-amz-content-sha256;x-amz-date";
  const canonicalRequest = r2CanonicalRequest({
    path,
    canonicalHeaders,
    signedHeaders,
    payloadHash,
  });
  const scope = `${dateStamp}/auto/s3/aws4_request`;
  const stringToSign = [
    "AWS4-HMAC-SHA256",
    amzDate,
    scope,
    createHash("sha256").update(canonicalRequest).digest("hex"),
  ].join("\n");
  const signature = createHmac("sha256", signatureKey(options.secretAccessKey, dateStamp))
    .update(stringToSign)
    .digest("hex");
  const authorization =
    `AWS4-HMAC-SHA256 Credential=${options.accessKeyId}/${scope}, ` +
    `SignedHeaders=${signedHeaders}, Signature=${signature}`;

  return new Promise((resolve, reject) => {
    const req = https.request(
      {
        method: "PUT",
        hostname: host,
        path,
        headers: {
          "cache-control": options.cacheControl,
          "content-type": options.contentType,
          "content-length": options.body.length,
          "x-amz-content-sha256": payloadHash,
          "x-amz-date": amzDate,
          authorization,
        },
      },
      (res) => {
        res.resume();
        res.on("end", () => {
          if (res.statusCode != null && res.statusCode >= 200 && res.statusCode < 300) {
            resolve();
            return;
          }
          reject(new Error(`R2 upload failed (${res.statusCode ?? 0})`));
        });
      },
    );
    req.on("error", reject);
    req.end(options.body);
  });
}

/**
 * SigV4 canonical request.
 *
 * `canonicalHeaders` must already end with a newline. Joining it to the
 * signed-header names then leaves the blank line AWS requires. Removing
 * that blank line makes R2 reject the upload as a bad signature.
 */
export function r2CanonicalRequest(input: {
  path: string;
  canonicalHeaders: string;
  signedHeaders: string;
  payloadHash: string;
}): string {
  return [
    "PUT",
    input.path,
    "",
    input.canonicalHeaders,
    input.signedHeaders,
    input.payloadHash,
  ].join("\n");
}

function encodeKey(key: string): string {
  return key.split("/").map((part) => encodeURIComponent(part)).join("/");
}

function signatureKey(secret: string, dateStamp: string): Buffer {
  const date = hmac(`AWS4${secret}`, dateStamp);
  const region = hmac(date, "auto");
  const service = hmac(region, "s3");
  return hmac(service, "aws4_request");
}

function hmac(key: BinaryLike, value: string): Buffer {
  return createHmac("sha256", key).update(value).digest();
}
