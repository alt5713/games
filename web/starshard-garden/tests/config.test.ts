import { describe, expect, it } from 'vitest';
import { BALANCE } from '../src/core/config';
import { DEALS_FOR_MAX_LEVEL, EASY_WEIGHTS, HAND_SIZE, HARD_WEIGHTS, SCORE_FOR_MAX_LEVEL } from '../src/core/dealer';
import { SCORE, linePoints } from '../src/core/bloom';
import { MAX_HINTS, RESCUE_RADIUS, applyMercy, newGame, playMove } from '../src/core/game';
import { CELLS, indexOf } from '../src/core/hex';
import { playRound, summarize, SECONDS_PER_MOVE } from '../scripts/balance-sim';

describe('balance config', () => {
  it('weights are valid distributions and the curve gets harder', () => {
    for (const w of [BALANCE.dealer.easyWeights, BALANCE.dealer.hardWeights]) {
      expect(w).toHaveLength(4);
      expect(w.every((x) => x >= 0)).toBe(true);
      expect(w.reduce((a, b) => a + b, 0)).toBeCloseTo(1, 9);
    }
    expect(BALANCE.dealer.hardWeights[3]).toBeGreaterThan(BALANCE.dealer.easyWeights[3]);
    expect(BALANCE.dealer.hardWeights[0]).toBeLessThan(BALANCE.dealer.easyWeights[0]);
    expect(BALANCE.dealer.scoreForMaxLevel).toBeGreaterThan(0);
    expect(BALANCE.dealer.dealsForMaxLevel).toBeGreaterThan(1);
  });

  it('rules modules read the same numbers (single source of truth)', () => {
    expect(EASY_WEIGHTS).toBe(BALANCE.dealer.easyWeights);
    expect(HARD_WEIGHTS).toBe(BALANCE.dealer.hardWeights);
    expect(SCORE_FOR_MAX_LEVEL).toBe(BALANCE.dealer.scoreForMaxLevel);
    expect(DEALS_FOR_MAX_LEVEL).toBe(BALANCE.dealer.dealsForMaxLevel);
    expect(HAND_SIZE).toBe(BALANCE.hand.size);
    expect(SCORE).toBe(BALANCE.score);
    expect(MAX_HINTS).toBe(BALANCE.rewards.maxHints);
    expect(RESCUE_RADIUS).toBe(BALANCE.rewards.rescueRadius);
    expect(SECONDS_PER_MOVE).toBe(BALANCE.sim.secondsPerMove);
    expect(linePoints(9)).toBe(BALANCE.score.lineBase + 9 * BALANCE.score.linePerCell);
  });

  it('scoring rewards bigger moments more (cross > single row, constellation bonus > planting)', () => {
    expect(BALANCE.score.comboMultiplier).toBeGreaterThan(1);
    expect(BALANCE.score.constellationPerCell).toBeGreaterThan(BALANCE.score.perPlantedCell);
    expect(linePoints(5)).toBeLessThan(linePoints(9));
  });
});

/** A board with every cell planted except `free`. */
function nearlyFull(mode: 'garden' | 'daily', free: number) {
  const g = newGame(mode, 3);
  g.board.color.fill(1);
  for (let i = 0; i < g.board.owner.length; i++) g.board.owner[i] = i + 1;
  g.board.color[free] = 0;
  g.board.owner[free] = 0;
  return g;
}

describe('mercy seed (garden mode only)', () => {
  it('turns the last shard of an unplayable refill into a 1-cell seed, without RNG', () => {
    const g = nearlyFull('garden', indexOf(0, 0));
    g.hand = [{ shapeId: 'longstem-1', color: 4 }, { shapeId: 'petal-1', color: 2 }, { shapeId: 'stem-1', color: 5 }];
    const rng = g.rng.state;
    expect(applyMercy(g)).toBe(true);
    expect(g.hand[2]).toEqual({ shapeId: 'seed-1', color: 5 });
    expect(g.rng.state).toBe(rng);
    expect(applyMercy(g)).toBe(false); // a seed already fits
  });

  it('kicks in on a real refill and keeps the round going', () => {
    // Isolated free cells only: b (where the last seed goes) and one hole in each of b's lines,
    // so planting on b blooms nothing and the refill can only ever use 1-cell holes.
    // Holes where (q - r) % 3 == 0 are never neighbours and every line has several.
    const g = newGame('garden', 3);
    const hole = (c: { q: number; r: number }) => (((c.q - c.r) % 3) + 3) % 3 === 0;
    CELLS.forEach((c, i) => {
      g.board.color[i] = hole(c) ? 0 : (i % 3) + 1;
      g.board.owner[i] = hole(c) ? 0 : i + 1;
    });
    const b = indexOf(0, 0);
    g.hand = [null, null, { shapeId: 'seed-1', color: 3 }];
    let seen = false;
    for (let tries = 0; tries < 100 && !seen; tries++) {
      const s = structuredClone(g);
      s.rng.state = (1000 + tries * 7919) >>> 0;
      const res = playMove(s, 2, b)!;
      expect(res.bloom.cleared).toEqual([]);
      expect(res.newHand).toBe(true);
      if (res.mercy) {
        seen = true;
        expect(s.hand[2]?.shapeId).toBe('seed-1');
        expect(s.over).toBe(false);
        expect(s.mercies).toBe(1);
      } else {
        // Either the deal already had a seed that fits, or mercy was not needed.
        expect(s.over).toBe(false);
      }
    }
    expect(seen).toBe(true);
  });

  it("is never applied in today's garden (identical shards for everyone)", () => {
    const g = nearlyFull('daily', indexOf(0, 0));
    g.hand = [{ shapeId: 'longstem-1', color: 4 }, null, null];
    expect(applyMercy(g)).toBe(false);
    expect(g.hand[0]?.shapeId).toBe('longstem-1');
  });
});

describe('round length target', () => {
  it('an average player (mean of careful and casual bot medians) lands in the 3–5 minute target', () => {
    const greedy = summarize(Array.from({ length: 30 }, (_, i) => playRound(7000 + i, 'garden', 'greedy')));
    const casual = summarize(Array.from({ length: 30 }, (_, i) => playRound(7000 + i, 'garden', 'casual')));
    const avg = (greedy.estMinutes.p50 + casual.estMinutes.p50) / 2;
    const [lo, hi] = BALANCE.sim.targetMinutes;
    expect(avg).toBeGreaterThanOrEqual(lo);
    expect(avg).toBeLessThanOrEqual(hi);
  }, 30_000);
});
