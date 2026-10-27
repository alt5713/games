/** Identifiers shared by scripts and pack JSON. */
export const NS = "starroad";

export const ITEM = {
  vacuum: `${NS}:star_vacuum`,
  backpack: `${NS}:star_backpack`,
} as const;

/** Item cooldown category; must match the vacuum item's minecraft:cooldown component. */
export const VACUUM_COOLDOWN_CATEGORY = "starroad_vacuum";
