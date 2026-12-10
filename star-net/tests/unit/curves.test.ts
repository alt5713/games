import { describe, expect, it } from 'vitest';
import { ACTIVE_TARGET_CURVE, ENDLESS_GROWTH, JOURNAL_TARGET_SCALE, TARGET_CURVES, type TargetCurveId } from '../../src/content/curves.ts';
import { NIGHT_STAGES, TARGETS, targetFor } from '../../src/core/goals.ts';
import { JOURNALS } from '../../src/core/journals.ts';
import { createRun, playBotStage } from './helpers.ts';

describe('target curve table', () => {
  const ids = Object.keys(TARGET_CURVES) as TargetCurveId[];

  it('holds the current curve and the 40 → 3,200 proposal, current is active', () => {
    expect(ids).toEqual(expect.arrayContaining(['current', 'fable_40_3200']));
    expect(ACTIVE_TARGET_CURVE).toBe('current');
    expect([...TARGET_CURVES.current]).toEqual([25, 65, 160, 380, 850, 1800, 3600, 7000]);
    expect(TARGET_CURVES.fable_40_3200[0]).toBe(40);
    expect(TARGET_CURVES.fable_40_3200[7]).toBe(3200);
  });

  it('every curve has 8 values, strictly ascending, multiples of 5', () => {
    for (const id of ids) {
      const v = TARGET_CURVES[id];
      expect(v).toHaveLength(NIGHT_STAGES);
      for (let i = 1; i < v.length; i++) expect(v[i] as number).toBeGreaterThan(v[i - 1] as number);
      for (const n of v) expect(n % 5).toBe(0);
    }
  });

  it('targetFor reads the active curve by default and any curve on request', () => {
    expect([...TARGETS]).toEqual([...TARGET_CURVES[ACTIVE_TARGET_CURVE]]);
    for (let s = 1; s <= NIGHT_STAGES; s++) {
      expect(targetFor(s)).toBe(TARGET_CURVES[ACTIVE_TARGET_CURVE][s - 1]);
      expect(targetFor(s, 1, 'fable_40_3200')).toBe(TARGET_CURVES.fable_40_3200[s - 1]);
    }
  });

  it('endless watches grow by ENDLESS_GROWTH from watch 8, rounded to 5', () => {
    for (const id of ids) {
      const last = TARGET_CURVES[id][NIGHT_STAGES - 1] as number;
      expect(targetFor(9, 1, id)).toBe(Math.round((last * ENDLESS_GROWTH) / 5) * 5);
      expect(targetFor(10, 1, id)).toBe(Math.round((last * ENDLESS_GROWTH ** 2) / 5) * 5);
    }
  });

  it('journal target scales come from the same table', () => {
    for (const [id, scale] of Object.entries(JOURNAL_TARGET_SCALE)) expect(JOURNALS[id as keyof typeof JOURNALS].targetScale).toBe(scale);
    expect(targetFor(2, JOURNAL_TARGET_SCALE.long_night)).toBe(Math.round((65 * 1.5) / 5) * 5);
  });

  it('a run uses its curve for the watch target', () => {
    expect(createRun('current').target).toBe(25);
    expect(createRun('fable_40_3200').target).toBe(40);
    expect(playBotStage('fable_40_3200')).toBe(75);
  });
});
