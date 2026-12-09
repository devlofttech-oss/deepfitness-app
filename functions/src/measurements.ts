import { FieldValue, Timestamp } from "firebase-admin/firestore";
import {
  onDocumentCreated,
  onDocumentDeleted,
} from "firebase-functions/v2/firestore";
import { pickLatestWeight, type MeasurementSample } from "./measurement_rules";
import { Collections, db } from "./shared";

function toMillis(value: unknown): number | null {
  if (value instanceof Timestamp) return value.toMillis();
  if (value instanceof Date) return value.getTime();
  return null;
}

async function syncCurrentWeight(memberId: string): Promise<void> {
  if (!memberId) return;
  const memberRef = db.collection(Collections.members).doc(memberId);
  const memberSnap = await memberRef.get();
  if (!memberSnap.exists || memberSnap.data()?.deletedAt != null) return;

  // Fetch recent measurements using the (memberId ASC, measuredAt DESC) index
  // and filter out soft-deleted entries in memory.
  const snap = await db
    .collection(Collections.measurements)
    .where("memberId", "==", memberId)
    .orderBy("measuredAt", "desc")
    .limit(10)
    .get();

  const samples: MeasurementSample[] = snap.docs.map((doc) => {
    const data = doc.data();
    return {
      id: doc.id,
      weight: typeof data.weight === "number" ? data.weight : null,
      measuredAtMs: toMillis(data.measuredAt),
      createdAtMs: toMillis(data.createdAt),
      deletedAtMs: toMillis(data.deletedAt),
    };
  });

  const latestWeight = pickLatestWeight(samples);
  const currentWeight = memberSnap.data()?.currentWeight ?? null;
  if (currentWeight === latestWeight) return;

  await memberRef.update({
    currentWeight: latestWeight,
    updatedAt: FieldValue.serverTimestamp(),
  });
}

/**
 * Mirrors the newest measurement's weight onto `members/{uid}.currentWeight`,
 * so backdating an older entry never overwrites a more recent weight.
 */
export const onMeasurementCreated = onDocumentCreated(
  "measurements/{measurementId}",
  async (event) => {
    const memberId = event.data?.data()?.memberId;
    if (typeof memberId !== "string" || !memberId) return;
    await syncCurrentWeight(memberId);
  },
);

/**
 * Recomputes `members/{uid}.currentWeight` when a member deletes a weight log
 * entry, falling back to the next most recent entry (or null if none remain).
 */
export const onMeasurementDeleted = onDocumentDeleted(
  "measurements/{measurementId}",
  async (event) => {
    const memberId = event.data?.data()?.memberId;
    if (typeof memberId !== "string" || !memberId) return;
    await syncCurrentWeight(memberId);
  },
);
