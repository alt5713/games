/**
 * Star-shard piece shapes: every connected 1–4 cell hex shape ("polyhex"), each
 * rotation listed as its own piece (pieces never rotate in play). Shapes are grouped
 * into families (same shape up to rotation) and each family carries a garden name.
 */
import { AXIAL_DIRECTIONS, hexToPixel, rotate60, type Hex } from './hex';

export interface ShapeDef {
  /** Stable id, e.g. "vine-3". */
  id: string;
  family: FamilyId;
  size: number;
  /** Offsets relative to the anchor cell (0,0); the anchor is the cell nearest the centroid. */
  cells: readonly Hex[];
}

export type FamilyId =
  | 'seed'
  | 'sprout'
  | 'stem'
  | 'vine'
  | 'leaf'
  | 'longstem'
  | 'tendril'
  | 'branch'
  | 'tendrilB'
  | 'wave'
  | 'zigzag'
  | 'arch'
  | 'petal'
  | 'pinwheel'
  | 'stair';

/** Canonical (rotation-normalised) key → family id. Keys come from {@link canonicalKey}. */
const FAMILY_BY_KEY: Record<string, FamilyId> = {
  '0,0': 'seed',
  '0,0;0,1': 'sprout',
  '0,0;0,1;0,2': 'stem',
  '0,0;0,1;1,1': 'vine',
  '0,0;0,1;1,0': 'leaf',
  '0,0;0,1;0,2;0,3': 'longstem',
  '0,0;0,1;0,2;1,2': 'tendril',
  '0,0;0,1;0,2;1,1': 'branch',
  '0,0;0,1;0,2;1,0': 'tendrilB',
  '0,0;0,1;1,1;2,1': 'wave',
  '0,0;0,1;1,1;1,2': 'zigzag',
  '0,0;0,1;1,1;2,0': 'arch',
  '0,0;0,1;1,0;1,1': 'petal',
  '0,1;1,1;1,2;2,0': 'pinwheel',
  '0,0;1,0;1,1;2,1': 'stair',
};

/** Translation-normalised key of a cell set (order independent). */
export function shapeKey(cells: readonly Hex[]): string {
  const mq = Math.min(...cells.map((c) => c.q));
  const mr = Math.min(...cells.map((c) => c.r));
  return cells
    .map((c) => [c.q - mq, c.r - mr])
    .sort((a, b) => a[0] - b[0] || a[1] - b[1])
    .map((p) => p.join(','))
    .join(';');
}

/** Rotation- and translation-normalised key (one-sided: no mirroring). */
export function canonicalKey(cells: readonly Hex[]): string {
  const keys: string[] = [];
  let cur = [...cells];
  for (let i = 0; i < 6; i++) {
    keys.push(shapeKey(cur));
    cur = cur.map(rotate60);
  }
  return keys.sort()[0];
}

export function isConnected(cells: readonly Hex[]): boolean {
  if (cells.length === 0) return false;
  const seen = new Set<string>([`${cells[0].q},${cells[0].r}`]);
  const stack = [cells[0]];
  const has = (q: number, r: number) => cells.some((c) => c.q === q && c.r === r);
  while (stack.length) {
    const c = stack.pop()!;
    for (const d of AXIAL_DIRECTIONS) {
      const k = `${c.q + d.q},${c.r + d.r}`;
      if (!seen.has(k) && has(c.q + d.q, c.r + d.r)) {
        seen.add(k);
        stack.push({ q: c.q + d.q, r: c.r + d.r });
      }
    }
  }
  return seen.size === cells.length;
}

/** Shifts a shape so that the cell nearest its pixel centroid sits at (0,0). */
function anchorShape(cells: readonly Hex[]): Hex[] {
  const px = cells.map((c) => hexToPixel(c.q, c.r, 1));
  const cx = px.reduce((s, p) => s + p.x, 0) / px.length;
  const cy = px.reduce((s, p) => s + p.y, 0) / px.length;
  let best = 0;
  let bestD = Infinity;
  px.forEach((p, i) => {
    const d = (p.x - cx) ** 2 + (p.y - cy) ** 2;
    if (d < bestD - 1e-9) {
      bestD = d;
      best = i;
    }
  });
  const a = cells[best];
  return cells
    .map((c) => ({ q: c.q - a.q + 0, r: c.r - a.r + 0 }))
    .sort((x, y) => x.r - y.r || x.q - y.q);
}

function enumerate(maxSize: number): Hex[][] {
  let level = new Map<string, Hex[]>([['0,0', [{ q: 0, r: 0 }]]]);
  const all: Hex[][] = [[{ q: 0, r: 0 }]];
  for (let n = 2; n <= maxSize; n++) {
    const next = new Map<string, Hex[]>();
    for (const cells of level.values()) {
      for (const c of cells) {
        for (const d of AXIAL_DIRECTIONS) {
          const nc = { q: c.q + d.q, r: c.r + d.r };
          if (cells.some((x) => x.q === nc.q && x.r === nc.r)) continue;
          const grown = [...cells, nc];
          const k = shapeKey(grown);
          if (!next.has(k)) next.set(k, grown);
        }
      }
    }
    level = next;
    all.push(...[...next.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1)).map((e) => e[1]));
  }
  return all;
}

function buildShapes(): ShapeDef[] {
  const counter = new Map<FamilyId, number>();
  return enumerate(4).map((cells) => {
    const family = FAMILY_BY_KEY[canonicalKey(cells)];
    if (!family) throw new Error(`unnamed shape ${shapeKey(cells)}`);
    const n = (counter.get(family) ?? 0) + 1;
    counter.set(family, n);
    return { id: `${family}-${n}`, family, size: cells.length, cells: anchorShape(cells) };
  });
}

/** Every piece shape, sizes 1..4 (1 + 3 + 11 + 44 = 59 shapes). */
export const SHAPES: readonly ShapeDef[] = buildShapes();
export const SHAPES_BY_SIZE: readonly (readonly ShapeDef[])[] = [1, 2, 3, 4].map((n) => SHAPES.filter((s) => s.size === n));
export const SHAPE_BY_ID: ReadonlyMap<string, ShapeDef> = new Map(SHAPES.map((s) => [s.id, s]));

/** Number of star-shard colours (1..COLOR_COUNT; 0 = empty). */
export const COLOR_COUNT = 5;
export type ColorId = 1 | 2 | 3 | 4 | 5;

export interface Piece {
  shapeId: string;
  color: ColorId;
}

export function shapeOf(p: Piece): ShapeDef {
  const s = SHAPE_BY_ID.get(p.shapeId);
  if (!s) throw new Error(`unknown shape ${p.shapeId}`);
  return s;
}
