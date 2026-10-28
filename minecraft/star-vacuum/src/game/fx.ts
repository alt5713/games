import type { Player } from "@minecraft/server";
import { MAX_TRAILS_PER_USE, trailPoints } from "../core/fx";
import type { Vec3 } from "../core/vector";
import { hasGoldTrail } from "./progress";
import { load } from "./store";
import { sound } from "./ui";

export const SPARKLE = "starroad:star_sparkle";
/** Cosmetic reward for reaching every goal. */
export const SPARKLE_GOLD = "starroad:star_sparkle_gold";

/** Per-use effects helper: a sparkle trail per absorb (capped) and one sound at the end. */
export function useEffects(player: Player) {
  const particle = hasGoldTrail(player) ? SPARKLE_GOLD : SPARKLE;
  const particles = load(player).settings.fx;
  let trails = 0;
  return {
    absorbed(from: Vec3): void {
      if (trails++ >= MAX_TRAILS_PER_USE || !particles) return;
      const chest = { x: player.location.x, y: player.location.y + 1.1, z: player.location.z };
      for (const p of trailPoints(from, chest)) {
        try {
          player.dimension.spawnParticle(particle, p);
        } catch {
          // Location not loaded (far edge of the range); effects are optional.
        }
      }
    },
    finish(): void {
      if (trails > 0) sound(player, "random.pop", { pitch: 1.6, volume: 0.5 });
    },
  };
}
