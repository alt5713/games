import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { contrastRatio, deltaE, type Cvd } from '../../src/core/a11y';
import type { LevelData } from '../../src/core/level';
import { charToColor, PALETTE } from '../../src/core/palette';
import levelsJson from '../../src/data/levels.json';

const levels = levelsJson as LevelData[];
const CVDS: Cvd[] = ['normal', 'protan', 'deutan', 'tritan'];
/** 같은 레벨에 함께 나오는 색은 색약 시뮬레이션에서도 이 이상 차이 (ΔE76) */
const MIN_DELTA_E = 9;

describe('colour-blind safety', () => {
  it('colours that share a level stay distinguishable under protan/deutan/tritan simulation', () => {
    const fails: string[] = [];
    for (const l of levels) {
      const cols = [...new Set(l.grid.join('').replace(/\./g, ''))].map(charToColor);
      for (const cvd of CVDS)
        for (let a = 0; a < cols.length; a++)
          for (let b = a + 1; b < cols.length; b++) {
            const d = deltaE(PALETTE[cols[a]].hex, PALETTE[cols[b]].hex, cvd);
            if (d < MIN_DELTA_E) fails.push(`${l.id} ${cvd} ${PALETTE[cols[a]].name.en}/${PALETTE[cols[b]].name.en} ${d.toFixed(1)}`);
          }
    }
    expect(fails).toEqual([]);
  });

  it('every colour has a unique symbol for the colour-symbol option', () => {
    expect(new Set(PALETTE.map((p) => p.glyph)).size).toBe(PALETTE.length);
  });

  it('simulation sanity: identical colours have zero distance', () => {
    for (const cvd of CVDS) expect(deltaE(0x123456, 0x123456, cvd)).toBe(0);
    expect(deltaE(0xff0000, 0x00ff00, 'normal')).toBeGreaterThan(deltaE(0xff0000, 0x00ff00, 'deutan'));
  });
});

describe('UI text contrast (WCAG AA 4.5:1)', () => {
  const css = readFileSync(join(__dirname, '../../src/ui/style.css'), 'utf8');
  const v = (name: string) => parseInt(css.match(new RegExp(`--${name}:\\s*#([0-9a-f]{6})`))![1], 16);
  it('body, muted and accent text are readable on the background and panels', () => {
    for (const bg of ['bg', 'panel', 'panel2']) {
      expect(contrastRatio(v('text'), v(bg)), `text/${bg}`).toBeGreaterThanOrEqual(4.5);
      expect(contrastRatio(v('muted'), v(bg)), `muted/${bg}`).toBeGreaterThanOrEqual(4.5);
      expect(contrastRatio(v('accent'), v(bg)), `accent/${bg}`).toBeGreaterThanOrEqual(4.5);
    }
    // 노란 기본 버튼 위 진한 글자
    expect(contrastRatio(0x2a1d00, 0xffb703)).toBeGreaterThanOrEqual(4.5);
  });
});
