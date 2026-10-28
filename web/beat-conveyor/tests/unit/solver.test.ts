import { describe, expect, it } from 'vitest';
import { GameEngine } from '../../src/core/engine';
import { distribute, shuffleOrder } from '../../src/core/generator';
import { createRng } from '../../src/core/rng';
import { shotOpportunities, solve, suggestLaunch } from '../../src/core/solver';
import { pathCell, pathLength } from '../../src/core/conveyor';
import { lvl } from './helpers';

describe('solver details', () => {
  it('counts shot opportunities per colour from all four sides', () => {
    const e = new GameEngine(lvl(['01', '10'], [[{ c: 0, a: 2 }, { c: 1, a: 2 }]]));
    const opp = shotOpportunities(e);
    // 2x2: 8 lines, each sees one block
    expect(opp[0] + opp[1]).toBe(8);
  });

  it('prefers a parked slot robot with useful ammo over a lane robot', () => {
    const e = new GameEngine(lvl(['0000', '....', '....', '1111'], [[{ c: 1, a: 4 }], [{ c: 0, a: 4 }]]));
    e.slots[0] = { id: 99, c: 0, ammo: 4 };
    const s = suggestLaunch(e)!;
    expect(s.from).toEqual({ kind: 'slot', slot: 0 });
  });

  it('returns null while the entry is busy or the belt is full', () => {
    const e = new GameEngine(lvl(['0000', '....', '....', '....'], [[{ c: 0, a: 2 }, { c: 0, a: 2 }]]));
    e.launchFromLane(0);
    expect(suggestLaunch(e)).toBeNull();
  });

  it('only digs a useless robot out when forced or the belt is empty', () => {
    // 보이는 색은 0 뿐인데 맨 앞 로봇은 색 1 → 쓸모 없음
    const e = new GameEngine(lvl(['00', '11'], [[{ c: 1, a: 2 }, { c: 0, a: 2 }]], { width: 2, height: 2 }));
    e.board.remove(0, 1);
    e.board.remove(1, 1);
    // 이제 색 1 블록 없음 → 로봇 c1 은 쏠 곳이 없다 (보드 상태만 바꾼 인위적 상황)
    const s = suggestLaunch(e);
    expect(s?.score).toBe(0);
  });

  it('solve reports stats for a trivially solvable level', () => {
    const r = solve(lvl(['0000', '....', '....', '....'], [[{ c: 0, a: 4 }]]));
    expect(r.won).toBe(true);
    expect(r.launches).toBe(1);
    expect(r.ticks).toBeGreaterThan(0);
  });

  it('gives up (does not loop forever) on an unsolvable level', () => {
    const r = solve(lvl(['01', '10'], [[{ c: 0, a: 1 }, { c: 1, a: 2 }]]), 5_000);
    expect(r.won).toBe(false);
  });
});

describe('generator helpers', () => {
  const seq = Array.from({ length: 20 }, (_, i) => ({ c: i % 4, a: 3 + i }));
  const key = (xs: { c: number; a: number }[]) => xs.map((r) => `${r.c}:${r.a}`).sort().join();

  it('shuffleOrder keeps the same robots and is deterministic', () => {
    const a = shuffleOrder(seq, 0.5, 3, createRng(1));
    expect(key(a)).toBe(key(seq));
    expect(shuffleOrder(seq, 0.5, 3, createRng(1))).toEqual(a);
    expect(shuffleOrder(seq, 0, 3, createRng(1))).toEqual(seq);
  });

  it('distribute deals round-robin and drops empty lanes', () => {
    const lanes = distribute(seq.slice(0, 5), 3);
    expect(lanes.map((l) => l.length)).toEqual([2, 2, 1]);
    expect(lanes[0][0]).toEqual(seq[0]);
    expect(lanes[1][0]).toEqual(seq[1]);
    expect(distribute(seq.slice(0, 2), 4)).toHaveLength(2);
  });
});

describe('conveyor path coverage', () => {
  it('visits every side line exactly once per lap and rejects bad indices', () => {
    const w = 5;
    const h = 3;
    const seen = new Set<string>();
    for (let i = 0; i < pathLength(w, h); i++) {
      const c = pathCell(i, w, h);
      seen.add(`${c.side}:${c.line}`);
    }
    expect(seen.size).toBe(2 * w + 2 * h);
    expect(() => pathCell(-1, w, h)).toThrow();
    expect(() => pathCell(pathLength(w, h), w, h)).toThrow();
  });
});
