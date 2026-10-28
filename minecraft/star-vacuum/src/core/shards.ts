import { SHARD_IDS, type ShardId } from "./ids";

/** Where and when a vacuum use happened — decides which shards can appear. */
export interface ShardContext {
  /** World time of day, 0..23999 (0 = sunrise, 6000 = noon, 12000 = sunset, 18000 = midnight). */
  timeOfDay: number;
  /** Player's Y coordinate. */
  y: number;
  inWater: boolean;
  /** At least one grass/fern-like block was vacuumed this use. */
  absorbedGreen: boolean;
  /** At least one snow layer was vacuumed this use. */
  absorbedSnow: boolean;
  dimension: "overworld" | "nether" | "the_end" | "other";
}

export interface ShardDef {
  id: ShardId;
  /** Relative pick weight among the shards that are eligible right now. */
  weight: number;
  rarity: "common" | "uncommon" | "rare" | "epic";
  eligible(ctx: ShardContext): boolean;
}

const inWindow = (t: number, from: number, to: number): boolean => t >= from && t < to;
const isTwilight = (t: number): boolean =>
  inWindow(t, 11500, 13500) || inWindow(t, 22500, 24000) || inWindow(t, 0, 1000);
const isNight = (t: number): boolean => inWindow(t, 13000, 23000);

export const AURORA_MIN_Y = 100;
/** Hush shards also show up this deep in the overworld (deepslate depths). */
export const HUSH_MAX_Y = 0;

export const SHARDS: Readonly<Record<ShardId, ShardDef>> = {
  twinkle: { id: "twinkle", weight: 10, rarity: "common", eligible: () => true },
  sunset: {
    id: "sunset",
    weight: 8,
    rarity: "uncommon",
    eligible: (c) => c.dimension === "overworld" && isTwilight(c.timeOfDay),
  },
  ripple: { id: "ripple", weight: 8, rarity: "uncommon", eligible: (c) => c.inWater },
  sprout: { id: "sprout", weight: 8, rarity: "uncommon", eligible: (c) => c.absorbedGreen },
  frost: { id: "frost", weight: 8, rarity: "uncommon", eligible: (c) => c.absorbedSnow },
  ember: { id: "ember", weight: 7, rarity: "rare", eligible: (c) => c.dimension === "nether" },
  hush: {
    id: "hush",
    weight: 6,
    rarity: "rare",
    eligible: (c) =>
      c.dimension === "the_end" || (c.dimension === "overworld" && c.y <= HUSH_MAX_Y),
  },
  aurora: {
    id: "aurora",
    weight: 6,
    rarity: "rare",
    eligible: (c) => c.dimension === "overworld" && isNight(c.timeOfDay) && c.y >= AURORA_MIN_Y,
  },
};

/** Normalizes any tick count into 0..23999. */
export const normalizeTime = (t: number): number => ((Math.floor(t) % 24000) + 24000) % 24000;

export function eligibleShards(ctx: ShardContext): ShardId[] {
  const c = { ...ctx, timeOfDay: normalizeTime(ctx.timeOfDay) };
  return SHARD_IDS.filter((id) => SHARDS[id].eligible(c));
}

/** Chance that one vacuum use finds a shard: 2 % per thing absorbed, capped at 25 %. */
export function shardChance(absorbed: number): number {
  return Math.min(0.25, 0.02 * Math.max(0, Math.floor(absorbed)));
}

/**
 * Minimum gap between two shard finds for one player (60 s). This caps how fast
 * farming can go (at most 30 shards in 30 minutes); see the README balance tables.
 */
export const SHARD_COOLDOWN_TICKS = 1200;

/**
 * Rolls for a shard after a vacuum use. `rng` returns [0, 1).
 * Returns undefined when nothing was absorbed, the cooldown is running, or the roll misses.
 */
export function rollShard(
  ctx: ShardContext,
  absorbed: number,
  rng: () => number,
  ticksSinceLastFind: number,
): ShardId | undefined {
  if (ticksSinceLastFind < SHARD_COOLDOWN_TICKS) return undefined;
  if (rng() >= shardChance(absorbed)) return undefined;
  const pool = eligibleShards(ctx);
  const sum = pool.reduce((s, id) => s + SHARDS[id].weight, 0);
  let pick = rng() * sum;
  for (const id of pool) {
    pick -= SHARDS[id].weight;
    if (pick < 0) return id;
  }
  return pool[pool.length - 1];
}

// ---- Codex (collection book) ----

export interface Codex {
  /** Shards found with the vacuum, per kind. */
  found: Partial<Record<ShardId, number>>;
  /** Completion was already celebrated. */
  celebrated: boolean;
}

export const emptyCodex = (): Codex => ({ found: {}, celebrated: false });

export function recordFind(codex: Codex, id: ShardId): { codex: Codex; firstFind: boolean } {
  const before = codex.found[id] ?? 0;
  return {
    codex: { ...codex, found: { ...codex.found, [id]: before + 1 } },
    firstFind: before === 0,
  };
}

export const discoveredCount = (codex: Codex): number =>
  SHARD_IDS.filter((id) => (codex.found[id] ?? 0) > 0).length;

export const isComplete = (codex: Codex): boolean => discoveredCount(codex) === SHARD_IDS.length;

/** True exactly once: when the codex is complete and not yet celebrated. */
export function shouldCelebrate(codex: Codex): boolean {
  return isComplete(codex) && !codex.celebrated;
}

export interface CodexEntry {
  id: ShardId;
  discovered: boolean;
  count: number;
}

export function codexEntries(codex: Codex): CodexEntry[] {
  return SHARD_IDS.map((id) => {
    const count = codex.found[id] ?? 0;
    return { id, discovered: count > 0, count };
  });
}

export function serializeCodex(codex: Codex): string {
  const found: Record<string, number> = {};
  for (const id of SHARD_IDS) if ((codex.found[id] ?? 0) > 0) found[id] = codex.found[id]!;
  return JSON.stringify({ v: 1, found, celebrated: codex.celebrated });
}

export function deserializeCodex(raw: unknown): Codex {
  if (typeof raw !== "string") return emptyCodex();
  try {
    const d = JSON.parse(raw) as { found?: Record<string, unknown>; celebrated?: unknown };
    const found: Codex["found"] = {};
    for (const id of SHARD_IDS) {
      const n = d?.found?.[id];
      if (typeof n === "number" && Number.isSafeInteger(n) && n > 0) found[id] = n;
    }
    return { found, celebrated: d?.celebrated === true };
  } catch {
    return emptyCodex();
  }
}

export function dimensionKind(id: string): ShardContext["dimension"] {
  if (id === "minecraft:overworld") return "overworld";
  if (id === "minecraft:nether") return "nether";
  if (id === "minecraft:the_end") return "the_end";
  return "other";
}
