import { EntityComponentTypes, ItemStack, type Player } from "@minecraft/server";
import type { VacuumSink } from "./vacuum";

/** Phase-2 stand-in sink: puts vacuumed things straight into the player's inventory. */
export function inventorySink(player: Player): VacuumSink {
  const container = player.getComponent(EntityComponentTypes.Inventory)?.container;
  return {
    free(typeId) {
      if (!container) return 0;
      const max = new ItemStack(typeId).maxAmount;
      let free = 0;
      for (let i = 0; i < container.size; i++) {
        const s = container.getItem(i);
        if (!s) free += max;
        else if (s.typeId === typeId && s.isStackable) free += Math.max(0, s.maxAmount - s.amount);
      }
      return free;
    },
    add(typeId, amount) {
      if (!container) return;
      const max = new ItemStack(typeId).maxAmount;
      for (let left = amount; left > 0; left -= max) {
        const rest = container.addItem(new ItemStack(typeId, Math.min(max, left)));
        if (rest) player.dimension.spawnItem(rest, player.location);
      }
    },
  };
}
