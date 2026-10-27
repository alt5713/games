import { describe, expect, it } from 'vitest';
import { buildLayout, cellKey, COLS, LAYOUTS, positionAt, ROWS } from '../src/core/grid';

describe('grid layouts', () => {
  for (const layout of Object.values(LAYOUTS)) {
    it(`${layout.id}: slots and path cells partition the board`, () => {
      expect(layout.slots.length + layout.pathCells.size).toBe(COLS * ROWS);
      for (const s of layout.slots) expect(layout.pathCells.has(cellKey(s))).toBe(false);
      expect(layout.slots.length).toBeGreaterThanOrEqual(25);
    });

    it(`${layout.id}: path starts above and ends below the board`, () => {
      expect(layout.waypoints[0].row).toBeLessThan(0);
      expect(layout.waypoints[layout.waypoints.length - 1].row).toBeGreaterThanOrEqual(ROWS);
    });
  }

  it('rejects diagonal segments', () => {
    expect(() => buildLayout('bad', [{ col: 0, row: 0 }, { col: 1, row: 1 }])).toThrow();
  });

  it('positionAt walks the polyline', () => {
    const l = buildLayout('t', [{ col: 0, row: -1 }, { col: 0, row: 1 }, { col: 3, row: 1 }]);
    expect(l.length).toBe(5);
    expect(positionAt(l, 0)).toEqual({ x: 0.5, y: -0.5 });
    expect(positionAt(l, 2)).toEqual({ x: 0.5, y: 1.5 });
    expect(positionAt(l, 3.5)).toEqual({ x: 2, y: 1.5 });
    expect(positionAt(l, 99)).toEqual({ x: 3.5, y: 1.5 });
  });
});
