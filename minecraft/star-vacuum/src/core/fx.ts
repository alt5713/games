import { lerp, type Vec3 } from "./vector";

/** Sparkles drawn per absorbed thing, from the target toward the player's chest. */
export const TRAIL_POINTS = 3;
/** Absorbs per use that get a sparkle trail (more would only add particle spam). */
export const MAX_TRAILS_PER_USE = 12;

export function trailPoints(from: Vec3, to: Vec3, points = TRAIL_POINTS): Vec3[] {
  const n = Math.max(1, Math.floor(points));
  return Array.from({ length: n }, (_, i) => lerp(from, to, i / n));
}
