import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { detectLang, STRINGS, t } from '../../src/core/i18n';

describe('i18n', () => {
  it('ko and en tables have identical keys and no empty values', () => {
    expect(Object.keys(STRINGS.en).sort()).toEqual(Object.keys(STRINGS.ko).sort());
    for (const lang of ['ko', 'en'] as const) for (const v of Object.values(STRINGS[lang])) expect(v.trim()).not.toBe('');
  });
  it('placeholders match between languages', () => {
    const ph = (s: string) => (s.match(/\{\w+\}/g) ?? []).sort().join();
    for (const k of Object.keys(STRINGS.ko) as (keyof typeof STRINGS.ko)[]) expect(ph(STRINGS.en[k]), k).toBe(ph(STRINGS.ko[k]));
  });
  it('interpolates params', () => {
    expect(t('hud.level', { n: 3 }, 'ko')).toBe('레벨 3');
    expect(t('hud.level', { n: 3 }, 'en')).toBe('Level 3');
  });
  it('carries the required disclaimer and avoids forbidden words', () => {
    expect(t('app.disclaimer', undefined, 'ko')).toBe('이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.');
    const all = [...Object.values(STRINGS.ko), ...Object.values(STRINGS.en)].join('\n');
    expect(all).not.toMatch(/공식|official|lego|레고/i);
  });
  it('detects language', () => {
    expect(detectLang('ko-KR')).toBe('ko');
    expect(detectLang('en-US')).toBe('en');
    expect(detectLang(undefined)).toBe('ko');
  });
});

describe('string table audit', () => {
  const ROOT = join(__dirname, '../..');
  const walk = (d: string): string[] => readdirSync(d).flatMap((f) => (statSync(join(d, f)).isDirectory() ? walk(join(d, f)) : [join(d, f)]));
  const code = walk(join(ROOT, 'src')).filter((f) => f.endsWith('.ts') && !f.endsWith('i18n.ts'));
  const all = code.map((f) => readFileSync(f, 'utf8')).join('\n');

  it('every key in the table is used somewhere (no dead strings)', () => {
    const dynamicPrefixes = ['tutorial.', 'booster.', 'shop.skin.'];
    const unused = Object.keys(STRINGS.ko).filter((k) => !all.includes(`'${k}'`) && !dynamicPrefixes.some((p) => k.startsWith(p)));
    expect(unused).toEqual([]);
  });

  it('UI code has no hard-coded Korean outside the string table (comments and data excluded)', () => {
    const ui = code.filter((f) => /src[\\/](app|ui|game)/.test(f));
    for (const f of ui) {
      const src = readFileSync(f, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '').replace(/'한국어'/g, '');
      expect(src, f).not.toMatch(/[가-힣]/);
    }
  });

  it('settings toggles describe state, not an action', () => {
    expect(STRINGS.ko['settings.on']).toBe('켜짐');
    expect(STRINGS.ko['settings.off']).toBe('꺼짐');
  });
});
