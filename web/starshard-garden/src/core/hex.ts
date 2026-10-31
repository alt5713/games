/**
 * Hex grid math for a radius-4 hexagonal garden (61 cells).
 * Axial coordinates (q, r) with the implicit cube coordinate s = -q - r.
 * Layout is pointy-top: rows of constant r are horizontal.
 */
export const RADIUS = 4;

export interface Hex {
  q: number;
  r: number;
}

/** Line directions: 0 = constant r (horizontal rows), 1 = constant q, 2 = constant s. */
export type LineDir = 0 | 1 | 2;

export interface Line {
  id: number;
  dir: LineDir;
  /** The constant coordinate value (-RADIUS..RADIUS). */
  value: number;
  cells: number[];
}

export const AXIAL_DIRECTIONS: readonly Hex[] = [
  { q: 1, r: 0 },
  { q: 1, r: -1 },
  { q: 0, r: -1 },
  { q: -1, r: 0 },
  { q: -1, r: 1 },
  { q: 0, r: 1 },
];

export function inBounds(q: number, r: number, radius = RADIUS): boolean {
  return Math.max(Math.abs(q), Math.abs(r), Math.abs(-q - r)) <= radius;
}

export function hexDistance(a: Hex, b: Hex): number {
  const dq = a.q - b.q;
  const dr = a.r - b.r;
  return Math.max(Math.abs(dq), Math.abs(dr), Math.abs(dq + dr));
}

function buildCells(radius: number): Hex[] {
  const out: Hex[] = [];
  for (let r = -radius; r <= radius; r++) {
    for (let q = -radius; q <= radius; q++) if (inBounds(q, r, radius)) out.push({ q, r });
  }
  return out;
}

/** All cells, ordered by row (r) then column (q). The array index is the cell index. */
export const CELLS: readonly Hex[] = buildCells(RADIUS);
export const CELL_COUNT = CELLS.length;

const SPAN = 2 * RADIUS + 1;
const INDEX = new Int16Array(SPAN * SPAN).fill(-1);
CELLS.forEach((c, i) => {
  INDEX[(c.r + RADIUS) * SPAN + (c.q + RADIUS)] = i;
});

/** Cell index for (q, r), or -1 when outside the garden. */
export function indexOf(q: number, r: number): number {
  if (!inBounds(q, r)) return -1;
  return INDEX[(r + RADIUS) * SPAN + (q + RADIUS)];
}

export const NEIGHBORS: readonly (readonly number[])[] = CELLS.map((c) =>
  AXIAL_DIRECTIONS.map((d) => indexOf(c.q + d.q, c.r + d.r)).filter((i) => i >= 0),
);

function lineValue(c: Hex, dir: LineDir): number {
  return dir === 0 ? c.r : dir === 1 ? c.q : -c.q - c.r;
}

function buildLines(): Line[] {
  const lines: Line[] = [];
  for (const dir of [0, 1, 2] as LineDir[]) {
    for (let v = -RADIUS; v <= RADIUS; v++) {
      const cells = CELLS.map((c, i) => (lineValue(c, dir) === v ? i : -1)).filter((i) => i >= 0);
      lines.push({ id: lines.length, dir, value: v, cells });
    }
  }
  return lines;
}

/** The 27 lines (3 directions × 9) that can bloom when full. */
export const LINES: readonly Line[] = buildLines();

/** For each cell, the ids of the 3 lines passing through it. */
export const LINES_OF_CELL: readonly (readonly number[])[] = CELLS.map((_, i) =>
  LINES.filter((l) => l.cells.includes(i)).map((l) => l.id),
);

const SQRT3 = Math.sqrt(3);

/** Center of a hex in pixels (pointy-top), relative to the garden center. */
export function hexToPixel(q: number, r: number, size: number): { x: number; y: number } {
  return { x: size * SQRT3 * (q + r / 2), y: size * 1.5 * r };
}

/** Fractional axial coordinates for a pixel position. */
export function pixelToFractional(x: number, y: number, size: number): { q: number; r: number } {
  const q = ((SQRT3 / 3) * x - (1 / 3) * y) / size;
  const r = ((2 / 3) * y) / size;
  return { q, r };
}

/** Rounds fractional axial coordinates to the nearest hex (cube rounding). */
export function roundHex(fq: number, fr: number): Hex {
  const fs = -fq - fr;
  let q = Math.round(fq);
  let r = Math.round(fr);
  const s = Math.round(fs);
  const dq = Math.abs(q - fq);
  const dr = Math.abs(r - fr);
  const ds = Math.abs(s - fs);
  if (dq > dr && dq > ds) q = -r - s;
  else if (dr > ds) r = -q - s;
  // Normalise -0 so callers can compare with toEqual.
  return { q: q + 0, r: r + 0 };
}

export function pixelToHex(x: number, y: number, size: number): Hex {
  const f = pixelToFractional(x, y, size);
  return roundHex(f.q, f.r);
}

/** Rotates an axial offset by 60° clockwise around the origin. */
export function rotate60(h: Hex): Hex {
  return { q: -h.r + 0, r: h.q + h.r + 0 };
}
