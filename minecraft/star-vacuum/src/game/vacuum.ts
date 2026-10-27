import {
  EntityComponentTypes,
  GameMode,
  ItemComponentTypes,
  type Block,
  type Entity,
  type ItemStack,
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
  add(typeId: string, amount: number): void;
}

export interface VacuumSettings {
  /** Pickup radius for dropped items, in blocks. */
  radius: number;
  /** Radius of the block patch around the aimed-at block. */
  blockRadius: number;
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
  };
}

function center(block: Block): Vec3 {
  return { x: block.location.x + 0.5, y: block.location.y + 0.5, z: block.location.z + 0.5 };
}

/** Collects dropped items around the player. */
function vacuumItems(
  player: Player,
  settings: VacuumSettings,
  sink: VacuumSink,
  onAbsorb: (e: AbsorbEvent) => void,
  report: VacuumReport,
): void {
  const entities = player.dimension.getEntities({
    type: "minecraft:item",
    location: player.location,
    maxDistance: settings.radius,
  });
  const targets = selectTargets(
    player.location,
    entities as Entity[],
    settings.radius,
    VACUUM_LIMITS.maxItemsPerUse,
  );
  for (const entity of targets) {
    if (!entity.isValid) continue;
    const stack = entity.getComponent(EntityComponentTypes.Item)?.itemStack;
    if (!stack || rejectItem(itemInfo(stack))) continue;
    const { take, leave } = splitIntake(stack.amount, sink.free(stack.typeId));
    if (take === 0) {
      report.full = true;
      continue;
    }
    const location = entity.location;
    sink.add(stack.typeId, take);
    entity.remove();
    if (leave > 0) {
      const rest = stack.clone();
      rest.amount = leave;
      player.dimension.spawnItem(rest, location);
      report.full = true;
    }
    report.items += take;
    onAbsorb({ kind: "item", typeId: stack.typeId, location });
  }
}

/** Pulls allow-listed blocks around the block the player is looking at. */
function vacuumBlocks(
  player: Player,
  settings: VacuumSettings,
  sink: VacuumSink,
  withDrops: boolean,
  onAbsorb: (e: AbsorbEvent) => void,
  report: VacuumReport,
): void {
  const hit = player.getBlockFromViewDirection({
    maxDistance: VACUUM_LIMITS.blockReach,
    includeLiquidBlocks: false,
    includePassableBlocks: true,
  });
  if (!hit) return;
  const base = hit.block.location;
  // Top-down so plants go before the ground they stand on.
  const offsets = sphereOffsets(settings.blockRadius).sort((a, b) => b.y - a.y);
  let removed = 0;
  for (const o of offsets) {
    if (removed >= VACUUM_LIMITS.maxBlocksPerUse) break;
    const block = player.dimension.getBlock({ x: base.x + o.x, y: base.y + o.y, z: base.z + o.z });
    if (!block?.isValid) continue;
    const drop = blockDrop(block.typeId);
    if (drop === undefined) continue;
    if (withDrops && drop) {
      if (sink.free(drop.typeId) < drop.amount) {
        report.full = true;
        continue;
      }
      sink.add(drop.typeId, drop.amount);
    }
    const typeId = block.typeId;
    const location = center(block);
    block.setType("minecraft:air");
    removed++;
    report.blocks++;
    onAbsorb({ kind: "block", typeId, location });
  }
}

/** One vacuum use. Applies the game-mode rules; never throws for unloaded chunks. */
export function runVacuum(
  player: Player,
  settings: VacuumSettings,
  sink: VacuumSink,
  onAbsorb: (e: AbsorbEvent) => void = () => {},
): VacuumReport {
  const rules = rulesFor(gameModeKind(player.getGameMode()));
  const report: VacuumReport = { items: 0, blocks: 0, full: false };
  if (rules.items) vacuumItems(player, settings, sink, onAbsorb, report);
  if (rules.blocks) vacuumBlocks(player, settings, sink, rules.blockDrops, onAbsorb, report);
  return report;
}
