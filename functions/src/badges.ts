/**
 * Constant badge catalogue shared between Cloud Functions and Dart.
 */

export type BadgeId =
  | "first_session"
  | "iron_week"
  | "streak_10"
  | "streak_30"
  | "century"
  | "early_riser"
  | "class_regular"
  | "heavy_hitter"
  | "year_one";

export interface BadgeDefinition {
  id: BadgeId;
  name: string;
  note: string;
}

export const BADGE_CATALOGUE: readonly BadgeDefinition[] = [
  { id: "first_session", name: "First Session", note: "Logged day one" },
  { id: "iron_week", name: "Iron Week", note: "4 in 7 days" },
  { id: "streak_10", name: "10 Day Streak", note: "Hit 10 days" },
  { id: "streak_30", name: "30 Day Streak", note: "Hit 30 days" },
  { id: "century", name: "Century", note: "100 sessions" },
  { id: "early_riser", name: "Early Riser", note: "5 dawn classes" },
  { id: "class_regular", name: "Class Regular", note: "20 group classes" },
  { id: "heavy_hitter", name: "Heavy Hitter", note: "100kg lift" },
  { id: "year_one", name: "Year One", note: "12 months in" },
] as const;

export const BADGE_BY_ID: Record<string, BadgeDefinition> = Object.fromEntries(
  BADGE_CATALOGUE.map((badge) => [badge.id, badge])
);
