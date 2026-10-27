import { describe, expect, it } from 'vitest';
import { CARDS } from '../src/core/cards';
import { CHAPTERS } from '../src/core/chapters';
import { ENEMIES } from '../src/core/enemies';
import { detectLang, LANGS, STRINGS, t, type StringKey } from '../src/core/i18n';
import { UNIT_TYPES } from '../src/core/units';

const placeholders = (s: string) => (s.match(/\{\w+\}/g) ?? []).sort();

describe('i18n', () => {
  it('every language has the same keys and placeholders', () => {
    const keys = Object.keys(STRINGS.ko) as StringKey[];
    for (const lang of LANGS) {
      expect(Object.keys(STRINGS[lang]).sort()).toEqual([...keys].sort());
      for (const k of keys) {
        expect(STRINGS[lang][k].length).toBeGreaterThan(0);
        expect(placeholders(STRINGS[lang][k])).toEqual(placeholders(STRINGS.ko[k]));
      }
    }
  });

  it('has names for all game content', () => {
    const need = [
      ...CARDS.flatMap((c) => [`card.${c.id}.name`, `card.${c.id}.desc`]),
      ...UNIT_TYPES.map((u) => `unit.${u}`),
      ...Object.keys(ENEMIES).map((e) => `enemy.${e}`),
      ...CHAPTERS.map((c) => `chapter.${c.id}`),
    ];
    for (const k of need) expect(STRINGS.ko).toHaveProperty([k]);
  });

  it('formats placeholders', () => {
    expect(t('hud.wave', { n: 3, total: 10 }, 'ko')).toBe('웨이브 3/10');
    expect(t('hud.wave', { n: 3, total: 10 }, 'en')).toBe('Wave 3/10');
  });

  it('includes the fan-made disclaimer', () => {
    expect(t('app.disclaimer', undefined, 'ko')).toBe('이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.');
  });

  it('detects language', () => {
    expect(detectLang('ko-KR')).toBe('ko');
    expect(detectLang('en-US')).toBe('en');
    expect(detectLang(undefined)).toBe('ko');
  });
});
