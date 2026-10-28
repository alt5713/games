/** Identifiers shared by scripts and pack JSON. */
export const NS = "starroad";

export const ITEM = {
  vacuum: `${NS}:star_vacuum`,
  backpack: `${NS}:star_backpack`,
} as const;

/** Item cooldown category; must match the vacuum item's minecraft:cooldown component. */
export const VACUUM_COOLDOWN_CATEGORY = "starroad_vacuum";

/** The five original star shards, in codex order. */
export const SHARD_IDS = ["twinkle", "sunset", "ripple", "sprout", "aurora"] as const;
export type ShardId = (typeof SHARD_IDS)[number];

export const shardItemId = (id: ShardId): string => `${NS}:shard_${id}`;

/** Dynamic property keys (stored on the player). */
export const PROP = {
  backpack: `${NS}:backpack`,
  upgrades: `${NS}:upgrades`,
  codex: `${NS}:codex`,
  /** Raw copy of a damaged/foreign backpack save, kept before it is overwritten. */
  backpackBackup: `${NS}:backpack_backup`,
} as const;
