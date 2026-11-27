import { describe, expect, it } from 'vitest';
import { findClusters, findLines, findRings } from '../../src/core/patterns.ts';
import type { Board, StarKind } from '../../src/core/types.ts';

const K: Record<string, StarKind | null> = { d: 'dew', c: 'crescent', m: 'meteor', t: 'twin', p: 'polaris', '.': null };
function board(rows: string): Board {
  return rows.replace(/\s+/g, '').split('').map((ch) => K[ch] ?? null);
}

describe('lines', () => {
  it('finds a horizontal run of 3 and a vertical run of 4', () => {
    const b = board(`
      d d d c
      m c t c
      m t p c
      m d t c`);
    const lines = findLines(b, false);
    expect(lines.map((l) => [l.kind, l.cells.length]).sort()).toEqual([
      ['crescent', 4],
      ['dew', 3],
      ['meteor', 3],
    ]);
  });

  it('ignores runs of 2 and empty cells', () => {
    const b = board(`
      . . . d
      d d c c
      m t m t
      t m t m`);
    expect(findLines(b, false)).toEqual([]);
  });

  it('counts diagonals only with the diagonal option', () => {
    const b = board(`
      p c m t
      d p m c
      c d p m
      t c d t`);
    expect(findLines(b, false)).toEqual([]);
    const diag = findLines(b, true);
    expect(diag.map((l) => [l.kind, l.cells])).toEqual([
      ['dew', [4, 9, 14]],
      ['polaris', [0, 5, 10]],
    ]);
  });
});

describe('clusters', () => {
  it('needs 4 touching stars of one kind', () => {
    const b = board(`
      d d c m
      d c c m
      d t c t
      p t m p`);
    const clusters = findClusters(b);
    expect(clusters.map((c) => [c.kind, c.cells])).toEqual([
      ['dew', [0, 1, 4, 8]],
      ['crescent', [2, 5, 6, 10]],
    ]);
  });
});

describe('rings', () => {
  it('finds a 2x2 square', () => {
    const b = board(`
      m m d c
      m m c d
      d c t p
      c d p t`);
    expect(findRings(b).map((r) => [r.kind, r.cells])).toEqual([['meteor', [0, 1, 4, 5]]]);
  });

  it('keeps only the outer ring of a 3x3 border', () => {
    const b = board(`
      t t t d
      t t t c
      t t t m
      c d m p`);
    const rings = findRings(b);
    expect(rings).toHaveLength(1);
    expect(rings[0]?.cells).toHaveLength(8);
  });

  it('finds a hollow 4x4 border', () => {
    const b = board(`
      c c c c
      c d m c
      c t p c
      c c c c`);
    const rings = findRings(b);
    expect(rings).toHaveLength(1);
    expect(rings[0]?.cells).toHaveLength(12);
  });
});
