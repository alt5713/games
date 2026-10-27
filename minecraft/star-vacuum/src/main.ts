import { world, type Player } from "@minecraft/server";
import { ITEM, VACUUM_COOLDOWN_CATEGORY } from "./core/ids";
import { VACUUM_LIMITS } from "./core/vacuum";
import { inventorySink } from "./game/inventory-sink";
import { runVacuum } from "./game/vacuum";

function useVacuum(player: Player): void {
  if (player.getItemCooldown(VACUUM_COOLDOWN_CATEGORY) > 0) return;
  player.startItemCooldown(VACUUM_COOLDOWN_CATEGORY, VACUUM_LIMITS.cooldownTicks);
  const report = runVacuum(player, { radius: 6, blockRadius: 1 }, inventorySink(player));
  if (report.items + report.blocks > 0)
    player.onScreenDisplay.setActionBar({
      translate: "starroad.vacuum.collected",
      with: [String(report.items), String(report.blocks)],
    });
}

world.afterEvents.itemUse.subscribe((event) => {
  if (event.itemStack.typeId === ITEM.vacuum) useVacuum(event.source);
});
