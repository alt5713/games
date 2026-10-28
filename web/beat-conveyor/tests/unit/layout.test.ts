import { describe, expect, it } from 'vitest';
import { computeLayout, laneSlot, MIN_TOUCH, pathToScreen, VIEW_W } from '../../src/game/layout';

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

describe('touch targets (44 CSS px on a 360px-wide phone = 88 logical)', () => {
  it('slot hit areas tile the row and are >= MIN_TOUCH for 1..8 slots', () => {
    for (let n = 1; n <= 8; n++) {
      const l = computeLayout(16, 16, 3, n);
      l.slotHits.forEach((h, i) => {
        expect(h.w, `${n} slots #${i}`).toBeGreaterThanOrEqual(MIN_TOUCH - 1);
        expect(h.h).toBeGreaterThanOrEqual(MIN_TOUCH);
        // 보이는 슬롯을 포함
        expect(h.x).toBeLessThanOrEqual(l.slots[i].x);
        expect(h.x + h.w).toBeGreaterThanOrEqual(l.slots[i].x + l.slots[i].w);
      });
      expect(l.slotHits[0].x).toBe(0);
      expect(l.slotHits[n - 1].x + l.slotHits[n - 1].w).toBe(VIEW_W);
    }
  });
  it('lanes are at least MIN_TOUCH wide and tall', () => {
    for (const lanes of [2, 3, 4]) for (const r of computeLayout(16, 16, lanes, 5).lanes) {
      expect(r.w).toBeGreaterThanOrEqual(MIN_TOUCH);
      expect(r.h).toBeGreaterThanOrEqual(MIN_TOUCH);
    }
  });
});
