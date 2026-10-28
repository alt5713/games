import { describe, expect, it } from 'vitest';
import { applyOps, background, frame, mirror, pad, recolor, scale2 } from '../../src/core/artops';
import { buildAllLevels } from '../../src/core/buildLevels';
import { generateLevel, idealSequence, mergeTiny } from '../../src/core/generator';
import { totalAmmoByColor, validateLevel, type LevelData } from '../../src/core/level';
import { createRng } from '../../src/core/rng';
import { solve } from '../../src/core/solver';
import { ARTS } from '../../src/data/arts';
import levelsJson from '../../src/data/levels.json';

const levels = levelsJson as LevelData[];

describe('pixel arts', () => {
  it('are rectangular, 16..32 wide when padded, and use palette chars only', () => {
    for (const a of ARTS) {
      const w = a.rows[0].length;
      for (const r of a.rows) expect(r.length, a.key).toBe(w);
      expect(w).toBeLessThanOrEqual(32);
      expect(a.rows.join('')).toMatch(/^[.0-9ab]+$/);
    }
    expect(ARTS.find((a) => a.key === 'starstage')!.rows).toHaveLength(32);
  });
});

describe('art ops', () => {
  const art = ['01', '2.'];
  it('pad centers', () => expect(pad(art, 4, 4)).toEqual(['....', '.01.', '.2..', '....']));
  it('recolor/mirror', () => {
    expect(recolor(art, { '0': '5' })).toEqual(['51', '2.']);
    expect(mirror(art)).toEqual(['10', '.2']);
  });
  it('background fills only empty cells', () => expect(background(art, 'stripes', ['6', '7'])).toEqual(['01', '26']));
  it('frame adds a border and scale2 doubles', () => {
    expect(frame(art, ['a', 'b'])).toHaveLength(4);
    expect(frame(art, ['a', 'b'])[0]).toHaveLength(4);
    expect(scale2(art)).toEqual(['0011', '0011', '22..', '22..']);
    expect(applyOps(art, [{ op: 'mirror' }, { op: 'scale2' }])[0]).toBe('1100');
  });
});

describe('generator', () => {
  const grid = pad(ARTS[1].rows, 16, 16);
  it('ideal sequence ammo matches block counts', () => {
    const seq = idealSequence(grid, 4, [8, 12], createRng(3));
    const lvl = { lanes: [seq] };
    const counts = totalAmmoByColor(lvl);
    expect(counts[8] + counts[0] + counts[9]).toBe(grid.join('').replace(/\./g, '').length);
  });
  it('mergeTiny keeps totals and removes 1-2 ammo robots where possible', () => {
    const merged = mergeTiny([{ c: 1, a: 5 }, { c: 1, a: 1 }, { c: 2, a: 2 }]);
    expect(merged).toEqual([{ c: 1, a: 6 }, { c: 2, a: 2 }]);
  });
  it('is deterministic per seed and produces solvable levels', () => {
    const p = { id: 'X1', index: 0, name: { ko: 'x', en: 'x' }, art: 'heart', grid, lanes: 3, beltCapacity: 4, slots: 5, chunk: [8, 14] as [number, number], noise: 0.3, stepMs: 80, difficulty: 3, seed: 9 };
    const a = generateLevel(p);
    expect(generateLevel(p)).toEqual(a);
    expect(validateLevel(a)).toEqual([]);
    expect(solve(a).won).toBe(true);
  });
});

describe('shipped 50 levels (world 1: 40, world 2: 10)', () => {
  it('has 50 valid levels with sequential ids', () => {
    expect(levels).toHaveLength(50);
    levels.forEach((l, i) => {
      expect(validateLevel(l), l.id).toEqual([]);
      expect(l.index).toBe(i);
      expect(l.id).toBe(`L${String(i + 1).padStart(2, '0')}`);
      expect(Math.max(l.width, l.height)).toBeGreaterThanOrEqual(16);
      expect(l.slots).toBe(5);
    });
  });
  it('every level is solvable by the greedy solver', () => {
    for (const l of levels) expect(solve(l).won, l.id).toBe(true);
  });
  it('levels.json is up to date with the generator (run npm run gen:levels)', () => {
    expect(buildAllLevels()).toEqual(levels);
  });
  it('difficulty never decreases within a world and work grows from start to finish', () => {
    for (let i = 1; i < levels.length; i++) if (i !== 40) expect(levels[i].difficulty).toBeGreaterThanOrEqual(levels[i - 1].difficulty);
    const robots = (l: LevelData) => l.lanes.flat().length;
    const avg = (ls: LevelData[]) => ls.reduce((s, l) => s + robots(l), 0) / ls.length;
    expect(avg(levels.slice(30))).toBeGreaterThan(avg(levels.slice(10, 20)));
    expect(avg(levels.slice(10, 20))).toBeGreaterThan(avg(levels.slice(0, 10)));
    expect(levels[39].art).toBe('starstage');
  });
});
