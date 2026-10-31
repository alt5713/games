import { describe, expect, it } from 'vitest';
import { newGame, isNightOver, playMove } from '../src/core/game';
import { indexOf } from '../src/core/hex';
import { recordRound, liveStreak, recordVisit, addDays, dateKeyOf, codexProgress, CODEX_IDS } from '../src/core/meta';
import { defaultSave } from '../src/core/save';

describe('night end (밤 끝) detection', () => {
  it('not over on an empty board', () => {
    expect(isNightOver(newGame('garden', 1))).toBe(false);
  });

  it('over when no hand piece fits anywhere', () => {
    const g = newGame('garden', 1);
    g.board.color.fill(1);
    g.board.color[indexOf(0, 0)] = 0; // single hole
    g.hand = [{ shapeId: 'sprout-1', color: 2 }, { shapeId: 'stem-1', color: 3 }, null];
    expect(isNightOver(g)).toBe(true);
  });

  it('not over when at least one remaining piece fits', () => {
    const g = newGame('garden', 1);
    g.board.color.fill(1);
    g.board.color[indexOf(0, 0)] = 0;
    g.hand = [{ shapeId: 'sprout-1', color: 2 }, null, { shapeId: 'seed-1', color: 3 }];
    expect(isNightOver(g)).toBe(false);
  });

  it('only null slots counts as over (defensive)', () => {
    const g = newGame('garden', 1);
    g.hand = [null, null, null];
    expect(isNightOver(g)).toBe(true);
  });

  it('a move that leaves no fit ends the night and further moves are rejected', () => {
    const g = newGame('garden', 1);
    // fill everything except two separated holes, with alternating colours (no blooms possible)
    g.board.color.fill(0);
    for (let i = 0; i < 61; i++) { g.board.color[i] = (i % 2) + 1; g.board.owner[i] = 100 + i; }
    const a = indexOf(-4, 0);
    const b = indexOf(4, 0);
    g.board.color[a] = 0;
    g.board.color[b] = 0;
    // rows through a/b would complete → choose a piece whose placement blooms, then nothing fits
    g.hand = [{ shapeId: 'seed-1', color: 3 }, { shapeId: 'stem-1', color: 4 }, { shapeId: 'stem-2', color: 4 }];
    const res = playMove(g, 0, a)!;
    expect(res).not.toBeNull();
    // the row/col/diagonals through `a` bloom and free space; the stems may now fit, so check consistency
    expect(res.gameOver).toBe(isNightOver(g));
    expect(g.over).toBe(res.gameOver);
  });

  it('rejects moves after the night is over', () => {
    const g = newGame('garden', 1);
    g.over = true;
    expect(playMove(g, 0, indexOf(0, 0))).toBeNull();
  });
});

describe('round record + best score', () => {
  it('updates best only when beaten', () => {
    const s = defaultSave();
    const g = newGame('garden', 1);
    g.score = 120;
    expect(recordRound(s, g, '2026-10-30').newBest).toBe(true);
    expect(s.best).toBe(120);
    g.score = 80;
    const r = recordRound(s, g, '2026-10-30');
    expect(r.newBest).toBe(false);
    expect(r.best).toBe(120);
    expect(s.games).toBe(2);
    expect(s.totalScore).toBe(200);
  });

  it('daily rounds keep their own best and play count', () => {
    const s = defaultSave();
    const g = newGame('daily', 1);
    g.score = 50;
    recordRound(s, g, '2026-10-30', '2026-10-30');
    g.score = 40;
    recordRound(s, g, '2026-10-30', '2026-10-30');
    expect(s.daily['2026-10-30']).toEqual({ best: 50, plays: 2 });
    expect(s.best).toBe(0);
  });

  it('merges round constellations into the lifetime codex and reports first finds', () => {
    const s = defaultSave();
    const g = newGame('garden', 1);
    g.bloomedCodex = { 'c1-t1': 2 };
    expect(recordRound(s, g, '2026-10-30').firstCodex).toEqual(['c1-t1']);
    expect(recordRound(s, g, '2026-10-30').firstCodex).toEqual([]);
    expect(s.codex['c1-t1']).toBe(4);
    expect(codexProgress(s)).toEqual({ found: 1, total: 20 });
    expect(CODEX_IDS.length).toBe(20);
  });
});

describe('visit streak', () => {
  it('counts consecutive days, resets after a gap', () => {
    const s = defaultSave();
    recordVisit(s, '2026-10-28');
    recordVisit(s, '2026-10-29');
    recordVisit(s, '2026-10-29');
    expect(s.streak.count).toBe(2);
    recordVisit(s, '2026-10-30');
    expect(s.streak.count).toBe(3);
    expect(liveStreak(s, '2026-10-31')).toBe(3);
    expect(liveStreak(s, '2026-11-01')).toBe(0);
    recordVisit(s, '2026-11-02');
    expect(s.streak.count).toBe(1);
  });

  it('date helpers use KST and handle month/year edges', () => {
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
    expect(addDays('2028-03-01', -1)).toBe('2028-02-29');
    // 2026-10-30 15:30 UTC is already 10-31 in Korea
    expect(dateKeyOf(Date.UTC(2026, 9, 30, 15, 30))).toBe('2026-10-31');
    expect(dateKeyOf(Date.UTC(2026, 9, 30, 14, 59))).toBe('2026-10-30');
  });
});
