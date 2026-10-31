import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { contrast, deltaE, mix, minPairDelta, parseHex, simulate, toHex } from '../src/ui/color';
import { FX, GEM, GEM_DARK, PALETTE, THEMES, cssVars, type ThemeId } from '../src/ui/theme';

/** Composites an 'rgba(r,g,b,a)' or hex colour over an opaque hex background. */
function over(fg: string, bg: string): string {
  const m = /^rgba\((\d+),(\d+),(\d+),([\d.]+)\)$/.exec(fg.replace(/\s/g, ''));
  if (!m) return fg;
  const top = toHex([Number(m[1]) / 255, Number(m[2]) / 255, Number(m[3]) / 255]);
  return mix(bg, top, Number(m[4]));
}

const SHARDS = GEM.slice(1);

describe('colour helpers', () => {
  it('parse/format round-trip, contrast extremes, ΔE identity', () => {
    expect(toHex(parseHex('#12abef'))).toBe('#12abef');
    expect(contrast('#000000', '#ffffff')).toBeCloseTo(21, 0);
    expect(contrast('#777777', '#777777')).toBeCloseTo(1);
    expect(deltaE('#f07487', '#f07487')).toBe(0);
    expect(simulate('#808080', 'deutan')).toBe('#808080');
    expect(() => parseHex('#xyz')).toThrow();
  });
});

describe('five shard colours', () => {
  it('there are exactly five distinct shard colours', () => {
    expect(SHARDS).toHaveLength(5);
    expect(new Set(SHARDS).size).toBe(5);
    expect(GEM_DARK.slice(1).every((c) => /^#[0-9a-f]{6}$/.test(c))).toBe(true);
  });

  it('stay clearly apart with normal colour vision (ΔE ≥ 40)', () => {
    expect(minPairDelta(SHARDS)).toBeGreaterThanOrEqual(40);
  });

  it('stay apart for protan, deutan and tritan vision (ΔE ≥ 18)', () => {
    for (const k of ['protan', 'deutan', 'tritan'] as const) expect(minPairDelta(SHARDS, k), k).toBeGreaterThanOrEqual(18);
  });

  it('stand out against the empty garden in every theme (contrast ≥ 3:1)', () => {
    for (const id of Object.keys(THEMES) as ThemeId[]) {
      const th = THEMES[id];
      // The board covers the middle of the sky gradient, under the ground layer.
      for (const k of [0.3, 0.5, 0.75]) {
        const cell = over(th.cellEmpty, over(th.ground, mix(th.skyTop, th.skyBottom, k)));
        for (const c of SHARDS) expect(contrast(c, cell), `${id} ${c} on ${cell}`).toBeGreaterThanOrEqual(3);
      }
    }
  });

  it('the colour-blind glyph ink is readable on every shard (contrast ≥ 2.5:1)', () => {
    for (const c of SHARDS) expect(contrast(over('rgba(42,24,70,0.62)', c), c)).toBeGreaterThanOrEqual(2.5);
  });
});

describe('UI tokens', () => {
  it('overlay text is readable on panels and floating text on its outline', () => {
    for (const id of Object.keys(THEMES) as ThemeId[]) {
      const th = THEMES[id];
      const panel = over(th.panel, th.skyTop);
      expect(contrast(th.ui, panel), id).toBeGreaterThanOrEqual(7);
      expect(contrast(PALETTE.inkDim, panel), id).toBeGreaterThanOrEqual(4.5);
    }
    expect(contrast(PALETTE.goldInk, PALETTE.gold)).toBeGreaterThanOrEqual(7);
    expect(contrast(PALETTE.pinkInk, PALETTE.pink)).toBeGreaterThanOrEqual(4.5);
    const outline = over(FX.textOutline, PALETTE.night700);
    for (const c of [FX.scoreText, FX.labelText, FX.smallScoreText]) expect(contrast(c, outline)).toBeGreaterThanOrEqual(7);
  });

  it('style.css :root defaults equal the night theme tokens', () => {
    const css = readFileSync('src/style.css', 'utf8');
    const root = css.slice(css.indexOf(':root'), css.indexOf('}'));
    for (const [k, v] of Object.entries(cssVars('night'))) {
      const m = new RegExp(`${k}:\\s*([^;]+);`).exec(root);
      expect(m?.[1].replace(/\s/g, ''), k).toBe(v.replace(/\s/g, ''));
    }
  });

  it('index.html and the manifest use the palette colours', () => {
    const html = readFileSync('index.html', 'utf8');
    const manifest = JSON.parse(readFileSync('public/manifest.webmanifest', 'utf8'));
    expect(html).toContain(`name="theme-color" content="${PALETTE.night800}"`);
    expect(manifest.theme_color).toBe(PALETTE.night800);
    expect(manifest.background_color).toBe(PALETTE.night900);
  });

  it('no hard-coded hex colours outside theme.ts (everything goes through tokens)', () => {
    const dirs = ['src/ui', 'src/audio', 'src/platform', 'src/core'];
    const hits: string[] = [];
    for (const d of dirs) {
      for (const f of readdirSync(d)) {
        if (!f.endsWith('.ts') || f === 'theme.ts' || f === 'color.ts') continue;
        const text = readFileSync(join(d, f), 'utf8');
        for (const m of text.matchAll(/['"`]#[0-9a-fA-F]{3,8}\b/g)) hits.push(`${d}/${f}: ${m[0]}`);
      }
    }
    expect(hits).toEqual([]);
  });
});
