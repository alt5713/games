import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { CELLS, CELL_COUNT, indexOf } from '../src/core/hex';
import { CENTER, handleKey, initialKeyState, moveCursor } from '../src/ui/keyboard';
import { defaultSave, migrate } from '../src/core/save';

describe('keyboard play', () => {
  it('every cell can be reached with the arrow keys and the cursor never leaves the garden', () => {
    const seen = new Set<number>([CENTER]);
    let frontier = [initialKeyState()];
    for (let depth = 0; depth < 20 && frontier.length; depth++) {
      const next = [];
      for (const s of frontier) {
        for (const d of ['left', 'right', 'up', 'down'] as const) {
          const n = moveCursor(s, d);
          expect(n.cursor).toBeGreaterThanOrEqual(0);
          expect(n.cursor).toBeLessThan(CELL_COUNT);
          const key = n.cursor * 2 + (n.leanRight ? 1 : 0);
          if (!seen.has(key)) {
            seen.add(key);
            next.push(n);
          }
        }
      }
      frontier = next;
    }
    const cells = new Set([...seen].map((k) => Math.floor(k / 2)));
    expect(cells.size).toBe(CELL_COUNT);
  });

  it('up then down returns to the start (straight vertical runs)', () => {
    let s = initialKeyState();
    s = moveCursor(s, 'up');
    s = moveCursor(s, 'up');
    s = moveCursor(s, 'down');
    s = moveCursor(s, 'down');
    expect(s.cursor).toBe(CENTER);
    // two ups from the centre stay roughly above it (one lean each way)
    let u = moveCursor(moveCursor(initialKeyState(), 'up'), 'up');
    expect(CELLS[u.cursor].r).toBe(-2);
    expect(Math.abs(CELLS[u.cursor].q + CELLS[u.cursor].r / 2)).toBeLessThanOrEqual(0.5);
    u = moveCursor({ ...initialKeyState(), cursor: indexOf(0, -4) }, 'up');
    expect(u.cursor).toBe(indexOf(0, -4)); // top edge: stays
  });

  it('1/2/3 pick, same key or Esc puts back, Enter plants, empty slots are ignored', () => {
    const filled = [true, false, true];
    let r = handleKey(initialKeyState(), '2', filled);
    expect(r.action.kind).toBe('none');
    r = handleKey(r.state, '3', filled);
    expect(r.action).toEqual({ kind: 'pick', slot: 2 });
    r = handleKey(r.state, 'ArrowRight', filled);
    expect(r.action.kind).toBe('move');
    const plant = handleKey(r.state, 'Enter', filled);
    expect(plant.action).toEqual({ kind: 'plant', slot: 2, anchor: indexOf(1, 0) });
    expect(handleKey(r.state, ' ', filled).action.kind).toBe('plant');
    expect(handleKey(r.state, 'Escape', filled)).toMatchObject({ action: { kind: 'cancel' }, state: { slot: null } });
    expect(handleKey(r.state, '3', filled)).toMatchObject({ action: { kind: 'cancel' }, state: { slot: null } });
    expect(handleKey(initialKeyState(), 'Enter', filled).action.kind).toBe('none');
    expect(handleKey(initialKeyState(), 'x', filled).action.kind).toBe('none');
  });
});

describe('large text, motion and colour-blind aids', () => {
  it('every CSS font size goes through the text-scale variable', () => {
    const css = readFileSync('src/style.css', 'utf8');
    expect(css).not.toMatch(/font-size:\s*\d+px/);
    expect(css).not.toMatch(/font:\s*\d+\s+\d+px/);
    expect(css).toContain('html.large-text { --ts: 1.25; }');
    expect(css).toContain('html.reduce-motion .screen { animation: none; }');
    expect(css).toContain(':focus-visible');
  });

  it('large text is a saved setting (off by default)', () => {
    expect(defaultSave().settings.largeText).toBe(false);
    expect(migrate({ v: 2, settings: { largeText: true } }).settings.largeText).toBe(true);
  });

  it('colour shapes are on by default and each colour has its own codex mark', () => {
    expect(defaultSave().settings.glyphs).toBe(true);
    const app = readFileSync('src/ui/app.ts', 'utf8');
    const marks = /const GLYPH_CHAR = \[([^\]]+)\]/.exec(app)![1].split(',').map((s) => s.trim()).slice(1);
    expect(new Set(marks).size).toBe(5);
  });
});
