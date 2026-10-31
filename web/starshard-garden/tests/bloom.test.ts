import { describe, expect, it } from 'vitest';
import { SCORE, codexId, colorGroup, evaluateBloom, findConstellations, fullLines, linePoints, tierOf } from '../src/core/bloom';
import { createBoard, plant, type Board } from '../src/core/board';
import { LINES, indexOf } from '../src/core/hex';
import { newGame, playMove } from '../src/core/game';

/** Fills cells with a colour and owner serial. */
function fill(b: Board, cells: number[], color: number, owner: number) {
  for (const i of cells) {
    b.color[i] = color;
    b.owner[i] = owner;
  }
}
const line = (dir: number, value: number) => LINES.find((l) => l.dir === dir && l.value === value)!;
/** Rotating colours so no accidental constellations form (neighbours in a line differ). */
function fillStriped(b: Board, cells: number[], ownerBase: number) {
  cells.forEach((i, k) => {
    b.color[i] = (k % 2) + 1;
    b.owner[i] = ownerBase + k;
  });
}

describe('line bloom (개화)', () => {
  it('detects a full line in each of the 3 directions', () => {
    for (const dir of [0, 1, 2]) {
      const b = createBoard();
      const l = line(dir, 2);
      fillStriped(b, l.cells, 100);
      expect(fullLines(b).map((x) => x.id)).toEqual([l.id]);
    }
  });

  it('a line one cell short does not bloom', () => {
    const b = createBoard();
    const l = line(0, 0);
    fillStriped(b, l.cells.slice(1), 100);
    expect(fullLines(b)).toEqual([]);
  });

  it('scores a single line and clears exactly its cells', () => {
    const b = createBoard();
    const l = line(0, -4); // 5 cells
    fillStriped(b, l.cells, 100);
    const r = evaluateBloom(b, [l.cells[0]], 100);
    expect(r.lines.length).toBe(1);
    expect(r.crossMultiplier).toBe(1);
    expect(r.linePoints).toBe(linePoints(5));
    expect(r.points).toBe(SCORE.lineBase + SCORE.linePerCell * 5);
    expect(r.cleared).toEqual([...l.cells].sort((a, c) => a - c));
  });

  it('two lines in the same direction add up without a cross multiplier', () => {
    const b = createBoard();
    const a = line(0, -4);
    const c = line(0, 4);
    fillStriped(b, a.cells, 100);
    fillStriped(b, c.cells, 200);
    const r = evaluateBloom(b, [a.cells[0]], 100);
    expect(r.lines.length).toBe(2);
    expect(r.directions).toBe(1);
    expect(r.points).toBe(linePoints(5) * 2);
  });
});

describe('cross bloom (교차 개화)', () => {
  it('lines in two directions multiply by 2', () => {
    const b = createBoard();
    const row = line(0, 0);
    const col = line(1, 0);
    // stripe so no same-colour neighbours: use colour by (q - r) parity-ish via index order
    fillStriped(b, row.cells, 100);
    for (const i of col.cells) if (!b.color[i]) { b.color[i] = 3 + (i % 2); b.owner[i] = 300 + i; }
    const centre = indexOf(0, 0);
    const r = evaluateBloom(b, [centre], b.owner[centre]);
    expect(r.directions).toBe(2);
    expect(r.crossMultiplier).toBe(2);
    expect(r.points).toBe((linePoints(9) + linePoints(9)) * 2 + r.constellationPoints * 1);
    expect(r.cleared.length).toBe(17);
  });

  it('three directions through one cell multiply by 3', () => {
    const b = createBoard();
    const ls = [line(0, 0), line(1, 0), line(2, 0)];
    let k = 0;
    for (const l of ls) for (const i of l.cells) if (!b.color[i]) { b.color[i] = (k++ % 5) + 1; b.owner[i] = 1000 + k; }
    const r = evaluateBloom(b, [indexOf(0, 0)], -1);
    expect(r.directions).toBe(3);
    expect(r.crossMultiplier).toBe(3);
    expect(r.cleared.length).toBe(25);
  });
});

describe('constellation (별자리)', () => {
  it('3 same-colour shards from two pieces form a constellation', () => {
    const b = createBoard();
    plant(b, { shapeId: 'sprout-1', color: 4 }, indexOf(0, 0), 1);
    const placed = plant(b, { shapeId: 'seed-1', color: 4 }, indexOf(-1, 0), 2)!;
    const group = colorGroup(b, placed[0]);
    if (group.length >= 3) {
      const cs = findConstellations(b, placed, 2);
      expect(cs.length).toBe(1);
      expect(cs[0].cells.length).toBe(3);
      expect(cs[0].codexId).toBe(codexId(4, 1));
    } else {
      throw new Error('test setup: seed should touch the sprout');
    }
  });

  it('a single 3+ cell piece alone is not a constellation', () => {
    const b = createBoard();
    const placed = plant(b, { shapeId: 'stem-1', color: 2 }, indexOf(0, 0), 1)!;
    expect(findConstellations(b, placed, 1)).toEqual([]);
  });

  it('two touching shards of the same colour (size 2) are not enough', () => {
    const b = createBoard();
    plant(b, { shapeId: 'seed-1', color: 1 }, indexOf(0, 0), 1);
    const placed = plant(b, { shapeId: 'seed-1', color: 1 }, indexOf(1, 0), 2)!;
    expect(findConstellations(b, placed, 2)).toEqual([]);
  });

  it('different colours do not connect', () => {
    const b = createBoard();
    plant(b, { shapeId: 'sprout-1', color: 1 }, indexOf(0, 0), 1);
    const placed = plant(b, { shapeId: 'seed-1', color: 2 }, indexOf(-1, 0), 2)!;
    expect(findConstellations(b, placed, 2)).toEqual([]);
  });

  it('tiers by size', () => {
    expect([3, 4, 5, 6, 9].map(tierOf)).toEqual([1, 2, 3, 4, 4]);
  });

  it('constellation alone scores per cell and lights the group without clearing it', () => {
    const b = createBoard();
    fill(b, [indexOf(0, 0), indexOf(1, 0), indexOf(2, 0)], 5, 1);
    fill(b, [indexOf(3, 0)], 5, 2);
    const r = evaluateBloom(b, [indexOf(3, 0)], 2);
    expect(r.lines).toEqual([]);
    expect(r.constellations[0].tier).toBe(2);
    expect(r.points).toBe(SCORE.constellationPerCell * 4);
    expect(r.cleared.length).toBe(0);
  });
});

describe('constellation bloom (별자리 개화)', () => {
  it('line + constellation in one move doubles bloom points', () => {
    const b = createBoard();
    const l = line(0, -4);
    fillStriped(b, l.cells, 100);
    // make the last cell + a cell below it + neighbour the same colour from different pieces
    const last = l.cells[l.cells.length - 1];
    const below = indexOf(4, -3);
    const below2 = indexOf(3, -3);
    b.color[last] = 3; b.owner[last] = 999;
    b.color[below] = 3; b.owner[below] = 50;
    b.color[below2] = 3; b.owner[below2] = 51;
    // neighbours of last in the row must differ in colour
    const r = evaluateBloom(b, [last], 999);
    expect(r.lines.length).toBe(1);
    expect(r.constellations.length).toBe(1);
    expect(r.comboMultiplier).toBe(SCORE.comboMultiplier);
    expect(r.points).toBe((r.linePoints * r.crossMultiplier + r.constellationPoints) * 2);
    // only the line is cleared; the rest of the constellation stays (lit)
    expect(new Set(r.cleared).has(below2)).toBe(false);
    expect(r.cleared.length).toBe(5);
  });
});

describe('game integration', () => {
  it('playing a move that completes a line clears it and adds score + stats', () => {
    const g = newGame('garden', 1);
    const l = line(0, -4);
    fillStriped(g.board, l.cells.slice(1), 100);
    g.serial = 500;
    g.hand[0] = { shapeId: 'seed-1', color: 5 };
    const res = playMove(g, 0, l.cells[0])!;
    expect(res.bloom.lines.length).toBe(1);
    expect(res.scoreGained).toBe(1 + linePoints(5));
    expect(g.score).toBe(res.scoreGained);
    expect(g.linesBloomed).toBe(1);
    for (const i of l.cells) expect(g.board.color[i]).toBe(0);
  });

  it('lit shards stay, cannot join a second constellation, and are cleared by lines', () => {
    const g = newGame('garden', 1);
    fill(g.board, [indexOf(0, 0), indexOf(1, 0)], 2, 7);
    g.serial = 10;
    g.hand = [{ shapeId: 'seed-1', color: 2 }, { shapeId: 'seed-1', color: 2 }, { shapeId: 'seed-1', color: 1 }];
    playMove(g, 0, indexOf(-1, 0));
    expect(g.constellations).toBe(1);
    for (const i of [indexOf(-1, 0), indexOf(0, 0), indexOf(1, 0)]) {
      expect(g.board.color[i]).toBe(2);
      expect(g.board.lit[i]).toBe(1);
    }
    // a 4th same-colour shard next to the lit group alone does not re-trigger
    playMove(g, 1, indexOf(2, 0));
    expect(g.constellations).toBe(1);
    expect(g.board.lit[indexOf(2, 0)]).toBe(0);
  });

  it('records bloomed constellations in the round codex', () => {
    const g = newGame('garden', 1);
    fill(g.board, [indexOf(0, 0), indexOf(1, 0)], 2, 7);
    g.serial = 10;
    g.hand[1] = { shapeId: 'seed-1', color: 2 };
    playMove(g, 1, indexOf(-1, 0));
    expect(g.constellations).toBe(1);
    expect(g.bloomedCodex[codexId(2, 1)]).toBe(1);
  });
});
