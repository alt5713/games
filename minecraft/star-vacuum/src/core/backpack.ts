/**
 * The star backpack: a virtual store of "item type -> count", persisted as JSON
 * in a player dynamic property. Only plain items go in (see rejectItem), so type
 * + count is lossless.
 */
export type Backpack = ReadonlyMap<string, number>;

/** Distinct item types per backpack; keeps the JSON far below the 32 767-char property limit. */
export const MAX_KINDS = 64;
/** Hard ceiling for the serialized form (dynamic-property strings max out at 32 767 chars). */
export const MAX_SERIALIZED_CHARS = 30_000;
const TYPE_ID = /^[a-z0-9_.-]+:[a-z0-9_./-]+$/;
const FORMAT_VERSION = 1;

export const emptyBackpack = (): Backpack => new Map();

export function total(bp: Backpack): number {
  let n = 0;
  for (const v of bp.values()) n += v;
  return n;
}

/** How many more of `typeId` fit, given the capacity in items. */
export function freeFor(bp: Backpack, typeId: string, capacity: number): number {
  if (!bp.has(typeId) && bp.size >= MAX_KINDS) return 0;
  return Math.max(0, Math.floor(capacity) - total(bp));
}

export function add(
  bp: Backpack,
  typeId: string,
  amount: number,
  capacity: number,
): { backpack: Backpack; accepted: number } {
  const accepted = Math.max(0, Math.min(Math.floor(amount), freeFor(bp, typeId, capacity)));
  if (accepted === 0 || !TYPE_ID.test(typeId)) return { backpack: bp, accepted: 0 };
  const next = new Map(bp);
  next.set(typeId, (next.get(typeId) ?? 0) + accepted);
  return { backpack: next, accepted };
}

export function remove(
  bp: Backpack,
  typeId: string,
  amount: number,
): { backpack: Backpack; removed: number } {
  const have = bp.get(typeId) ?? 0;
  const removed = Math.max(0, Math.min(have, Math.floor(amount)));
  if (removed === 0) return { backpack: bp, removed: 0 };
  const next = new Map(bp);
  if (have - removed > 0) next.set(typeId, have - removed);
  else next.delete(typeId);
  return { backpack: next, removed };
}

/** Entries sorted by count (desc), then id — the order the menu shows. */
export function entries(bp: Backpack): [string, number][] {
  return [...bp.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
}

export function serialize(bp: Backpack): string {
  const out = JSON.stringify({ v: FORMAT_VERSION, i: entries(bp) });
  if (out.length > MAX_SERIALIZED_CHARS) throw new Error("backpack too large to save");
  return out;
}

/**
 * Parses whatever is in the property. Never throws: corrupt or foreign data
 * yields an empty (or partially recovered) backpack. Over-limit data is trimmed.
 */
export function deserialize(raw: unknown): Backpack {
  if (typeof raw !== "string" || raw.length > MAX_SERIALIZED_CHARS) return emptyBackpack();
  let data: unknown;
  try {
    data = JSON.parse(raw);
  } catch {
    return emptyBackpack();
  }
  const list = (data as { i?: unknown })?.i;
  if (!Array.isArray(list)) return emptyBackpack();
  const bp = new Map<string, number>();
  for (const entry of list) {
    if (bp.size >= MAX_KINDS) break;
    if (!Array.isArray(entry) || entry.length !== 2) continue;
    const [id, n] = entry as unknown[];
    if (typeof id !== "string" || !TYPE_ID.test(id)) continue;
    if (typeof n !== "number" || !Number.isSafeInteger(n) || n <= 0) continue;
    bp.set(id, (bp.get(id) ?? 0) + n);
  }
  return bp;
}

/** Splits an amount into stacks of at most `maxStack`. */
export function toStacks(amount: number, maxStack: number): number[] {
  const size = Math.max(1, Math.floor(maxStack));
  const out: number[] = [];
  for (let left = Math.max(0, Math.floor(amount)); left > 0; left -= size)
    out.push(Math.min(size, left));
  return out;
}

/** "minecraft:oak_log" -> "Oak Log" (fallback label; the 2.0 API has no item localization key). */
export function prettyItemName(typeId: string): string {
  const name = typeId.includes(":") ? typeId.slice(typeId.indexOf(":") + 1) : typeId;
  return name
    .split(/[_./]+/)
    .filter(Boolean)
    .map((w) => w[0]!.toUpperCase() + w.slice(1))
    .join(" ");
}
