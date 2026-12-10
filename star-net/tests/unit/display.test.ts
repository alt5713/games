import { describe, expect, it } from 'vitest';
import { displayMultiplier, fillRatio } from '../../src/ui/display.ts';
import { scoreBoard, type ScoreContext } from '../../src/core/scoring.ts';
import { BASE_POINTS } from '../../src/core/stars.ts';
import * as run from '../../src/core/run.ts';
import type { Board, StarKind } from '../../src/core/types.ts';
import { THREAD_IDS } from '../../src/core/types.ts';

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

describe('score card multiplier (display only)', () => {
  it('is 1 before any shake and after a shake without patterns', () => {
    expect(displayMultiplier(null)).toBe(1);
    expect(displayMultiplier({ total: 0, patterns: [] })).toBe(1);
  });

  it('shows the largest pattern multiplier of the last shake', () => {
    const b = board(`
      t t m m
      t t m m
      d c d c
      c d c d`);
    const s = scoreBoard(b, ctx());
    expect(s.patterns.map((p) => p.mult).sort()).toEqual([2, 2, 2, 2]);
    expect(displayMultiplier(s)).toBe(2);
    const ringed = scoreBoard(b, ctx({ ringDouble: true, patternBonus: 1 }));
    expect(displayMultiplier(ringed)).toBe(Math.max(...ringed.patterns.map((p) => p.mult)));
    expect(displayMultiplier(ringed)).toBe(6);
  });

  it('matches the patterns of real shakes in a seeded run', () => {
    const s = run.createRun({ seed: 11, journal: 'calm', pool: [...THREAD_IDS] });
    run.pickStartThread(s, null);
    run.chooseMode(s, 'wide');
    let checked = 0;
    while (s.phase === 'observe') {
      run.shake(s);
      const last = s.lastShake;
      const expected = last && last.patterns.length ? Math.max(...last.patterns.map((p) => p.mult)) : 1;
      expect(displayMultiplier(last)).toBe(expected);
      checked++;
    }
    expect(checked).toBe(5);
  });

  it('jar fill ratio is clamped to 0..1', () => {
    expect(fillRatio(0, 25)).toBe(0);
    expect(fillRatio(10, 40)).toBe(0.25);
    expect(fillRatio(90, 40)).toBe(1);
    expect(fillRatio(5, 0)).toBe(0);
  });
});
