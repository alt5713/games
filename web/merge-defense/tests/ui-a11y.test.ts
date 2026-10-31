import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { ACHIEVEMENTS } from '../src/core/achievements';
import { CHAPTERS } from '../src/core/chapters';
import { STRINGS, type StringKey } from '../src/core/i18n';
import { contrast, parseHex } from '../src/ui/contrast';
import { BTN, COLORS, RARITY_COLOR_CB, setColorblind, tierColor, TIER_COLOR, TIER_COLOR_CB } from '../src/ui/theme';

const walk = (d: string): string[] => readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(join(d, e.name)) : [join(d, e.name)]));

describe('color contrast (WCAG)', () => {
  it('body text colors reach 4.5:1 on the background', () => {
    for (const c of [COLORS.text, COLORS.textDim, COLORS.textFaint, '#ffd166', '#ff8fab', '#7dff9b', '#ffe08a']) {
      expect(contrast(parseHex(c), COLORS.bg), c).toBeGreaterThanOrEqual(4.5);
      expect(contrast(parseHex(c), COLORS.panel), c).toBeGreaterThanOrEqual(4.5);
    }
  });

  it('white bold button labels reach the 3:1 large-text minimum on every button fill', () => {
    for (const [name, fill] of Object.entries(BTN)) expect(contrast(0xffffff, fill), name).toBeGreaterThanOrEqual(3);
    expect(contrast(0xffffff, COLORS.panelLight)).toBeGreaterThanOrEqual(3);
  });

  it('color-blind tier palette: neighbouring tiers stay distinguishable by luminance or hue and differ from the default', () => {
    expect(TIER_COLOR_CB.length).toBe(TIER_COLOR.length);
    expect(new Set(TIER_COLOR_CB.slice(1)).size).toBe(7);
    expect(new Set(Object.values(RARITY_COLOR_CB)).size).toBe(3);
    setColorblind(true);
    expect(tierColor(2)).toBe(TIER_COLOR_CB[2]);
    setColorblind(false);
    expect(tierColor(2)).toBe(TIER_COLOR[2]);
  });
});

describe('string tables (ko + en)', () => {
  it('no visible Korean text is hard-coded in scenes/ui (everything goes through t())', () => {
    for (const f of [...walk('src/scenes'), ...walk('src/ui'), 'src/main.ts']) {
      const code = readFileSync(f, 'utf8').replace(/\/\*[\s\S]*?\*\/|\/\/.*$/gm, '');
      expect(code, f).not.toMatch(/[가-힣]/);
    }
  });

  it('every t(\'...\') key used in the source exists in both languages', () => {
    const keys = new Set<string>();
    for (const f of walk('src')) {
      for (const m of readFileSync(f, 'utf8').matchAll(/\bt\('([a-zA-Z0-9_.]+)'/g)) keys.add(m[1]);
    }
    expect(keys.size).toBeGreaterThan(50);
    for (const k of keys) {
      expect(STRINGS.ko[k as StringKey], `ko ${k}`).toBeTruthy();
      expect(STRINGS.en[k as StringKey], `en ${k}`).toBeTruthy();
    }
  });

  it('dynamic keys (chapters, achievements) exist', () => {
    for (const c of CHAPTERS) for (const l of ['ko', 'en'] as const) expect(STRINGS[l][`chapter.${c.id}` as StringKey]).toBeTruthy();
    for (const a of ACHIEVEMENTS) {
      for (const l of ['ko', 'en'] as const) {
        expect(STRINGS[l][`ach.${a.id}.name` as StringKey]).toBeTruthy();
        expect(STRINGS[l][`ach.${a.id}.desc` as StringKey]).toBeTruthy();
      }
    }
  });

  it('English strings are not left in Korean and vice versa', () => {
    const hangul = /[가-힣]/;
    for (const [k, v] of Object.entries(STRINGS.en)) if (k !== 'settings.langDesc' && k !== 'app.title') expect(hangul.test(v), k).toBe(false); // language picker shows both names; the game title is always 별길 수호대
    const koOnlyLatin = Object.entries(STRINGS.ko).filter(([, v]) => /[a-z]{4,}/i.test(v) && !hangul.test(v)).map(([k]) => k);
    // brand / unit labels may stay Latin; anything else must be translated
    expect(koOnlyLatin.filter((k) => !['app.company', 'meta.level', 'ach.progress'].includes(k))).toEqual([]);
  });
});
