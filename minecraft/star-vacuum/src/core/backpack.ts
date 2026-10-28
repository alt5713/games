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
/** Longest item id stored; with MAX_KINDS this bounds the saved size (see worstCaseSize test). */
export const MAX_ID_LENGTH = 128;
const TYPE_ID = /^[a-z0-9_.-]+:[a-z0-9_./-]+$/;
const isTypeId = (id: string): boolean => id.length <= MAX_ID_LENGTH && TYPE_ID.test(id);
/**
 * Save format history:
 * - v1 (MVP): {"v":1,"i":[[id,n],...]}
 * - v2: adds "n" (total item count) so a damaged save can be told from a valid one.
 */
export const FORMAT_VERSION = 2;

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
  if (accepted === 0 || !isTypeId(typeId)) return { backpack: bp, accepted: 0 };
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
  const out = JSON.stringify({ v: FORMAT_VERSION, i: entries(bp), n: total(bp) });
  if (out.length > MAX_SERIALIZED_CHARS) throw new Error("backpack too large to save");
  return out;
}

/**
 * How a saved value was read:
 * - empty: nothing saved yet
 * - ok: current format, intact
 * - migrated: older format, converted (save again to upgrade it)
 * - repaired: some entries were damaged and dropped, the rest kept
 * - corrupt: unreadable, nothing recovered
 * - future: written by a newer add-on version; read best-effort
 * Anything but empty/ok/migrated should be backed up before it is overwritten.
 */
export type LoadStatus = "empty" | "ok" | "migrated" | "repaired" | "corrupt" | "future";

export const needsBackup = (s: LoadStatus): boolean =>
  s === "repaired" || s === "corrupt" || s === "future";

/**
 * Parses whatever is in the property. Never throws: corrupt or foreign data
 * yields an empty (or partially recovered) backpack and says so in `status`.
 */
export function decode(raw: unknown): { backpack: Backpack; status: LoadStatus } {
  if (raw === undefined) return { backpack: emptyBackpack(), status: "empty" };
  if (typeof raw !== "string" || raw.length > MAX_SERIALIZED_CHARS)
    return { backpack: emptyBackpack(), status: "corrupt" };
  let data: unknown;
  try {
    data = JSON.parse(raw);
  } catch {
    return { backpack: emptyBackpack(), status: "corrupt" };
  }
  const obj = (typeof data === "object" && data !== null ? data : {}) as {
    v?: unknown;
    i?: unknown;
    n?: unknown;
  };
  if (!Array.isArray(obj.i)) return { backpack: emptyBackpack(), status: "corrupt" };
  const version = typeof obj.v === "number" ? obj.v : 1; // pre-versioned saves look like v1
  const bp = new Map<string, number>();
  let dropped = 0;
  for (const entry of obj.i) {
    const e = bp.size < MAX_KINDS ? parseEntry(entry) : undefined;
    if (!e) dropped++;
    else bp.set(e[0], (bp.get(e[0]) ?? 0) + e[1]);
  }
  if (version > FORMAT_VERSION) return { backpack: bp, status: "future" };
  if (dropped > 0) return { backpack: bp, status: "repaired" };
  if (version < FORMAT_VERSION) return { backpack: bp, status: "migrated" };
  // v2+: the stored total must match, or entries went missing.
  return { backpack: bp, status: obj.n === total(bp) ? "ok" : "repaired" };
}

function parseEntry(entry: unknown): [string, number] | undefined {
  if (!Array.isArray(entry) || entry.length !== 2) return undefined;
  const [id, n] = entry as unknown[];
  if (typeof id !== "string" || !isTypeId(id)) return undefined;
  if (typeof n !== "number" || !Number.isSafeInteger(n) || n <= 0) return undefined;
  return [id, n];
}

export const deserialize = (raw: unknown): Backpack => decode(raw).backpack;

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
