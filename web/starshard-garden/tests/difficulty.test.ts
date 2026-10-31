import { describe, expect, it } from 'vitest';
import { DEALS_FOR_MAX_LEVEL, EASY_WEIGHTS, HARD_WEIGHTS, SCORE_FOR_MAX_LEVEL, drawPiece, levelForDeal, levelForScore, sizeWeights } from '../src/core/dealer';
import { dealLevel } from '../src/core/game';
import { createRng } from '../src/core/rng';
import { shapeOf } from '../src/core/pieces';

function bigShare(level: number, n = 6000): number {
  const r = createRng(11);
  let big = 0;
  for (let i = 0; i < n; i++) if (shapeOf(drawPiece(r, level)).size === 4) big++;
  return big / n;
}

describe('difficulty curve', () => {
  it('weights interpolate from easy to hard and stay normalised', () => {
    expect(sizeWeights(0)).toEqual([...EASY_WEIGHTS]);
    sizeWeights(1).forEach((w, i) => expect(w).toBeCloseTo(HARD_WEIGHTS[i]));
    for (const lv of [0, 0.3, 0.7, 1]) expect(sizeWeights(lv).reduce((a, b) => a + b, 0)).toBeCloseTo(1);
    expect(sizeWeights(-1)).toEqual(sizeWeights(0));
    expect(sizeWeights(5)).toEqual(sizeWeights(1));
  });

  it('the share of 4-cell pieces grows with the score', () => {
    const lo = bigShare(levelForScore(0));
    const mid = bigShare(levelForScore(SCORE_FOR_MAX_LEVEL / 2));
    const hi = bigShare(levelForScore(SCORE_FOR_MAX_LEVEL * 2));
    expect(lo).toBeLessThan(mid);
    expect(mid).toBeLessThan(hi);
    expect(lo).toBeCloseTo(EASY_WEIGHTS[3], 1);
    expect(hi).toBeCloseTo(HARD_WEIGHTS[3], 1);
  });

  it('garden mode follows the score; daily follows the deal number only', () => {
    expect(dealLevel({ mode: 'garden', deals: 50, score: 0 })).toBe(0);
    expect(dealLevel({ mode: 'garden', deals: 1, score: SCORE_FOR_MAX_LEVEL })).toBe(1);
    expect(dealLevel({ mode: 'daily', deals: 1, score: 99999 })).toBe(levelForDeal(2));
    expect(levelForDeal(1)).toBe(0);
    expect(levelForDeal(DEALS_FOR_MAX_LEVEL + 1)).toBe(1);
  });

  it('every draw consumes exactly 3 RNG values', () => {
    const a = createRng(5);
    const b = createRng(5);
    drawPiece(a, 0);
    drawPiece(b, 1);
    expect(a.state).toBe(b.state);
  });
});
