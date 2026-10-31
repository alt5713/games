import { describe, expect, it } from 'vitest';
import { canPlaceAnywhere, canPlaceAt, createBoard, filledCount, placementCells, plant, validAnchors } from '../src/core/board';
import { CELL_COUNT, indexOf } from '../src/core/hex';
import type { Piece } from '../src/core/pieces';

const seed: Piece = { shapeId: 'seed-1', color: 1 };
const longstem: Piece = { shapeId: 'longstem-1', color: 2 };

describe('placement rules', () => {
  it('a seed fits on every empty cell', () => {
    const b = createBoard();
    expect(validAnchors(b, seed).length).toBe(CELL_COUNT);
  });

  it('rejects out-of-bounds and occupied cells', () => {
    const b = createBoard();
    const centre = indexOf(0, 0);
    expect(plant(b, seed, centre, 1)).toEqual([centre]);
    expect(canPlaceAt(b, seed, centre)).toBe(false);
    expect(placementCells(b, seed, -1)).toBeNull();
    expect(placementCells(b, seed, CELL_COUNT)).toBeNull();
    // a 4-long stem cannot start at the far edge pointing outward
    const anchors = validAnchors(createBoard(), longstem);
    expect(anchors.length).toBeGreaterThan(0);
    expect(anchors.length).toBeLessThan(CELL_COUNT);
  });

  it('plant writes colour + owner and counts cells', () => {
    const b = createBoard();
    const cells = plant(b, longstem, indexOf(0, 0), 7)!;
    expect(cells.length).toBe(4);
    for (const i of cells) {
      expect(b.color[i]).toBe(2);
      expect(b.owner[i]).toBe(7);
    }
    expect(filledCount(b)).toBe(4);
    expect(plant(b, longstem, indexOf(0, 0), 8)).toBeNull();
  });

  it('canPlaceAnywhere false on a full board, true with one gap for a seed', () => {
    const b = createBoard();
    b.color.fill(3);
    expect(canPlaceAnywhere(b, seed)).toBe(false);
    b.color[indexOf(2, -1)] = 0;
    expect(canPlaceAnywhere(b, seed)).toBe(true);
    expect(canPlaceAnywhere(b, longstem)).toBe(false);
  });
});
