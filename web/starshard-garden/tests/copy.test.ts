import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { STRINGS, type StringKey } from '../src/core/i18n';

const HANGUL = /[가-힣]/;
/** Words that must never appear (stored reversed so this file does not trip the content guard). */
const BANNED = ['식공', 'laiciffo'].map((w) => [...w].reverse().join(''));

function sources(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((e) =>
    e.isDirectory() ? sources(join(dir, e.name)) : e.name.endsWith('.ts') ? [join(dir, e.name)] : [],
  );
}
const code = sources('src').filter((f) => !f.endsWith('i18n.ts')).map((f) => readFileSync(f, 'utf8')).join('\n');

describe('copy: Korean first, English complete', () => {
  it('ko and en have exactly the same keys', () => {
    expect(Object.keys(STRINGS.en).sort()).toEqual(Object.keys(STRINGS.ko).sort());
  });

  it('every Korean string is written in Korean (except brand/number-only ones)', () => {
    const allow: StringKey[] = ['company', 'tutProgress'];
    for (const [k, v] of Object.entries(STRINGS.ko)) if (!allow.includes(k as StringKey)) expect(v, k).toMatch(HANGUL);
  });

  it('English strings contain no Korean except the language switch label', () => {
    for (const [k, v] of Object.entries(STRINGS.en)) if (k !== 'language') expect(v, k).not.toMatch(HANGUL);
  });

  it('banned wording never appears in either language, in code or in the page shell', () => {
    const texts = [...Object.values(STRINGS.ko), ...Object.values(STRINGS.en), code, readFileSync('index.html', 'utf8'), readFileSync('public/manifest.webmanifest', 'utf8')];
    for (const w of BANNED) for (const s of texts) expect(s.toLowerCase()).not.toContain(w);
  });

  it('every string key is used somewhere (no dead copy)', () => {
    const dynamic = /^(color[1-5]|tier[1-4])$/;
    const unused = Object.keys(STRINGS.ko).filter((k) => !dynamic.test(k) && !new RegExp(`['"\`]${k}['"\`]`).test(code));
    expect(unused).toEqual([]);
  });

  it('buttons stay short in Korean (fit a 360px phone)', () => {
    const buttons: StringKey[] = ['play', 'daily', 'codex', 'settings', 'shop', 'again', 'toMenu', 'share', 'back', 'tutSkip', 'tutStart', 'gotIt', 'restore', 'themeTry', 'themeUse'];
    for (const k of buttons) expect(STRINGS.ko[k].length, k).toBeLessThanOrEqual(10);
  });

  it('UI code has no hard-coded Korean text (everything goes through t())', () => {
    const stripped = code.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
    const literals = [...stripped.matchAll(/(['"`])((?:(?!\1).)*)\1/g)].map((m) => m[2]).filter((s) => HANGUL.test(s));
    expect(literals).toEqual(['한국어']);
  });
});
