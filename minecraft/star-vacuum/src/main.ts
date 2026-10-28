import {
  BlockComponentTypes,
  EntityComponentTypes,
  system,
  world,
  type Block,
  type Player,
} from "@minecraft/server";
import { ITEM, VACUUM_COOLDOWN_CATEGORY } from "./core/ids";
import { TickQueue } from "./core/queue";
import { blockRadiusFor, blocksPerUseFor, radiusFor } from "./core/upgrades";
import { modeAllowsBlocks, modeAllowsItems } from "./core/settings";
import { INTERACTIVE_BLOCK, VACUUM_LIMITS, isGreenBlock, isSnowBlock } from "./core/vacuum";
import { maybeFindShard, openCodex, type UseSummary } from "./game/codex";
import { useEffects } from "./game/fx";
import { openMainMenu, registerMenuEntry } from "./game/menu";
import { afterUse, openGoals, showGuide, startGuideWatcher } from "./game/progress";
import { openSettings } from "./game/settings-menu";
import { sound } from "./game/ui";
import { registerDebugCommands } from "./game/debug";
import { backpackSink, forget, load } from "./game/store";
import { vacuumSteps, type VacuumReport } from "./game/vacuum";

/**
 * Global work budget: at most 24 entities/blocks handled per game tick across
 * all players. A full-range use (~32 items + 9 blocks) finishes in 2 ticks
 * for one player and degrades gracefully with many players.
 */
const queue = new TickQueue({
  budget: 24,
  maxJobs: 32,
  onError: (owner, e) => console.warn(`[star-vacuum] job for ${owner} failed: ${e}`),
});
system.runInterval(() => queue.tick(), 1);

/**
 * Tick of each player's last vacuum use. The cooldown is kept here rather than
 * read back from the item: the engine may start the item's own cooldown before
 * this event runs, which would block every use. The item cooldown is still
 * started so the hotbar shows it.
 */
const lastUse = new Map<string, number>();

function useVacuum(player: Player): void {
  const now = system.currentTick;
  if (now - (lastUse.get(player.id) ?? -Infinity) < VACUUM_LIMITS.cooldownTicks) return;
  if (queue.isBusy(player.id)) return;
  lastUse.set(player.id, now);
  if (load(player).backpackLocked) {
    player.onScreenDisplay.setActionBar({ translate: "starroad.data.newer" });
    return;
  }
  player.startItemCooldown(VACUUM_COOLDOWN_CATEGORY, VACUUM_LIMITS.cooldownTicks);

  const { upgrades, settings } = load(player);
  const range = upgrades.range;
  const sink = backpackSink(player);
  const fx = useEffects(player);
  const report: VacuumReport = { items: 0, blocks: 0, full: false };
  const found: UseSummary = { absorbed: 0, green: false, snow: false };
  const steps = vacuumSteps(
    player,
    {
      radius: radiusFor(range),
      blockRadius: blockRadiusFor(range),
      maxBlocks: blocksPerUseFor(range),
      items: modeAllowsItems(settings.mode),
      blocks: modeAllowsBlocks(settings.mode),
      exclude: new Set(settings.exclude),
    },
    sink,
    (e) => {
      found.absorbed++;
      fx.absorbed(e.location);
      if (e.kind === "block" && isGreenBlock(e.typeId)) found.green = true;
      if (e.kind === "block" && isSnowBlock(e.typeId)) found.snow = true;
    },
    report,
  );
  const accepted = queue.enqueue(player.id, steps, () => {
    if (!player.isValid) return;
    fx.finish();
    maybeFindShard(player, found);
    afterUse(player, found.absorbed);
    if (report.full) {
      player.onScreenDisplay.setActionBar({ translate: "starroad.vacuum.full" });
      sound(player, "note.bass");
    } else if (report.items + report.blocks > 0) {
      player.onScreenDisplay.setActionBar({
        translate: "starroad.vacuum.collected",
        with: [String(report.items), String(report.blocks)],
      });
    }
  });
  if (!accepted) player.onScreenDisplay.setActionBar({ translate: "starroad.vacuum.busy" });
}

const menuOpenTick = new Map<string, number>();

function openMenu(player: Player): void {
  // Both use events can fire for one tap; open the menu once.
  if (menuOpenTick.get(player.id) === system.currentTick) return;
  menuOpenTick.set(player.id, system.currentTick);
  // Defer to the next tick so the form opens after the use action has finished.
  system.run(() => void openMainMenu(player).catch((e) => console.warn(`[star-vacuum] ${e}`)));
}

registerMenuEntry({
  label: { translate: "starroad.menu.codex" },
  icon: "textures/items/shard_twinkle",
  open: openCodex,
});
registerMenuEntry({
  label: { translate: "starroad.menu.goals" },
  icon: "textures/items/star_trophy",
  open: openGoals,
});
registerMenuEntry({
  label: { translate: "starroad.menu.settings" },
  icon: "textures/items/star_vacuum",
  open: openSettings,
});
registerMenuEntry({
  label: { translate: "starroad.menu.help" },
  open: showGuide,
});

/** Item in the hotbar slot the player is holding. */
function heldItem(player: Player): string | undefined {
  return player
    .getComponent(EntityComponentTypes.Inventory)
    ?.container?.getItem(player.selectedSlotIndex)?.typeId;
}
startGuideWatcher(heldItem, () => world.getAllPlayers());

function onUse(player: Player, typeId: string | undefined): void {
  if (typeId === ITEM.vacuum) {
    if (player.isSneaking) openMenu(player);
    else useVacuum(player);
  } else if (typeId === ITEM.backpack) {
    openMenu(player);
  }
}

world.afterEvents.itemUse.subscribe(({ itemStack, source }) => onUse(source, itemStack.typeId));
// Tapping a block (common on touch screens) is a block interaction, not an item use.
// Cooldown and the one-job-per-player rule stop a double trigger when both fire.
// Blocks that do something when used (chests, doors, levers...) are left to the game.
world.afterEvents.playerInteractWithBlock.subscribe(
  ({ itemStack, player, block, isFirstEvent }) => {
    if (isFirstEvent && !isInteractiveBlock(block)) onUse(player, itemStack?.typeId);
  },
);

function isInteractiveBlock(block: Block): boolean {
  try {
    return (
      INTERACTIVE_BLOCK.test(block.typeId) ||
      block.getComponent(BlockComponentTypes.Inventory) !== undefined
    );
  } catch {
    return true; // unloaded or invalid: do nothing rather than guess
  }
}

// A player who dies mid-use stops vacuuming; what was already stored stays stored
// (every step is saved at once) and the rest stays on the ground.
world.afterEvents.entityDie.subscribe(
  ({ deadEntity }) => {
    if (deadEntity.typeId === "minecraft:player") queue.cancel(deadEntity.id);
  },
  { entityTypes: ["minecraft:player"] },
);

world.afterEvents.playerLeave.subscribe(({ playerId }) => {
  queue.cancel(playerId);
  menuOpenTick.delete(playerId);
  lastUse.delete(playerId);
  forget(playerId);
});

if (__DEV__) registerDebugCommands();
