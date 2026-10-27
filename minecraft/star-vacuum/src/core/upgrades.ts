import { SHARD_IDS, type ShardId } from "./ids";

export type UpgradeKind = "range" | "capacity";
export const UPGRADE_KINDS: readonly UpgradeKind[] = ["range", "capacity"];
export const MAX_LEVEL = 5;

export interface Upgrades {
  range: number;
  capacity: number;
}

export const baseUpgrades = (): Upgrades => ({ range: 0, capacity: 0 });

const clampLevel = (n: unknown): number =>
  typeof n === "number" && Number.isFinite(n) ? Math.min(MAX_LEVEL, Math.max(0, Math.floor(n))) : 0;

/** Item pickup radius in blocks: 4, 6, 8, 10, 12, 14. */
export function radiusFor(level: number): number {
  return 4 + 2 * clampLevel(level);
}

/** Block patch radius: 1 (a small "plus") until range level 3, then 2. */
export function blockRadiusFor(level: number): number {
  return clampLevel(level) >= 3 ? 2 : 1;
}

/** Backpack capacity in items: 256, 512, 1024, 2048, 4096, 8192. */
export function capacityFor(level: number): number {
  return 256 * 2 ** clampLevel(level);
}

export interface UpgradeCost {
  /** Star shards of any kind. */
  shards: number;
  /** One of the shards must be this kind (counted inside `shards`). */
  requires?: ShardId;
}

/**
 * Cost to go from `level` to `level + 1`: 2, 4, 6, 8, 10 shards.
 * The final step also needs one aurora shard. `undefined` when maxed.
 */
export function upgradeCost(level: number): UpgradeCost | undefined {
  const l = clampLevel(level);
  if (l >= MAX_LEVEL) return undefined;
  const cost: UpgradeCost = { shards: 2 + 2 * l };
  if (l === MAX_LEVEL - 1) cost.requires = "aurora";
  return cost;
}

export type ShardCounts = Partial<Record<ShardId, number>>;

/**
 * Which shards to spend. Rarest shards are kept: the required kind first,
 * then the most common kinds (codex order breaks ties). `undefined` if unaffordable.
 */
export function planPayment(have: ShardCounts, cost: UpgradeCost): ShardCounts | undefined {
  const left: Record<string, number> = {};
  for (const id of SHARD_IDS) left[id] = Math.max(0, Math.floor(have[id] ?? 0));
  const pay: ShardCounts = {};
  let due = cost.shards;
  if (cost.requires) {
    if ((left[cost.requires] ?? 0) < 1) return undefined;
    left[cost.requires]!--;
    pay[cost.requires] = 1;
    due--;
  }
  const order = [...SHARD_IDS].sort((a, b) => (left[b] ?? 0) - (left[a] ?? 0));
  for (const id of order) {
    if (due <= 0) break;
    const use = Math.min(due, left[id] ?? 0);
    if (use > 0) {
      pay[id] = (pay[id] ?? 0) + use;
      due -= use;
    }
  }
  return due > 0 ? undefined : pay;
}

export function applyUpgrade(u: Upgrades, kind: UpgradeKind): Upgrades {
  return { ...u, [kind]: Math.min(MAX_LEVEL, clampLevel(u[kind]) + 1) };
}

export function serializeUpgrades(u: Upgrades): string {
  return JSON.stringify({ v: 1, range: clampLevel(u.range), capacity: clampLevel(u.capacity) });
}

export function deserializeUpgrades(raw: unknown): Upgrades {
  if (typeof raw !== "string") return baseUpgrades();
  try {
    const d = JSON.parse(raw) as Partial<Upgrades>;
    return { range: clampLevel(d?.range), capacity: clampLevel(d?.capacity) };
  } catch {
    return baseUpgrades();
  }
}
