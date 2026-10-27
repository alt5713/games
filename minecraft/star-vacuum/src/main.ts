import { system, world, type Player } from "@minecraft/server";
import { ITEM, VACUUM_COOLDOWN_CATEGORY } from "./core/ids";
import { blockRadiusFor, radiusFor } from "./core/upgrades";
import { VACUUM_LIMITS, isGreenBlock } from "./core/vacuum";
import { maybeFindShard, openCodex } from "./game/codex";
import { useEffects } from "./game/fx";
import { openMainMenu, registerMenuEntry } from "./game/menu";
import { backpackSink, forget, load } from "./game/store";
import { runVacuum } from "./game/vacuum";

function useVacuum(player: Player): void {
  if (player.getItemCooldown(VACUUM_COOLDOWN_CATEGORY) > 0) return;
  player.startItemCooldown(VACUUM_COOLDOWN_CATEGORY, VACUUM_LIMITS.cooldownTicks);
  const { range } = load(player).upgrades;
  const sink = backpackSink(player);
  let absorbed = 0;
  let absorbedGreen = false;
  const fx = useEffects(player);
  const report = runVacuum(
    player,
    { radius: radiusFor(range), blockRadius: blockRadiusFor(range) },
    sink,
    (e) => {
      absorbed++;
      fx.absorbed(e.location);
      if (e.kind === "block" && isGreenBlock(e.typeId)) absorbedGreen = true;
    },
  );
  sink.flush();
  fx.finish();
  maybeFindShard(player, absorbed, absorbedGreen);
  if (report.full) {
    player.onScreenDisplay.setActionBar({ translate: "starroad.vacuum.full" });
    player.playSound("note.bass");
  } else if (report.items + report.blocks > 0) {
    player.onScreenDisplay.setActionBar({
      translate: "starroad.vacuum.collected",
      with: [String(report.items), String(report.blocks)],
    });
  }
}

function openMenu(player: Player): void {
  // Defer to the next tick so the form opens after the use action has finished.
  system.run(() => void openMainMenu(player).catch((e) => console.warn(`[star-vacuum] ${e}`)));
}

registerMenuEntry({
  label: { translate: "starroad.menu.codex" },
  icon: "textures/items/shard_twinkle",
  open: openCodex,
});

world.afterEvents.itemUse.subscribe(({ itemStack, source }) => {
  if (itemStack.typeId === ITEM.vacuum) {
    if (source.isSneaking) openMenu(source);
    else useVacuum(source);
  } else if (itemStack.typeId === ITEM.backpack) {
    openMenu(source);
  }
});

world.afterEvents.playerLeave.subscribe(({ playerId }) => forget(playerId));
