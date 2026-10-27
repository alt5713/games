import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { CARDS } from '../src/core/cards';
import { CHAPTERS } from '../src/core/chapters';
import { ENEMIES } from '../src/core/enemies';
import { COLS, ROWS } from '../src/core/grid';
import { CHAPTER_COUNT } from '../src/core/save';
import { BOARD_X, BOARD_Y, CELL, H, W } from '../src/ui/theme';
import { cellToPx, pxToCell, simToPx } from '../src/ui/layout';

describe('content data integrity', () => {
  it('save chapter count matches chapter data', () => {
    expect(CHAPTERS.length).toBe(CHAPTER_COUNT);
    CHAPTERS.forEach((c, i) => expect(c.index).toBe(i));
  });

  it('enemy stats are positive and boss abilities reference real enemies', () => {
    for (const e of Object.values(ENEMIES)) {
      expect(e.hp).toBeGreaterThan(0);
      expect(e.speed).toBeGreaterThan(0);
      expect(e.livesCost).toBeGreaterThanOrEqual(1);
      expect(e.slowResist).toBeGreaterThanOrEqual(0);
      expect(e.slowResist).toBeLessThanOrEqual(1);
      if (e.ability?.kind === 'spawn') expect(ENEMIES[e.ability.spawn]).toBeDefined();
    }
  });

  it('every chapter ends with exactly one boss wave', () => {
    for (const ch of CHAPTERS) {
      const bossWaves = ch.waves.map((w) => w.groups.some((g) => ENEMIES[g.enemy].boss));
      expect(bossWaves[bossWaves.length - 1]).toBe(true);
      expect(bossWaves.filter(Boolean).length).toBe(1);
    }
  });

  it('card ids are unique and stack limits are sane', () => {
    expect(new Set(CARDS.map((c) => c.id)).size).toBe(CARDS.length);
    for (const c of CARDS) expect(c.maxStacks).toBeGreaterThanOrEqual(1);
  });
});

describe('board pixel mapping', () => {
  it('board fits the 540x960 canvas', () => {
    expect(BOARD_X).toBeGreaterThanOrEqual(0);
    expect(BOARD_X + COLS * CELL).toBeLessThanOrEqual(W);
    expect(BOARD_Y + ROWS * CELL).toBeLessThanOrEqual(H);
  });

  it('cell centers map back to the same cell', () => {
    for (let col = 0; col < COLS; col++) {
      for (let row = 0; row < ROWS; row++) {
        const p = cellToPx(col, row);
        expect(pxToCell(p.x, p.y)).toEqual({ col, row });
        expect(pxToCell(p.x + CELL / 2 - 1, p.y - CELL / 2 + 1)).toEqual({ col, row });
        expect(simToPx(col + 0.5, row + 0.5)).toEqual(p);
      }
    }
  });

  it('points left of / above the board map outside it', () => {
    expect(pxToCell(BOARD_X - 1, BOARD_Y + 10).col).toBe(-1);
    expect(pxToCell(BOARD_X + 10, BOARD_Y - 1).row).toBe(-1);
  });
});

describe('content guard script', () => {
  const script = resolve('scripts/check-content.mjs');

  it('passes on the repository', () => {
    expect(() => execFileSync('node', [script], { stdio: 'pipe' })).not.toThrow();
  });

  it('fails when a banned word is planted', () => {
    const dir = mkdtempSync(join(tmpdir(), 'md-content-'));
    mkdirSync(join(dir, 'src'));
    // build the word at runtime so this test file never contains it
    writeFileSync(join(dir, 'src', 'x.ts'), `export const s = '${[...'laiciffo'].reverse().join('')}';\n`);
    expect(() => execFileSync('node', [script], { cwd: dir, stdio: 'pipe' })).toThrow();
  });
});
