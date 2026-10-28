import { NS } from "./ids";
import { distanceSq, type Vec3 } from "./vector";

export type GameModeKind = "survival" | "creative" | "adventure" | "spectator";

export interface VacuumRules {
  /** May pick up dropped item entities. */
  items: boolean;
  /** May remove allow-listed blocks. */
  blocks: boolean;
  /** Removed blocks put their drop into the backpack (creative removes without drops, like vanilla). */
  blockDrops: boolean;
  /** Ignore the player's capacity upgrade and use the top tier. */
  maxCapacity: boolean;
}

/**
 * Game-mode rules:
 * - survival: items + allow-listed blocks, drops go to the backpack, capacity from upgrades.
 * - creative: items + blocks; blocks vanish without drops (vanilla creative breaking), top-tier capacity.
 * - adventure: items only — adventure players may not break blocks.
 * - spectator: nothing.
 */
export function rulesFor(mode: GameModeKind): VacuumRules {
  switch (mode) {
    case "survival":
      return { items: true, blocks: true, blockDrops: true, maxCapacity: false };
    case "creative":
      return { items: true, blocks: true, blockDrops: false, maxCapacity: true };
    case "adventure":
      return { items: true, blocks: false, blockDrops: false, maxCapacity: false };
    case "spectator":
      return { items: false, blocks: false, blockDrops: false, maxCapacity: false };
  }
}

/** What the vacuum needs to know about a dropped item stack. */
export interface ItemInfo {
  typeId: string;
  amount: number;
  hasNameTag: boolean;
  loreLines: number;
  enchantments: number;
  /** Item has a durability component (tools, armor): never stored, the backpack keeps only type + count. */
  hasDurability: boolean;
  /** Script data other add-ons attached to the stack; would be lost as "type + count". */
  dynamicProperties: number;
  /**
   * The stack differs from a fresh stack of its type (hidden variant data the
   * API does not expose). Only meaningful for stackable items.
   */
  differsFromPlain: boolean;
}

export type ItemRejectReason =
  "own_item" | "container_item" | "custom_data" | "variant_data" | "durability" | "invalid_amount";

/** Items whose contents or data would be lost if reduced to "type + count". */
const CONTAINER_PATTERNS = [/shulker_box$/, /(^|:)bundle$/, /_bundle$/];

/**
 * Item types whose stacks carry a variant the 2.0 API cannot read or recreate
 * (potion effect, book text, map, firework, banner pattern, ...). A plain
 * `new ItemStack(typeId)` would turn them into the default variant, so they stay on the ground.
 */
const VARIANT_PATTERNS = [
  /(^|:)(splash_|lingering_)?potion$/,
  /(^|:)tipped_arrow$/,
  /(^|:)(written|writable|enchanted)_book$/,
  /(^|:)filled_map$/,
  /(^|:)firework_(rocket|star)$/,
  /(^|:)([a-z_]+_)?banner$/,
  /(^|:)goat_horn$/,
  /(^|:)suspicious_stew$/,
  /(^|:)ominous_bottle$/,
  /(^|:)decorated_pot$/,
  /(^|:)(axolotl|tropical_fish)_bucket$/,
];

export function rejectItem(info: ItemInfo): ItemRejectReason | undefined {
  if (!Number.isInteger(info.amount) || info.amount <= 0) return "invalid_amount";
  if (info.typeId.startsWith(`${NS}:`)) return "own_item";
  if (CONTAINER_PATTERNS.some((re) => re.test(info.typeId))) return "container_item";
  if (info.hasNameTag || info.loreLines > 0 || info.enchantments > 0 || info.dynamicProperties > 0)
    return "custom_data";
  if (VARIANT_PATTERNS.some((re) => re.test(info.typeId)) || info.differsFromPlain)
    return "variant_data";
  if (info.hasDurability) return "durability";
  return undefined;
}

export interface BlockDrop {
  typeId: string;
  amount: number;
}

/**
 * Blocks the vacuum may pull up, with what they turn into. Only loose, natural,
 * shovel/hand-breakable blocks without block entities — never builds, ores or
 * anything a player would miss. `null` = removed without a drop (plants).
 */
export const BLOCK_ALLOWLIST: Readonly<Record<string, BlockDrop | null>> = {
  "minecraft:dirt": { typeId: "minecraft:dirt", amount: 1 },
  "minecraft:coarse_dirt": { typeId: "minecraft:coarse_dirt", amount: 1 },
  "minecraft:grass_block": { typeId: "minecraft:dirt", amount: 1 },
  "minecraft:podzol": { typeId: "minecraft:dirt", amount: 1 },
  "minecraft:mycelium": { typeId: "minecraft:dirt", amount: 1 },
  "minecraft:sand": { typeId: "minecraft:sand", amount: 1 },
  "minecraft:red_sand": { typeId: "minecraft:red_sand", amount: 1 },
  "minecraft:gravel": { typeId: "minecraft:gravel", amount: 1 },
  "minecraft:soul_sand": { typeId: "minecraft:soul_sand", amount: 1 },
  "minecraft:soul_soil": { typeId: "minecraft:soul_soil", amount: 1 },
  "minecraft:snow_layer": null,
  "minecraft:short_grass": null,
  "minecraft:fern": null,
  "minecraft:dead_bush": null,
};

export function isAllowedBlock(typeId: string): boolean {
  return Object.prototype.hasOwnProperty.call(BLOCK_ALLOWLIST, typeId);
}

export function blockDrop(typeId: string): BlockDrop | null | undefined {
  return isAllowedBlock(typeId) ? BLOCK_ALLOWLIST[typeId] : undefined;
}

const GREEN_BLOCKS = new Set([
  "minecraft:grass_block",
  "minecraft:podzol",
  "minecraft:mycelium",
  "minecraft:short_grass",
  "minecraft:fern",
]);

/** Living, green allow-listed blocks (used by the sprout-shard rule). */
export function isGreenBlock(typeId: string): boolean {
  return GREEN_BLOCKS.has(typeId);
}

/** Snow blocks (used by the frost-shard rule). */
export function isSnowBlock(typeId: string): boolean {
  return typeId === "minecraft:snow_layer";
}

/** Blocks the game does something with when used; tapping them never runs the vacuum. */
export const INTERACTIVE_BLOCK =
  /(door|gate|button|lever|chest|barrel|shulker_box|hopper|dispenser|dropper|crafter|furnace|smoker|crafting_table|table|anvil|bed|bell|note_block|noteblock|repeater|comparator|beacon|brewing_stand|cauldron|lectern|loom|grindstone|stonecutter|composter|jukebox|respawn_anchor|sign|daylight_detector|cake|candle|flower_pot|campfire|bookshelf|vault|decorated_pot|frame|lodestone|beehive|bee_nest|command_block|structure_block|jigsaw)/;

/** Per-use caps; the global per-tick budget lives in the work queue. */
export const VACUUM_LIMITS = {
  /** Dropped item entities pulled by one use. */
  maxItemsPerUse: 32,
  /** How far the player can aim at a block to vacuum it. */
  blockReach: 6,
  /** Cooldown between uses, in ticks (20 = 1 s). */
  cooldownTicks: 10,
} as const;

export interface Located {
  location: Vec3;
}

/** Targets inside `radius`, nearest first, at most `limit`. */
export function selectTargets<T extends Located>(
  origin: Vec3,
  candidates: readonly T[],
  radius: number,
  limit: number,
): T[] {
  const r2 = radius * radius;
  return candidates
    .map((c) => ({ c, d: distanceSq(origin, c.location) }))
    .filter((e) => e.d <= r2)
    .sort((a, b) => a.d - b.d)
    .slice(0, Math.max(0, limit))
    .map((e) => e.c);
}

/** Integer offsets within a sphere of `radius`, nearest first (for scanning blocks around a hit). */
export function sphereOffsets(radius: number): Vec3[] {
  const r = Math.max(0, Math.floor(radius));
  const out: Vec3[] = [];
  // "0 - r" instead of "-r" so radius 0 yields +0, not -0.
  for (let x = 0 - r; x <= r; x++)
    for (let y = 0 - r; y <= r; y++)
      for (let z = 0 - r; z <= r; z++) if (x * x + y * y + z * z <= r * r) out.push({ x, y, z });
  return out.sort(
    (a, b) => distanceSq(a, { x: 0, y: 0, z: 0 }) - distanceSq(b, { x: 0, y: 0, z: 0 }),
  );
}

/** How much of a stack fits: take what the free space allows, leave the rest on the ground. */
export function splitIntake(amount: number, free: number): { take: number; leave: number } {
  const take = Math.max(0, Math.min(amount, Math.floor(free)));
  return { take, leave: amount - take };
}
