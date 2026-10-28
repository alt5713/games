/** Identifiers shared by scripts and pack JSON. */
export const NS = "starroad";

export const ITEM = {
  vacuum: `${NS}:star_vacuum`,
  backpack: `${NS}:star_backpack`,
  /** Cosmetic reward for completing the codex; does nothing. */
  trophy: `${NS}:star_trophy`,
} as const;

/** Item cooldown category; must match the vacuum item's minecraft:cooldown component. */
export const VACUUM_COOLDOWN_CATEGORY = "starroad_vacuum";

/** The eight original star shards, in codex order (commonest first, rarest last). */
export const SHARD_IDS = [
  "twinkle",
  "sunset",
  "ripple",
  "sprout",
  "frost",
  "ember",
  "hush",
  "aurora",
] as const;
export type ShardId = (typeof SHARD_IDS)[number];

export const shardItemId = (id: ShardId): string => `${NS}:shard_${id}`;

/** Dynamic property keys (stored on the player). */
export const PROP = {
  backpack: `${NS}:backpack`,
  upgrades: `${NS}:upgrades`,
  codex: `${NS}:codex`,
  settings: `${NS}:settings`,
  progress: `${NS}:progress`,
  /** Raw copy of a damaged/foreign backpack save, kept before it is overwritten. */
  backpackBackup: `${NS}:backpack_backup`,
  /** The backup before the latest one. */
  backpackBackupPrev: `${NS}:backpack_backup_prev`,
} as const;
