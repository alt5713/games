import { describe, expect, it } from 'vitest';
import {
  CELLS, CELL_COUNT, LINES, LINES_OF_CELL, NEIGHBORS, RADIUS, hexDistance, hexToPixel, inBounds, indexOf,
  pixelToHex, rotate60, roundHex,
} from '../src/core/hex';

describe('hex grid', () => {
  it('has 61 cells for radius 4', () => {
    expect(RADIUS).toBe(4);
    expect(CELL_COUNT).toBe(61);
    expect(CELLS.length).toBe(61);
  });

  it('indexOf is the inverse of CELLS and -1 outside', () => {
    CELLS.forEach((c, i) => expect(indexOf(c.q, c.r)).toBe(i));
    expect(indexOf(5, 0)).toBe(-1);
    expect(indexOf(3, 2)).toBe(-1); // s = -5
    expect(indexOf(4, -4)).toBeGreaterThanOrEqual(0);
    expect(inBounds(-4, 0)).toBe(true);
    expect(inBounds(-4, -1)).toBe(false);
  });

  it('neighbors: centre has 6, corners have 3, edges have 4', () => {
    const counts = NEIGHBORS.map((n) => n.length);
    expect(NEIGHBORS[indexOf(0, 0)].length).toBe(6);
    expect(NEIGHBORS[indexOf(4, 0)].length).toBe(3);
    expect(NEIGHBORS[indexOf(4, -2)].length).toBe(4);
    expect(counts.filter((c) => c === 3).length).toBe(6);
    // neighbours are symmetric
    NEIGHBORS.forEach((ns, i) => ns.forEach((j) => expect(NEIGHBORS[j]).toContain(i)));
  });

  it('has 27 lines (3 directions × 9) with lengths 5..9', () => {
    expect(LINES.length).toBe(27);
    for (const dir of [0, 1, 2]) {
      const ls = LINES.filter((l) => l.dir === dir);
      expect(ls.map((l) => l.cells.length)).toEqual([5, 6, 7, 8, 9, 8, 7, 6, 5]);
      // each direction partitions the board
      expect(ls.reduce((s, l) => s + l.cells.length, 0)).toBe(61);
    }
    LINES_OF_CELL.forEach((ls) => {
      expect(ls.length).toBe(3);
      expect(new Set(ls.map((id) => LINES[id].dir)).size).toBe(3);
    });
  });

  it('lines are straight: consecutive cells are neighbours', () => {
    for (const l of LINES) {
      for (let k = 1; k < l.cells.length; k++) {
        expect(hexDistance(CELLS[l.cells[k - 1]], CELLS[l.cells[k]])).toBe(1);
      }
    }
  });

  it('pixel round trip for every cell and jitter inside the hex', () => {
    const size = 20;
    for (const c of CELLS) {
      const p = hexToPixel(c.q, c.r, size);
      expect(pixelToHex(p.x, p.y, size)).toEqual(c);
      expect(pixelToHex(p.x + size * 0.4, p.y - size * 0.3, size)).toEqual(c);
    }
  });

  it('cube rounding picks the nearest hex', () => {
    expect(roundHex(0.2, 0.1)).toEqual({ q: 0, r: 0 });
    expect(roundHex(0.9, -0.1)).toEqual({ q: 1, r: 0 });
    expect(roundHex(-0.4, 0.9)).toEqual({ q: 0, r: 1 });
  });

  it('distance and rotation', () => {
    expect(hexDistance({ q: 0, r: 0 }, { q: 4, r: -4 })).toBe(4);
    expect(hexDistance({ q: -2, r: 1 }, { q: 1, r: 1 })).toBe(3);
    let h = { q: 2, r: -1 };
    for (let i = 0; i < 6; i++) h = rotate60(h);
    expect(h).toEqual({ q: 2, r: -1 });
    expect(hexDistance({ q: 0, r: 0 }, rotate60({ q: 3, r: -1 }))).toBe(3);
  });
});
