import { describe, expect, it } from 'vitest';
import { Board } from '../../src/core/board';
import { placeDevices } from '../../src/core/buildLevels';
import { noFireMask } from '../../src/core/conveyor';
import { GameEngine } from '../../src/core/engine';
import { validateLevel, type LevelData } from '../../src/core/level';
import { solve } from '../../src/core/solver';
import { getTrack, stepNotes, TRACKS } from '../../src/core/tracks';
import { WORLDS, worldOf } from '../../src/core/worlds';
import { LEVEL_PLAN, WORLD2_PLAN } from '../../src/data/levelPlan';
import levelsJson from '../../src/data/levels.json';
import { lvl } from './helpers';

const levels = levelsJson as LevelData[];

describe('amp block (2 hits)', () => {
  it('needs two hits; counts track hits, not blocks', () => {
    const b = Board.fromGrid(['01', '..'], [0]);
    expect(b.remaining).toBe(3);
    expect(b.countOf(0)).toBe(2);
    expect(b.hit(0, 0)).toEqual({ color: 0, destroyed: false });
    expect(b.get(0, 0)).toBe(0);
    expect(b.hit(0, 0)).toEqual({ color: 0, destroyed: true });
    expect(b.get(0, 0)).toBe(-1);
    expect(b.remaining).toBe(1);
    expect(() => Board.fromGrid(['0.'], [1])).toThrow();
  });

  it('engine: robot spends 2 ammo on an amp block and the level balances ammo == hp', () => {
    const level = lvl(['0...', '....', '....', '....'], [[{ c: 0, a: 2 }]], { amps: [0] });
    expect(validateLevel(level)).toEqual([]);
    expect(validateLevel({ ...level, lanes: [[{ c: 0, a: 1 }]] }).join()).toMatch(/ammo 1 != blocks 2/);
    const e = new GameEngine(level);
    e.launchFromLane(0);
    const shots: boolean[] = [];
    for (let i = 0; i < 40 && e.status === 'playing'; i++) {
      e.tick();
      for (const ev of e.drainEvents()) if (ev.type === 'shot') shots.push(ev.destroyed);
    }
    expect(shots).toEqual([false, true]);
    expect(e.status).toBe('won');
  });
});

describe('soundproof tunnel', () => {
  it('robots cannot fire from tunnel cells', () => {
    // 4x4, 블록 하나 (0,3): 아래 면 0번 칸에서 보임. 터널이 아래 면 전체를 덮으면 왼쪽 면에서 쏴야 한다
    const level = lvl(['....', '....', '....', '0...'], [[{ c: 0, a: 1 }]], { tunnels: [[0, 4]] });
    expect(validateLevel(level)).toEqual([]);
    const e = new GameEngine(level);
    e.launchFromLane(0);
    let shotAt = -1;
    for (let i = 0; i < 40 && e.status === 'playing'; i++) {
      const pos = e.belt[0]?.pos ?? -1;
      e.tick();
      if (e.drainEvents().some((ev) => ev.type === 'shot')) shotAt = pos;
    }
    expect(e.status).toBe('won');
    expect(shotAt).toBeGreaterThanOrEqual(4); // 터널(0~3)을 지난 뒤 왼쪽 면(12~15)에서
    expect(noFireMask(16, [[14, 4]]).filter(Boolean)).toHaveLength(4); // 경로 끝을 넘어가면 처음으로 이어짐
    expect(validateLevel({ ...level, tunnels: [[0, 99]] }).length).toBeGreaterThan(0);
  });
});

describe('device placement', () => {
  it('maps colours / every-n and side fractions to cells and path ranges', () => {
    const grid = ['9.9.', '....', '..1.', '....'];
    const d = placeDevices(grid, { ampColor: '9', tunnels: [{ side: 'top', from: 0, to: 0.5 }] });
    expect(d.amps).toEqual([0, 2]);
    expect(d.tunnels).toEqual([[8, 2]]); // top 면은 4+4=8 부터
    expect(placeDevices(grid, { ampEvery: 2 }).amps).toEqual([2]);
  });
});

describe('world 2 content', () => {
  const w2 = levels.slice(40);

  it('worlds match the level plans', () => {
    expect(WORLDS.map((w) => w.count)).toEqual([LEVEL_PLAN.length, WORLD2_PLAN.length]);
    expect(worldOf(39).id).toBe(1);
    expect(worldOf(40).id).toBe(2);
    expect(WORLDS[1].first + WORLDS[1].count).toBe(levels.length);
  });

  it('has 10 valid, solvable levels using both new devices and the 3 new tracks', () => {
    expect(w2).toHaveLength(10);
    for (const l of w2) {
      expect(validateLevel(l), l.id).toEqual([]);
      expect(solve(l).won, l.id).toBe(true);
    }
    expect(w2.filter((l) => l.amps?.length).length).toBeGreaterThanOrEqual(5);
    expect(w2.filter((l) => l.tunnels?.length).length).toBeGreaterThanOrEqual(5);
    expect(new Set(w2.map((l) => l.track))).toEqual(new Set(['gear-groove', 'night-shift', 'spark-line']));
    expect(levels.slice(0, 40).every((l) => !l.amps && !l.tunnels && !l.track)).toBe(true);
  });

  it('introduces one device at a time (41 amps only, 42 tunnels only)', () => {
    expect(w2[0].amps?.length).toBeGreaterThan(0);
    expect(w2[0].tunnels).toBeUndefined();
    expect(w2[1].tunnels?.length).toBeGreaterThan(0);
    expect(w2[1].amps).toBeUndefined();
  });
});

describe('procedural tracks', () => {
  it('are well-formed 16-step patterns with distinct tempos and a downbeat kick', () => {
    expect(TRACKS).toHaveLength(4);
    expect(new Set(TRACKS.map((t) => t.bpm)).size).toBe(4);
    for (const t of TRACKS) {
      for (const p of [t.kick, t.snare, t.hat]) expect(p).toMatch(/^[xo.]{16}$/);
      expect(t.bass).toHaveLength(16);
      expect(t.lead.length === 0 || t.lead.length === 16).toBe(true);
      expect(t.bpm).toBeGreaterThanOrEqual(90);
      expect(t.bpm).toBeLessThanOrEqual(140);
      expect(stepNotes(t, 0).kick).toBe(2);
      expect(t.progression.length).toBeGreaterThan(0);
    }
    // 서로 다른 곡: 드럼/베이스 패턴이 겹치지 않음
    const sig = TRACKS.map((t) => t.kick + t.snare + t.hat + JSON.stringify(t.bass));
    expect(new Set(sig).size).toBe(TRACKS.length);
  });

  it('steps walk bars through the progression and unknown ids fall back', () => {
    const t = getTrack('night-shift');
    expect(stepNotes(t, 16).root).toBe(t.progression[1]);
    expect(stepNotes(t, 16 * t.progression.length).root).toBe(t.progression[0]);
    expect(getTrack('nope').id).toBe('studio');
  });
});
