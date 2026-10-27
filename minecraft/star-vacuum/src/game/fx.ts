import type { Player } from "@minecraft/server";
import { MAX_TRAILS_PER_USE, trailPoints } from "../core/fx";
import type { Vec3 } from "../core/vector";

export const SPARKLE = "starroad:star_sparkle";

/** Per-use effects helper: a sparkle trail per absorb (capped) and one sound at the end. */
export function useEffects(player: Player) {
  let trails = 0;
  return {
    absorbed(from: Vec3): void {
      if (trails++ >= MAX_TRAILS_PER_USE) return;
      const chest = { x: player.location.x, y: player.location.y + 1.1, z: player.location.z };
      for (const p of trailPoints(from, chest)) {
        try {
          player.dimension.spawnParticle(SPARKLE, p);
        } catch {
          // Location not loaded (far edge of the range); effects are optional.
        }
      }
    },
    finish(): void {
      if (trails > 0) player.playSound("random.pop", { pitch: 1.6, volume: 0.5 });
    },
  };
}
