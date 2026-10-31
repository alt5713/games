import { describe, expect, it } from 'vitest';
import { createBoard, plant } from '../src/core/board';
import { HAND_SIZE, dealHand } from '../src/core/dealer';
import { newGame, playMove } from '../src/core/game';
import { indexOf } from '../src/core/hex';
import { createRng } from '../src/core/rng';
import type { Piece } from '../src/core/pieces';
import { pieceCentroid, slotAt, snapAnchor } from '../src/ui/drag';
import { cellCenter, computeLayout, slotCenter } from '../src/ui/layout';

const l = computeLayout(405, 720);
const sprout: Piece = { shapeId: 'sprout-1', color: 3 };

describe('layout', () => {
  it('fits the 61-cell board inside the play column, above the tray', () => {
    let minX = Infinity, maxX = -Infinity, minY = Infinity, maxY = -Infinity;
    for (let i = 0; i < 61; i++) {
      const p = cellCenter(l, i);
      minX = Math.min(minX, p.x - l.cell); maxX = Math.max(maxX, p.x + l.cell);
      minY = Math.min(minY, p.y - l.cell); maxY = Math.max(maxY, p.y + l.cell);
    }
    expect(minX).toBeGreaterThanOrEqual(l.column.x);
    expect(maxX).toBeLessThanOrEqual(l.column.x + l.column.w);
    expect(minY).toBeGreaterThanOrEqual(l.hudHeight);
    expect(maxY).toBeLessThanOrEqual(l.tray.y);
  });

  it('centres the column on wide (desktop) screens', () => {
    const d = computeLayout(1600, 900);
    expect(d.column.w).toBeLessThan(1600);
    expect(d.column.x + d.column.w / 2).toBeCloseTo(800);
  });

  it('slotAt finds the tray slot under a point', () => {
    for (let s = 0; s < 3; s++) {
      const c = slotCenter(l, s);
      expect(slotAt(l, c.x, c.y)).toBe(s);
    }
    expect(slotAt(l, l.boardCx, l.boardCy)).toBe(-1);
  });
});

describe('drag snapping', () => {
  it('snaps a piece dropped over a cell to that anchor', () => {
    const b = createBoard();
    const a = indexOf(1, -1);
    const p = cellCenter(l, a);
    const cen = pieceCentroid(sprout, l.cell);
    const snap = snapAnchor(l, b, sprout, p.x + cen.x + 3, p.y + cen.y - 2);
    expect(snap?.anchor).toBe(a);
    expect(snap?.cells.length).toBe(2);
  });

  it('slides to the nearest legal neighbour when the exact spot is blocked', () => {
    const b = createBoard();
    const a = indexOf(0, 0);
    plant(b, { shapeId: 'seed-1', color: 1 }, a, 1);
    const p = cellCenter(l, a);
    const right = cellCenter(l, indexOf(1, 0));
    const cen = pieceCentroid(sprout, l.cell);
    // pointer slightly closer to the blocked anchor than to its right neighbour
    const x = p.x + (right.x - p.x) * 0.48;
    const snap = snapAnchor(l, b, sprout, x + cen.x, p.y + cen.y);
    expect(snap?.anchor).toBe(indexOf(1, 0));
    expect(snap!.cells).not.toContain(a);
  });

  it('returns null far outside the garden', () => {
    expect(snapAnchor(l, createBoard(), sprout, -500, -500)).toBeNull();
  });
});

describe('hand of three', () => {
  it('deals 3 and refills only after all 3 are used', () => {
    expect(dealHand(createRng(1), 0).length).toBe(HAND_SIZE);
    const g = newGame('garden', 42);
    const spots = [indexOf(-3, 0), indexOf(0, 0), indexOf(3, 0)];
    // place the first two pieces anywhere legal
    for (let k = 0; k < 2; k++) {
      const piece = g.hand[k]!;
      let placed = false;
      for (let a = 0; a < 61 && !placed; a++) placed = !!playMove(g, k, (a + spots[k]) % 61);
      expect(placed).toBe(true);
      expect(g.hand[k]).toBeNull();
      expect(piece).toBeTruthy();
    }
    expect(g.deals).toBe(1);
    let res = null;
    for (let a = 0; a < 61 && !res; a++) res = playMove(g, 2, a);
    expect(res?.newHand).toBe(true);
    expect(g.deals).toBe(2);
    expect(g.hand.every((p) => p !== null)).toBe(true);
  });

  it('rejects an empty slot and an illegal anchor', () => {
    const g = newGame('garden', 3);
    expect(playMove(g, 0, -1)).toBeNull();
    let ok = null;
    for (let a = 0; a < 61 && !ok; a++) ok = playMove(g, 0, a);
    expect(playMove(g, 0, 30)).toBeNull();
  });
});
