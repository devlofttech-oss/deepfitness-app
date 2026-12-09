import { logger } from "firebase-functions";
import { onDocumentCreated } from "firebase-functions/v2/firestore";

import { trainerLinkFrom } from "./member_rules";
import { Collections, db, onUpdate, pushToMember } from "./shared";

/**
 * Notifies a member when a trainer or admin assigns a new workout plan, and
 * makes the plan's coach the member's trainer (§9.2b), so the profile's
 * trainer card follows whoever is coaching them now.
 */
export const onAssignedPlanCreated = onDocumentCreated(
  `${Collections.assignedPlans}/{planId}`,
  async (event) => {
    const data = event.data?.data();
    if (!data || data.deletedAt != null) return;

    const memberId = String(data.memberId ?? "").trim();
    if (!memberId) return;

    await linkTrainer(memberId, data).catch((error) => {
      logger.warn(
        `Trainer link failed for ${memberId} (${event.params.planId}).`,
        error
      );
    });

    const planTitle = String(data.title ?? "").trim() || "your workout plan";
    const assignedBy = String(data.assignedBy ?? "").trim();

    let trainerName = String(data.assignedByName ?? "").trim();
    if (!trainerName && assignedBy) {
      const staffSnap = await db
        .collection(Collections.staffDirectory)
        .doc(assignedBy)
        .get();
      trainerName = String(staffSnap.data()?.name ?? "").trim();
      if (!trainerName) {
        const memberSnap = await db
          .collection(Collections.members)
          .doc(assignedBy)
          .get();
        trainerName = String(memberSnap.data()?.name ?? "").trim();
      }
    }
    if (!trainerName) trainerName = "Your coach";

    const weeks =
      typeof data.weeks === "number" && Number.isFinite(data.weeks)
        ? Math.trunc(data.weeks)
        : 1;
    const body =
      weeks > 1
        ? `${planTitle} (${weeks} weeks) is ready to start.`
        : `${planTitle} is ready to start.`;

    try {
      await pushToMember(
        memberId,
        {
          title: `${trainerName} assigned a plan`,
          body,
        },
        {
          route: "/plan",
          type: "plan_assigned",
          sourceId: event.params.planId,
          assignedPlanId: event.params.planId,
        },
        { category: "reminders" }
      );
    } catch (error) {
      logger.warn(
        `Plan assignment push failed for ${memberId} (${event.params.planId}).`,
        error
      );
    }
  }
);

/** Points `members/{memberId}` at the plan's coach when that has changed. */
async function linkTrainer(
  memberId: string,
  plan: Record<string, unknown>
): Promise<void> {
  const pick = (v: unknown) => (typeof v === "string" ? v.trim() : "");
  const coachId = pick(plan.coachId) || pick(plan.assignedBy);
  if (!coachId) return;

  const memberRef = db.collection(Collections.members).doc(memberId);
  const [coachSnap, memberSnap] = await Promise.all([
    db.collection(Collections.members).doc(coachId).get(),
    memberRef.get(),
  ]);
  const link = trainerLinkFrom(
    plan,
    coachSnap.exists ? { id: coachSnap.id, data: coachSnap.data() ?? {} } : null,
    memberSnap.data()
  );
  if (!link) return;
  await memberRef.update({ ...link, ...onUpdate() });
}
