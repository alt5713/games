/**
 * "Game feel" timing helpers, kept pure so they can be unit-tested:
 * planting pop, bloom wave order, constellation links and ghost easing.
 */
import { CELLS, LINES, NEIGHBORS, hexDistance } from '../core/hex';

export const JUICE = {
  /** Planted shards pop in from this scale and settle to 1. */
  settleFrom: 1.18,
  settleMs: 240,
  /** Delay between neighbouring cells in a bloom wave. */
  waveStepMs: 42,
  /** A bloomed cell fades for this long once its wave reaches it. */
  fadeMs: 420,
  beamMs: 520,
  /** How long a new constellation takes to draw its links. */
  linkDrawMs: 650,
  linkHoldMs: 900,
  /** Ghost preview follows the snap target with this half-life. */
  ghostHalfLifeMs: 35,
} as const;

/** Scale of a just-planted shard; k = elapsed / settleMs (0..1). Small overshoot below 1, then rest. */
export function settleScale(k: number): number {
  if (k <= 0) return JUICE.settleFrom;
  if (k >= 1) return 1;
  const amp = JUICE.settleFrom - 1;
  return 1 + amp * Math.cos(k * Math.PI * 1.5) * (1 - k);
}

/**
 * Bloom wave: each cleared cell starts fading when the ripple from the planted
 * cells reaches it (hex distance × step). Planted cells go first.
 */
export function bloomWaveDelays(cleared: readonly number[], placed: readonly number[], stepMs: number = JUICE.waveStepMs): number[] {
  if (!placed.length) return cleared.map(() => 0);
  return cleared.map((i) => {
    let d = Infinity;
    for (const p of placed) d = Math.min(d, hexDistance(CELLS[i], CELLS[p]));
    return d * stepMs;
  });
}

/** The two end cells of a bloomed line (for the light beam). */
export function lineEnds(lineId: number): [number, number] {
  const c = LINES[lineId].cells;
  return [c[0], c[c.length - 1]];
}

/**
 * Links that draw a constellation: a spanning tree over the group's adjacent cells
 * (BFS from the first cell), so n cells → n − 1 links, each between neighbours.
 */
export function constellationEdges(cells: readonly number[]): [number, number][] {
  if (cells.length < 2) return [];
  const set = new Set(cells);
  const seen = new Set<number>([cells[0]]);
  const queue = [cells[0]];
  const out: [number, number][] = [];
  while (queue.length) {
    const a = queue.shift()!;
    for (const b of NEIGHBORS[a]) {
      if (!set.has(b) || seen.has(b)) continue;
      seen.add(b);
      out.push([a, b]);
      queue.push(b);
    }
  }
  return out;
}

/** Links between adjacent lit shards of the same colour (the resting star pattern). */
export function litLinks(color: ArrayLike<number>, lit: ArrayLike<number>): [number, number][] {
  const out: [number, number][] = [];
  for (let i = 0; i < color.length; i++) {
    if (!lit[i] || !color[i]) continue;
    for (const j of NEIGHBORS[i]) if (j > i && lit[j] && color[j] === color[i]) out.push([i, j]);
  }
  return out;
}

/** Frame-rate independent exponential approach of `cur` toward `target`. */
export function approach(cur: number, target: number, dtMs: number, halfLifeMs: number = JUICE.ghostHalfLifeMs): number {
  if (dtMs <= 0) return cur;
  const k = 1 - 0.5 ** (dtMs / halfLifeMs);
  const next = cur + (target - cur) * k;
  return Math.abs(target - next) < 0.05 ? target : next;
}
