import { describe, expect, it } from 'vitest';
import { baseStats, canMergeUnits, computeDamage, DMG_GROWTH, MAX_TIER, UNIT_TYPES } from '../src/core/units';

describe('merge rules', () => {
  it('merges only same type and same tier below max', () => {
    expect(canMergeUnits({ type: 'beat', tier: 1 }, { type: 'beat', tier: 1 })).toBe(true);
    expect(canMergeUnits({ type: 'beat', tier: 1 }, { type: 'beat', tier: 2 })).toBe(false);
    expect(canMergeUnits({ type: 'beat', tier: 3 }, { type: 'chord', tier: 3 })).toBe(false);
    expect(canMergeUnits({ type: 'spark', tier: MAX_TIER }, { type: 'spark', tier: MAX_TIER })).toBe(false);
    expect(canMergeUnits({ type: 'spark', tier: 6 }, { type: 'spark', tier: 6 })).toBe(true);
  });

  it('tier 1..7 stats exist; damage grows faster than unit count', () => {
    for (const t of UNIT_TYPES) {
      for (let tier = 1; tier <= MAX_TIER; tier++) {
        const s = baseStats(t, tier);
        expect(s.damage).toBeGreaterThan(0);
        expect(s.interval).toBeGreaterThan(0);
        if (tier > 1) {
          const prev = baseStats(t, tier - 1);
          const dpsRatio = s.damage / s.interval / (prev.damage / prev.interval);
          expect(dpsRatio).toBeGreaterThan(2);
          expect(s.range).toBeGreaterThan(prev.range);
        }
      }
    }
    expect(DMG_GROWTH).toBeGreaterThan(2);
    expect(() => baseStats('beat', 0)).toThrow();
    expect(() => baseStats('beat', 8)).toThrow();
  });
});

describe('damage calculation', () => {
  const base = { raw: 100, armor: 0, pierce: 0, crit: false, critMult: 2, shield: 0, bossMul: 1 };
  it('applies crit and boss multipliers', () => {
    expect(computeDamage(base)).toBe(100);
    expect(computeDamage({ ...base, crit: true })).toBe(200);
    expect(computeDamage({ ...base, bossMul: 1.5 })).toBe(150);
  });
  it('subtracts armor reduced by pierce, floored at 20%', () => {
    expect(computeDamage({ ...base, armor: 10 })).toBe(90);
    expect(computeDamage({ ...base, armor: 10, pierce: 4 })).toBe(94);
    expect(computeDamage({ ...base, raw: 5, armor: 10 })).toBe(1);
    expect(computeDamage({ ...base, armor: 2, pierce: 10 })).toBe(100);
  });
  it('applies shield reduction last', () => {
    expect(computeDamage({ ...base, armor: 10, shield: 0.5 })).toBe(45);
  });
});
