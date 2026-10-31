import { describe, expect, it } from 'vitest';
import { STRINGS, detectLang, setLang, t } from '../src/core/i18n';

describe('i18n tables', () => {
  it('ko and en define the same keys, all non-empty', () => {
    const ko = Object.keys(STRINGS.ko).sort();
    const en = Object.keys(STRINGS.en).sort();
    expect(en).toEqual(ko);
    for (const lang of ['ko', 'en'] as const) for (const v of Object.values(STRINGS[lang])) expect(v.length).toBeGreaterThan(0);
  });

  it('placeholders match between languages', () => {
    const ph = (s: string) => (s.match(/\{\w+\}/g) ?? []).sort();
    for (const k of Object.keys(STRINGS.ko) as (keyof typeof STRINGS.ko)[]) expect(ph(STRINGS.en[k])).toEqual(ph(STRINGS.ko[k]));
  });

  it('interpolates and switches language', () => {
    setLang('en');
    expect(t('cross', { n: 2 })).toBe('Cross Bloom ×2');
    setLang('ko');
    expect(t('cross', { n: 3 })).toBe('교차 개화 ×3');
    expect(detectLang('ko-KR')).toBe('ko');
    expect(detectLang('en-US')).toBe('en');
    expect(detectLang(undefined)).toBe('ko');
  });
});
