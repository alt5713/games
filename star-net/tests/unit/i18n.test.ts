import { describe, expect, it } from 'vitest';
import { TABLES, format } from '../../src/i18n/index.ts';
import { ko } from '../../src/i18n/ko.ts';
import { en } from '../../src/i18n/en.ts';
import { THREAD_IDS, JOURNAL_IDS, STAR_KINDS } from '../../src/core/types.ts';
import { ACHIEVEMENT_IDS } from '../../src/platform/achievements.ts';

const BANNED_EN = [
  'slot', 'lever', 'reel', 'cherry', 'cherries', 'bell', 'clover', 'atm', 'debt', 'jail', 'prison', '666',
  'lucky', 'charm', 'jackpot', 'spin', 'bet', 'gamble', 'casino', 'official', 'cloverpit', 'balatro', 'coin',
];
const BANNED_KO = ['슬롯', '레버', '체리', '클로버', '빚', '감방', '잭팟', '도박', '베팅', '공식', '동전', '럭키', '스핀', '릴 ', '벨 '];

describe('i18n tables', () => {
  it('ko and en have exactly the same keys and no empty strings', () => {
    expect(Object.keys(en).sort()).toEqual(Object.keys(ko).sort());
    for (const table of Object.values(TABLES)) for (const v of Object.values(table)) expect(v.trim()).not.toBe('');
  });

  it('every thread, journal, star and achievement has text', () => {
    for (const table of Object.values(TABLES)) {
      const keys = Object.keys(table);
      for (const id of THREAD_IDS) expect(keys).toContain(`thread.${id}.name`);
      for (const id of THREAD_IDS) expect(keys).toContain(`thread.${id}.desc`);
      for (const id of JOURNAL_IDS) expect(keys).toContain(`journal.${id}.name`);
      for (const id of STAR_KINDS) expect(keys).toContain(`star.${id}`);
      for (const id of ACHIEVEMENT_IDS) expect(keys).toContain(`ach.${id}.name`);
    }
  });

  it('placeholders match between languages', () => {
    const ph = (s: string) => (s.match(/\{\w+\}/g) ?? []).sort().join();
    for (const key of Object.keys(ko) as (keyof typeof ko)[]) expect(ph(en[key]), key).toBe(ph(ko[key]));
  });

  it('player-facing text carries no gambling-machine or banned words', () => {
    for (const v of Object.values(en)) {
      for (const word of BANNED_EN) expect(new RegExp(`\\b${word}\\b`, 'i').test(v), `${word} in "${v}"`).toBe(false);
    }
    for (const v of Object.values(ko)) for (const word of BANNED_KO) expect(`${v} `.includes(word), `${word} in "${v}"`).toBe(false);
  });

  it('format fills named params and leaves unknown ones', () => {
    expect(format('{a} + {b}', { a: 1 })).toBe('1 + {b}');
  });
});
