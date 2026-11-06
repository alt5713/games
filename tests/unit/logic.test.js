import { describe, it, expect } from 'vitest';
import { L, fakeStorage, brokenStorage } from './helpers.js';

describe('localDateString', () => {
  it('uses the local date with zero padding', () => {
    expect(L.localDateString(new Date(2026, 0, 5, 23, 59))).toBe('2026-01-05');
    expect(L.localDateString(new Date(2026, 0, 6, 0, 0))).toBe('2026-01-06');
    expect(L.localDateString(new Date(2026, 10, 30, 12, 0))).toBe('2026-11-30');
  });
  it('does not use UTC (01:00 local stays on the local day)', () => {
    expect(L.localDateString(new Date(2026, 0, 5, 1, 0))).toBe('2026-01-05');
  });
});

describe('save / load', () => {
  it('returns defaults for empty, corrupt or throwing storage', () => {
    expect(L.loadSave(fakeStorage()).best).toBe(0);
    expect(L.loadSave(fakeStorage({ tinydash_save_v1: '{not json' })).best).toBe(0);
    expect(L.loadSave(brokenStorage).best).toBe(0);
    expect(L.loadSave(null).best).toBe(0);
  });
  it('sanitizes tampered fields instead of trusting them', () => {
    const st = fakeStorage({ tinydash_save_v1: JSON.stringify({ v: 1, best: 'abc', lifetimeLanes: -5, streak: null, unlocked: 'x', daily: 7 }) });
    const s = L.loadSave(st);
    expect(s.best).toBe(0);
    expect(s.lifetimeLanes).toBe(0);
    expect(s.streak).toBeUndefined(); // unknown fields are dropped
    expect(s.unlocked).toEqual([]);
    expect(s.daily).toBeNull();
    expect(() => L.applyRun(s, { lanes: 500, total: 500 }, '2026-10-28')).not.toThrow();
  });
  it('migrates the legacy best score', () => {
    expect(L.loadSave(fakeStorage({ tinydash_highscore: '42' })).best).toBe(42);
  });
  it('round-trips and also writes the legacy key', () => {
    const st = fakeStorage();
    const s = L.defaultSave(); s.best = 17; s.lifetimeLanes = 99;
    expect(L.writeSave(st, s)).toBe(true);
    expect(L.loadSave(st).lifetimeLanes).toBe(99);
    expect(st.getItem('tinydash_highscore')).toBe('17');
  });
  it('never throws on a broken storage', () => {
    expect(L.writeSave(brokenStorage, L.defaultSave())).toBe(false);
    expect(L.safeGet(brokenStorage, 'x', 'fb')).toBe('fb');
    expect(L.safeSet(brokenStorage, 'x', '1')).toBe(false);
  });
});

describe('daily goal', () => {
  it('is deterministic per date and comes from the pool', () => {
    expect(L.dailyGoalFor('2026-10-28')).toBe(L.dailyGoalFor('2026-10-28'));
    expect(L.GOAL_POOL).toContain(L.dailyGoalFor('2026-10-29'));
  });
  it('completes once per day and resets on a new day', () => {
    const date = '2026-10-28';
    const goal = L.dailyGoalFor(date);
    let save = L.defaultSave();
    const big = { lanes: 200, total: 200 };
    let r = L.applyRun(save, big, date);
    // dayRuns goals need several runs; play up to target runs
    for (let i = 1; i < goal.target && !r.save.daily.done; i++) r = L.applyRun(r.save, big, date);
    expect(r.save.daily.done).toBe(true);
    expect(r.save.goalsDone).toBe(1);
    const again = L.applyRun(r.save, big, date);
    expect(again.save.goalsDone).toBe(1);
    expect(again.events.goalDone).toBe(false);
    const next = L.applyRun(again.save, { lanes: 1, total: 1 }, '2026-10-29');
    expect(next.save.daily.date).toBe('2026-10-29');
    expect(next.save.daily.lanes).toBe(1);
  });
  it('runLanes goal uses the best single run, not the sum', () => {
    const daily = { date: 'x', goalId: 'run20', lanes: 100, runs: 9, bestRun: 19, done: false };
    expect(L.goalProgress(daily).done).toBe(false);
    expect(L.goalProgress({ ...daily, bestRun: 20 }).done).toBe(true);
  });
});

describe('best score', () => {
  it('flags a new best only when strictly higher', () => {
    const s = L.defaultSave(); s.best = 10;
    expect(L.applyRun(s, { lanes: 10, total: 10 }, 'd').events.newBest).toBe(false);
    expect(L.applyRun(s, { lanes: 8, total: 11 }, 'd').events.newBest).toBe(true);
  });
  it('lifetime lanes exclude stage bonus', () => {
    const r = L.applyRun(L.defaultSave(), { lanes: 50, total: 60 }, 'd');
    expect(r.save.lifetimeLanes).toBe(50);
    expect(r.save.best).toBe(60);
  });
});

describe('skins (earned by play only)', () => {
  const base = () => L.defaultSave();
  it('starts with only the default skin', () => {
    expect(L.unlockedIds(base())).toEqual(['none']);
  });
  it('unlock thresholds: best 30, lifetime 300, goals 3', () => {
    expect(L.unlockedIds({ ...base(), best: 29 })).not.toContain('gold');
    expect(L.unlockedIds({ ...base(), best: 30 })).toContain('gold');
    expect(L.unlockedIds({ ...base(), lifetimeLanes: 299 })).not.toContain('night');
    expect(L.unlockedIds({ ...base(), lifetimeLanes: 300 })).toContain('night');
    expect(L.unlockedIds({ ...base(), goalsDone: 2 })).not.toContain('crown');
    expect(L.unlockedIds({ ...base(), goalsDone: 3 })).toContain('crown');
  });
  it('reports newly unlocked skins after a run', () => {
    const s = base(); s.best = 25;
    expect(L.applyRun(s, { lanes: 30, total: 30 }, 'd').events.unlocked).toEqual(['gold']);
  });
  it('nextSkinProgress returns the closest locked skin, null when all unlocked', () => {
    const p = L.nextSkinProgress({ ...base(), best: 15 });
    expect(p).toMatchObject({ id: 'gold', have: 15, need: 30 });
    expect(L.nextSkinProgress({ ...base(), best: 30, lifetimeLanes: 300, goalsDone: 3 })).toBeNull();
  });
  it('characters are not locked (all 5 stay free)', () => {
    expect(L.SKINS.map(s => s.id)).not.toContain('duckling');
  });
});

describe('movement rules (B2)', () => {
  it('blocks going more than BACK_LIMIT behind the furthest lane', () => {
    expect(L.canMoveTo(0, -3, 0, true, false)).toBe(true);
    expect(L.canMoveTo(0, -4, 0, true, false)).toBe(false);
    expect(L.canMoveTo(0, 7, 10, true, false)).toBe(true);
    expect(L.canMoveTo(0, 6, 10, true, false)).toBe(false);
  });
  it('blocks lanes that do not exist, edges and trees', () => {
    expect(L.canMoveTo(0, 1, 0, false, false)).toBe(false);
    expect(L.canMoveTo(8, 1, 0, true, false)).toBe(false);
    expect(L.canMoveTo(-8, 1, 0, true, false)).toBe(false);
    expect(L.canMoveTo(0, 1, 0, true, true)).toBe(false);
  });
});

describe('lane generation and difficulty (balance-check §5)', () => {
  it('transition table matches tuning', () => {
    expect(L.pickLaneType('grass', 0.39)).toBe('road');
    expect(L.pickLaneType('grass', 0.69)).toBe('water');
    expect(L.pickLaneType('grass', 0.84)).toBe('railway');
    expect(L.pickLaneType('grass', 0.86)).toBe('grass');
    expect(L.pickLaneType('water', 0.34)).toBe('water');
    expect(L.pickLaneType('water', 0.36)).toBe('grass');
    expect(L.pickLaneType('railway', 0.0)).toBe('grass');
    expect(L.pickLaneType('road', 0.49)).toBe('road');
    expect(L.pickLaneType('road', 0.74)).toBe('grass');
    expect(L.pickLaneType('road', 0.99)).toBe('water');
  });
  it('river chains are shorter than v1.0 (0.45 → 0.35)', () => {
    let rng = 1; const rand = () => (rng = (rng * 16807) % 2147483647) / 2147483647;
    let water = 0, prev = 'grass'; const N = 200000;
    for (let i = 0; i < N; i++) { prev = L.pickLaneType(prev, rand()); if (prev === 'water') water++; }
    // stationary share computed in 02-balance-check.md: 28.3% after tuning (31.8% before)
    expect(water / N).toBeGreaterThan(0.27);
    expect(water / N).toBeLessThan(0.295);
  });
  it('speed multiplier rises 10% per loop and is capped at 1.6', () => {
    expect(L.speedMultiplier(0)).toBe(1);
    expect(L.speedMultiplier(1)).toBeCloseTo(1.1);
    expect(L.speedMultiplier(6)).toBeCloseTo(1.6);
    expect(L.speedMultiplier(20)).toBeCloseTo(1.6);
  });
  it('fastest car never outruns the jump limit (5.88 cells/s)', () => {
    expect(3.2 * L.speedMultiplier(99)).toBeLessThan(1 / 0.17);
  });
  it('hurricane is slower than the jump limit so it can be escaped', () => {
    expect(L.TUNING.HURRICANE_SPEED).toBeLessThan(1 / 0.17);
  });
});

describe('touch gestures', () => {
  it('classifies taps and swipes (30 px threshold, 300 ms tap)', () => {
    expect(L.classifyGesture(0, 0, 100, false)).toBe('tap');
    expect(L.classifyGesture(30, 0, 100, false)).toBe('tap');
    expect(L.classifyGesture(31, 0, 100, false)).toBe('right');
    expect(L.classifyGesture(0, -31, 100, false)).toBe('up');
    expect(L.classifyGesture(0, 31, 100, false)).toBe('down');
    expect(L.classifyGesture(-31, 5, 100, false)).toBe('left');
    expect(L.classifyGesture(5, 5, 400, false)).toBe('none');
    expect(L.classifyGesture(0, -80, 100, true)).toBe('none');
  });
});

describe('juice helpers', () => {
  it('stepParticle: life decreases, never below ground, dies at 0', () => {
    const p = { x: 0, y: 0.5, z: 0, vx: 1, vy: -20, vz: 0, life: 0.1, dead: false };
    const n = L.stepParticle(p, 0.05);
    expect(n.life).toBeCloseTo(0.05);
    expect(n.y).toBeGreaterThanOrEqual(0);
    expect(L.stepParticle(n, 0.06).dead).toBe(true);
    expect(p.life).toBe(0.1); // input not mutated
  });
  it('shake decays to exactly 0', () => {
    let s = 0.28;
    for (let i = 0; i < 60; i++) s = L.decayShake(s, 1 / 60);
    expect(s).toBe(0);
    expect(L.shakeOffset(0, 1.23)).toEqual({ x: 0, z: 0 });
  });
  it('shake is smooth (no per-frame random jitter): neighbouring frames are close', () => {
    const a = L.shakeOffset(0.28, 1.0), b = L.shakeOffset(0.28, 1.0 + 1 / 60);
    expect(L.shakeOffset(0.28, 1.0)).toEqual(a); // deterministic
    expect(Math.abs(a.x - b.x)).toBeLessThan(0.3);
    expect(Math.abs(a.x)).toBeLessThanOrEqual(0.28);
  });
});
