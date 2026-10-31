/**
 * Bloom rules, applied after every planting:
 * - 개화 (line bloom): any of the 27 lines (3 directions) completely filled.
 * - 교차 개화 (cross bloom): lines in 2+ directions bloom at once → multiplier = number of directions.
 * - 별자리 (constellation): a connected group of ≥3 same-colour, not-yet-lit shards that includes
 *   the new piece and at least one shard from an earlier piece. Its shards light up (they stay
 *   on the board and cannot join another constellation) and score a bonus.
 * - 별자리 개화 (constellation bloom): lines and a constellation in the same move → ×2 on bloom points.
 * Only line cells are cleared; that keeps the garden filling up so a round ends.
 */
import type { Board } from './board';
import { CELL_COUNT, LINES, NEIGHBORS, type LineDir } from './hex';

export const SCORE = {
  perPlantedCell: 1,
  lineBase: 10,
  linePerCell: 2,
  constellationPerCell: 5,
  constellationMin: 3,
  comboMultiplier: 2,
} as const;

export type ConstellationTier = 1 | 2 | 3 | 4;

export interface Constellation {
  color: number;
  cells: number[];
  tier: ConstellationTier;
  codexId: string;
}

export interface BloomResult {
  lines: { id: number; dir: LineDir; cells: number[] }[];
  directions: number;
  constellations: Constellation[];
  /** Cells of bloomed lines (to be cleared). */
  cleared: number[];
  linePoints: number;
  crossMultiplier: number;
  constellationPoints: number;
  comboMultiplier: number;
  /** Points from blooming (excludes planting points). */
  points: number;
}

export function tierOf(size: number): ConstellationTier {
  return size >= 6 ? 4 : size === 5 ? 3 : size === 4 ? 2 : 1;
}

export function codexId(color: number, tier: ConstellationTier): string {
  return `c${color}-t${tier}`;
}

export function fullLines(b: Board): { id: number; dir: LineDir; cells: number[] }[] {
  const out: { id: number; dir: LineDir; cells: number[] }[] = [];
  for (const l of LINES) if (l.cells.every((i) => b.color[i] !== 0)) out.push({ id: l.id, dir: l.dir, cells: l.cells });
  return out;
}

/** Same-colour group of unlit shards containing `start` (flood fill). */
export function colorGroup(b: Board, start: number): number[] {
  const color = b.color[start];
  if (!color || b.lit[start]) return [];
  const seen = new Uint8Array(CELL_COUNT);
  const stack = [start];
  seen[start] = 1;
  const out: number[] = [];
  while (stack.length) {
    const i = stack.pop()!;
    out.push(i);
    for (const j of NEIGHBORS[i]) {
      if (!seen[j] && b.color[j] === color && !b.lit[j]) {
        seen[j] = 1;
        stack.push(j);
      }
    }
  }
  return out.sort((a, c) => a - c);
}

/** Constellations formed by the piece just planted on `placed` with serial `serial`. */
export function findConstellations(b: Board, placed: readonly number[], serial: number): Constellation[] {
  const out: Constellation[] = [];
  const done = new Set<number>();
  for (const p of placed) {
    if (done.has(p)) continue;
    const group = colorGroup(b, p);
    group.forEach((i) => done.add(i));
    if (group.length < SCORE.constellationMin) continue;
    if (!group.some((i) => b.owner[i] !== serial)) continue;
    const color = b.color[p];
    const tier = tierOf(group.length);
    out.push({ color, cells: group, tier, codexId: codexId(color, tier) });
  }
  return out;
}

export function linePoints(len: number): number {
  return SCORE.lineBase + SCORE.linePerCell * len;
}

/** Evaluates blooms on a board after a planting, without modifying it. */
export function evaluateBloom(b: Board, placed: readonly number[], serial: number): BloomResult {
  const lines = fullLines(b);
  const constellations = findConstellations(b, placed, serial);
  const directions = new Set(lines.map((l) => l.dir)).size;
  const crossMultiplier = Math.max(1, directions);
  const linePts = lines.reduce((s, l) => s + linePoints(l.cells.length), 0);
  const constPts = constellations.reduce((s, c) => s + SCORE.constellationPerCell * c.cells.length, 0);
  const comboMultiplier = lines.length > 0 && constellations.length > 0 ? SCORE.comboMultiplier : 1;
  const points = (linePts * crossMultiplier + constPts) * comboMultiplier;
  const set = new Set<number>();
  for (const l of lines) l.cells.forEach((i) => set.add(i));
  return {
    lines,
    directions,
    constellations,
    cleared: [...set].sort((a, c) => a - c),
    linePoints: linePts,
    crossMultiplier,
    constellationPoints: constPts,
    comboMultiplier,
    points,
  };
}

/** Clears bloomed cells from the board (mutates). */
export function clearCells(b: Board, cells: readonly number[]): void {
  for (const i of cells) {
    b.color[i] = 0;
    b.owner[i] = 0;
    b.lit[i] = 0;
  }
}
