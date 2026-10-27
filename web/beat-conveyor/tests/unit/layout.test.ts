import { describe, expect, it } from 'vitest';
import { computeLayout, laneSlot, pathToScreen, VIEW_W } from '../../src/game/layout';

describe('layout', () => {
  it('fits boards from 8 to 32 cells inside the view', () => {
    for (const n of [8, 12, 16, 24, 32]) {
      const l = computeLayout(n, n, 3, 5);
      expect(l.belt.x).toBeGreaterThanOrEqual(0);
      expect(l.belt.x + l.belt.w).toBeLessThanOrEqual(VIEW_W);
      expect(l.belt.y + l.belt.h).toBeLessThan(l.slots[0].y);
      expect(l.cell).toBeGreaterThanOrEqual(15);
    }
  });
  it('slots and lanes stay on screen for max counts', () => {
    const l = computeLayout(16, 16, 4, 8);
    expect(l.slots).toHaveLength(8);
    expect(l.slots[7].x + l.slots[7].w).toBeLessThanOrEqual(VIEW_W);
    expect(l.lanes[3].x + l.lanes[3].w).toBeLessThanOrEqual(VIEW_W);
    expect(laneSlot(l.lanes[0], 0).r).toBeGreaterThan(laneSlot(l.lanes[0], 1).r);
  });
  it('maps path points onto the ring', () => {
    const l = computeLayout(10, 10, 2, 5);
    const p = pathToScreen(l, -0.5, 0.5, 10, 10);
    expect(p.x).toBe(l.bx - l.ring / 2);
    expect(p.y).toBe(l.by + 0.5 * l.cell);
  });
});
