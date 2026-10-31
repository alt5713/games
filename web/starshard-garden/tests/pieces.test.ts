import { describe, expect, it } from 'vitest';
import { SHAPES, SHAPES_BY_SIZE, SHAPE_BY_ID, canonicalKey, isConnected, shapeKey } from '../src/core/pieces';

describe('piece shapes', () => {
  it('enumerates every fixed polyhex of size 1..4', () => {
    expect(SHAPES_BY_SIZE.map((s) => s.length)).toEqual([1, 3, 11, 44]);
    expect(SHAPES.length).toBe(59);
  });

  it('all shapes are connected, distinct, 1..4 cells and contain the anchor', () => {
    const keys = new Set<string>();
    for (const s of SHAPES) {
      expect(s.cells.length).toBe(s.size);
      expect(s.size).toBeGreaterThanOrEqual(1);
      expect(s.size).toBeLessThanOrEqual(4);
      expect(isConnected(s.cells)).toBe(true);
      expect(s.cells.some((c) => c.q === 0 && c.r === 0)).toBe(true);
      keys.add(shapeKey(s.cells));
    }
    expect(keys.size).toBe(SHAPES.length);
  });

  it('ids are unique and families group rotations', () => {
    expect(SHAPE_BY_ID.size).toBe(SHAPES.length);
    const fam = new Map<string, Set<string>>();
    for (const s of SHAPES) {
      if (!fam.has(s.family)) fam.set(s.family, new Set());
      fam.get(s.family)!.add(canonicalKey(s.cells));
    }
    for (const set of fam.values()) expect(set.size).toBe(1);
    expect(fam.size).toBe(15);
  });

  it('detects disconnected shapes', () => {
    expect(isConnected([{ q: 0, r: 0 }, { q: 2, r: 0 }])).toBe(false);
    expect(isConnected([{ q: 0, r: 0 }, { q: 1, r: -1 }])).toBe(true);
  });
});
