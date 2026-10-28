import {
  EntityComponentTypes,
  GameMode,
  ItemComponentTypes,
  ItemStack,
  type Block,
  type Entity,
  type Player,
} from "@minecraft/server";
import {
  VACUUM_LIMITS,
  blockDrop,
  rejectItem,
  rulesFor,
  selectTargets,
  sphereOffsets,
  splitIntake,
  type GameModeKind,
  type ItemInfo,
} from "../core/vacuum";
import type { Vec3 } from "../core/vector";

/** Where vacuumed things go. */
export interface VacuumSink {
  /** How many more of `typeId` can be stored right now. */
  free(typeId: string): number;
  /** Stores up to `amount`; returns how many were actually stored. */
  add(typeId: string, amount: number): number;
}

export interface VacuumSettings {
  /** Pickup radius for dropped items, in blocks. */
  radius: number;
  /** Radius of the block patch around the aimed-at block. */
  blockRadius: number;
  /** Most blocks one use may pull. */
  maxBlocks: number;
  /** Vacuum mode switches (items only / blocks only / both). */
  items: boolean;
  blocks: boolean;
  /** Item and block ids to leave alone (the player's filter). */
  exclude: ReadonlySet<string>;
}

export interface AbsorbEvent {
  kind: "item" | "block";
  typeId: string;
  location: Vec3;
}

export interface VacuumReport {
  items: number;
  blocks: number;
  /** Something was in range but the sink had no room. */
  full: boolean;
}

export function gameModeKind(mode: GameMode): GameModeKind {
  switch (mode) {
    case GameMode.Creative:
      return "creative";
    case GameMode.Adventure:
      return "adventure";
    case GameMode.Spectator:
      return "spectator";
    default:
      return "survival";
  }
}

export function itemInfo(stack: ItemStack): ItemInfo {
  return {
    typeId: stack.typeId,
    amount: stack.amount,
    hasNameTag: stack.nameTag !== undefined,
    loreLines: stack.getLore().length,
    enchantments: stack.getComponent(ItemComponentTypes.Enchantable)?.getEnchantments().length ?? 0,
    hasDurability: stack.hasComponent(ItemComponentTypes.Durability),
    dynamicProperties: stack.getDynamicPropertyIds().length,
    differsFromPlain: stack.isStackable && !stackableWithPlain(stack),
  };
}

/** Stores into the sink; a failing save counts as nothing stored. */
function safeAdd(sink: VacuumSink, typeId: string, amount: number): number {
  try {
    return sink.add(typeId, amount);
  } catch (e) {
    console.warn(`[star-vacuum] could not store ${typeId}: ${e}`);
    return 0;
  }
}

/**
 * Drops items that were taken but could not be stored back into the world:
 * at `location`, or at the player's feet if that spot is no longer loaded.
 */
function putBack(player: Player, stack: ItemStack, location: Vec3): void {
  try {
    player.dimension.spawnItem(stack, location);
  } catch {
    try {
      player.dimension.spawnItem(stack, player.location);
    } catch (e) {
      console.warn(`[star-vacuum] could not return ${stack.amount} ${stack.typeId}: ${e}`);
    }
  }
}

function center(block: Block): Vec3 {
  return { x: block.location.x + 0.5, y: block.location.y + 0.5, z: block.location.z + 0.5 };
}

function stackableWithPlain(stack: ItemStack): boolean {
  try {
    return stack.isStackableWith(new ItemStack(stack.typeId, 1));
  } catch {
    return false; // type cannot be created from its id: not storable as type + count
  }
}

/** Re-checked before every step: false once the job must stop. */
type Guard = () => boolean;

/** Collects dropped items around the player; yields once per entity. */
function* vacuumItems(
  player: Player,
  ok: Guard,
  settings: VacuumSettings,
  sink: VacuumSink,
  onAbsorb: (e: AbsorbEvent) => void,
  report: VacuumReport,
): Generator<void> {
  const entities = player.dimension.getEntities({
    type: "minecraft:item",
    location: player.location,
    maxDistance: settings.radius,
    closest: VACUUM_LIMITS.maxItemsPerUse, // bounded even next to a huge pile of drops
  });
  const targets = selectTargets(
    player.location,
    entities as Entity[],
    settings.radius,
    VACUUM_LIMITS.maxItemsPerUse,
  );
  yield; // the query itself is one unit of work
  for (const entity of targets) {
    yield;
    // Work is spread over ticks: the player, the item or the rules may have changed.
    if (!ok()) return;
    if (!entity.isValid) continue;
    const stack = entity.getComponent(EntityComponentTypes.Item)?.itemStack;
    if (!stack || settings.exclude.has(stack.typeId) || rejectItem(itemInfo(stack))) continue;
    const { take } = splitIntake(stack.amount, sink.free(stack.typeId));
    if (take === 0) {
      report.full = true;
      continue;
    }
    const location = entity.location;
    // Remove first, store second: an item that cannot be removed is never
    // stored (no duplicate), and anything not stored is put back (no loss).
    try {
      entity.remove();
    } catch {
      continue;
    }
    const stored = safeAdd(sink, stack.typeId, take);
    const back = stack.amount - stored;
    if (back > 0) {
      const rest = stack.clone();
      rest.amount = back;
      putBack(player, rest, location);
      report.full = true;
    }
    if (stored === 0) continue;
    report.items += stored;
    onAbsorb({ kind: "item", typeId: stack.typeId, location });
  }
}

/** Pulls allow-listed blocks around the block the player is looking at; yields once per block. */
function* vacuumBlocks(
  player: Player,
  ok: Guard,
  settings: VacuumSettings,
  sink: VacuumSink,
  withDrops: boolean,
  onAbsorb: (e: AbsorbEvent) => void,
  report: VacuumReport,
): Generator<void> {
  if (!ok()) return;
  let hit;
  try {
    hit = player.getBlockFromViewDirection({
      maxDistance: VACUUM_LIMITS.blockReach,
      includeLiquidBlocks: false,
      includePassableBlocks: true,
    });
  } catch {
    return; // aiming into an unloaded or out-of-world spot
  }
  if (!hit) return;
  const base = hit.block.location;
  const dimension = player.dimension;
  const { min, max } = dimension.heightRange;
  // Top-down so plants go before the ground they stand on.
  const offsets = sphereOffsets(settings.blockRadius)
    .sort((a, b) => b.y - a.y)
    .map((o) => ({ x: base.x + o.x, y: base.y + o.y, z: base.z + o.z }))
    .filter((p) => p.y >= min && p.y <= max); // nothing to vacuum outside the world
  let removed = 0;
  for (const at of offsets) {
    if (removed >= settings.maxBlocks) break;
    yield;
    if (!ok()) return;
    let block: Block | undefined;
    try {
      block = dimension.getBlock(at);
    } catch {
      continue; // chunk edge: that part of the patch is not loaded
    }
    if (!block?.isValid) continue;
    const drop = blockDrop(block.typeId);
    if (drop === undefined || settings.exclude.has(block.typeId)) continue;
    if (drop && settings.exclude.has(drop.typeId)) continue;
    if (withDrops && drop && sink.free(drop.typeId) < drop.amount) {
      report.full = true;
      continue;
    }
    const typeId = block.typeId;
    const location = center(block);
    // Break first, store second: a block that cannot be broken gives nothing.
    try {
      block.setType("minecraft:air");
    } catch {
      continue;
    }
    if (withDrops && drop) {
      const stored = safeAdd(sink, drop.typeId, drop.amount);
      if (stored < drop.amount) {
        putBack(player, new ItemStack(drop.typeId, drop.amount - stored), location);
        report.full = true;
      }
    }
    removed++;
    report.blocks++;
    onAbsorb({ kind: "block", typeId, location });
  }
}

/**
 * One vacuum use as resumable work: each step handles one entity or block, so
 * the tick queue can cap how much runs per tick. `report` fills in as it goes.
 * The rules are fixed when the player uses the vacuum; if the game mode,
 * dimension or the player changes before the work is done, the rest is skipped.
 */
export function vacuumSteps(
  player: Player,
  settings: VacuumSettings,
  sink: VacuumSink,
  onAbsorb: (e: AbsorbEvent) => void,
  report: VacuumReport,
): Generator<void> {
  const mode = player.getGameMode();
  const dimensionId = player.dimension.id;
  const rules = rulesFor(gameModeKind(mode));
  const ok = () =>
    player.isValid && player.dimension.id === dimensionId && player.getGameMode() === mode;
  return (function* () {
    if (rules.items && settings.items)
      yield* vacuumItems(player, ok, settings, sink, onAbsorb, report);
    if (rules.blocks && settings.blocks)
      yield* vacuumBlocks(player, ok, settings, sink, rules.blockDrops, onAbsorb, report);
  })();
}
