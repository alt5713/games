import { describe, expect, it } from 'vitest';
import { baseMultiplier, scoreBoard, type ScoreContext } from '../../src/core/scoring.ts';
import { BASE_POINTS } from '../../src/core/stars.ts';
import type { Board, StarKind } from '../../src/core/types.ts';

const K: Record<string, StarKind | null> = { d: 'dew', c: 'crescent', m: 'meteor', t: 'twin', p: 'polaris', '.': null };
const board = (rows: string): Board => rows.replace(/\s+/g, '').split('').map((ch) => K[ch] ?? null);
const ctx = (over: Partial<ScoreContext> = {}): ScoreContext => ({
  points: { ...BASE_POINTS },
  patternBonus: 0,
  diagonal: false,
  ringDouble: false,
  twinRepeat: false,
  ...over,
});

describe('scoreBoard', () => {
  it('scores a line of three meteors as 3+3+3 times 1', () => {
    const b = board(`
      m m m d
      c d c t
      d c t c
      t . c d`);
    const s = scoreBoard(b, ctx());
    expect(s.total).toBe(9);
    expect(s.patterns).toHaveLength(1);
  });

  it('adds overlapping patterns: a 2x2 of twins is a cluster and a ring', () => {
    const b = board(`
      t t d c
      t t c d
      d c m p
      c d p m`);
    const s = scoreBoard(b, ctx());
    expect(s.patterns.map((p) => p.type).sort()).toEqual(['cluster', 'ring']);
    expect(s.total).toBe(16 * 2 + 16 * 2);
  });

  it('applies ring double, twin repeat and pattern bonus', () => {
    const b = board(`
      t t d c
      t t c d
      d c m p
      c d p m`);
    const s = scoreBoard(b, ctx({ ringDouble: true, twinRepeat: true, patternBonus: 1 }));
    expect(s.total).toBe(16 * 3 * 2 + 16 * 3 * 2 * 2);
  });

  it('a full row of four is a line x2 and also a cluster x2', () => {
    const b = board(`
      c c c c
      d m d m
      m d m d
      t p t p`);
    expect(scoreBoard(b, ctx()).total).toBe(8 * 2 + 8 * 2);
  });

  it('raised star points flow into the score', () => {
    const b = board(`
      d d d c
      c m c m
      m c m c
      t p t p`);
    const points = { ...BASE_POINTS, dew: 5 };
    expect(scoreBoard(b, ctx({ points })).total).toBe(15);
  });

  it('cluster multiplier grows with size', () => {
    expect(baseMultiplier({ type: 'cluster', kind: 'dew', cells: [0, 1, 2, 3] })).toBe(2);
    expect(baseMultiplier({ type: 'cluster', kind: 'dew', cells: [0, 1, 2, 3, 4, 5] })).toBe(3);
    expect(baseMultiplier({ type: 'cluster', kind: 'dew', cells: Array.from({ length: 9 }, (_, i) => i) })).toBe(4);
  });
});
