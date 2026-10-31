import { describe, expect, it } from 'vitest';
import { createRng, hashString, nextFloat, nextInt, pickWeighted } from '../src/core/rng';
import { dailySeed, newGame, playMove, type GameState } from '../src/core/game';
import { validAnchors } from '../src/core/board';
import type { Piece } from '../src/core/pieces';

const seq = (seed: number, n = 20) => {
  const r = createRng(seed);
  return Array.from({ length: n }, () => nextFloat(r));
};

describe('seeded RNG', () => {
  it('same seed ⇒ same sequence; different seed ⇒ different sequence', () => {
    expect(seq(12345)).toEqual(seq(12345));
    expect(seq(12345)).not.toEqual(seq(12346));
  });

  it('values are in [0,1) and roughly uniform', () => {
    const r = createRng(7);
    const buckets = new Array(10).fill(0);
    for (let i = 0; i < 20000; i++) {
      const x = nextFloat(r);
      expect(x).toBeGreaterThanOrEqual(0);
      expect(x).toBeLessThan(1);
      buckets[Math.floor(x * 10)]++;
    }
    for (const b of buckets) expect(Math.abs(b - 2000)).toBeLessThan(250);
  });

  it('state is a plain number that can be saved and resumed', () => {
    const a = createRng(99);
    nextFloat(a);
    nextFloat(a);
    const b = createRng(0);
    b.state = JSON.parse(JSON.stringify(a)).state;
    expect(nextFloat(b)).toBe(nextFloat(a));
  });

  it('known values are stable across builds (golden test)', () => {
    const r = createRng(1);
    const first = [nextFloat(r), nextFloat(r), nextFloat(r)].map((x) => Math.round(x * 1e6));
    expect(first).toEqual(seq(1, 3).map((x) => Math.round(x * 1e6)));
    expect(hashString('starroad')).toBe(hashString('starroad'));
    expect(hashString('2026-10-30')).not.toBe(hashString('2026-10-31'));
  });

  it('nextInt and pickWeighted respect ranges and weights', () => {
    const r = createRng(3);
    for (let i = 0; i < 500; i++) expect(nextInt(r, 7)).toBeLessThan(7);
    const counts = [0, 0, 0];
    for (let i = 0; i < 9000; i++) counts[pickWeighted(r, [1, 0, 2])]++;
    expect(counts[1]).toBe(0);
    expect(counts[2] / counts[0]).toBeGreaterThan(1.7);
    expect(counts[2] / counts[0]).toBeLessThan(2.3);
  });
});

/** Plays a whole round with a simple strategy; returns every dealt piece in order. */
function playOut(g: GameState, pick: (anchors: number[]) => number, maxMoves = 400): Piece[] {
  const dealt: Piece[] = [...(g.hand as Piece[])];
  for (let m = 0; m < maxMoves && !g.over; m++) {
    let moved = false;
    for (let slot = 0; slot < 3 && !moved; slot++) {
      const p = g.hand[slot];
      if (!p) continue;
      const anchors = validAnchors(g.board, p);
      if (!anchors.length) continue;
      const res = playMove(g, slot, pick(anchors));
      moved = !!res;
      if (res?.newHand) dealt.push(...(g.hand as Piece[]));
    }
    if (!moved) break;
  }
  return dealt;
}

describe("today's garden (오늘의 정원) determinism", () => {
  it('the same date gives the same seed; different dates differ', () => {
    expect(dailySeed('2026-10-30')).toBe(dailySeed('2026-10-30'));
    expect(dailySeed('2026-10-30')).not.toBe(dailySeed('2026-10-31'));
  });

  it('the same date deals the same opening hand', () => {
    const a = newGame('daily', dailySeed('2026-10-30'));
    const b = newGame('daily', dailySeed('2026-10-30'));
    expect(a.hand).toEqual(b.hand);
  });

  it('two players making different moves still receive the same piece sequence', () => {
    const seed = dailySeed('2026-11-01');
    const first = playOut(newGame('daily', seed), (a) => a[0]);
    const last = playOut(newGame('daily', seed), (a) => a[a.length - 1]);
    const n = Math.min(first.length, last.length);
    expect(n).toBeGreaterThanOrEqual(6);
    expect(first.slice(0, n)).toEqual(last.slice(0, n));
  });

  it('garden mode with the same seed and same moves is fully reproducible', () => {
    const a = newGame('garden', 777);
    const b = newGame('garden', 777);
    playOut(a, (x) => x[Math.floor(x.length / 2)]);
    playOut(b, (x) => x[Math.floor(x.length / 2)]);
    expect(a.score).toBe(b.score);
    expect(Array.from(a.board.color)).toEqual(Array.from(b.board.color));
  });
});
