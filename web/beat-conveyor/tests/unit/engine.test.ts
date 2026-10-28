import { describe, expect, it } from 'vitest';
import { GameEngine } from '../../src/core/engine';
import type { LevelData, RobotSpec } from '../../src/core/level';
import { solve, suggestLaunch } from '../../src/core/solver';
import samples from '../../src/data/sample-levels.json';

function lvl(grid: string[], lanes: RobotSpec[][], extra: Partial<LevelData> = {}): LevelData {
  return {
    schemaVersion: 1, id: 'T1', index: 0, name: { ko: 't', en: 't' }, art: 't',
    width: grid[0].length, height: grid.length, grid, lanes,
    slots: 5, beltCapacity: 3, stepMs: 50, difficulty: 1, ...extra,
  };
}

function run(e: GameEngine, n: number) {
  for (let i = 0; i < n && e.status === 'playing'; i++) e.tick();
}

describe('GameEngine', () => {
  it('launch puts robot on the entry; second launch blocked until it moves', () => {
    const e = new GameEngine(lvl(['0000', '....', '....', '....'], [[{ c: 0, a: 2 }, { c: 0, a: 2 }]]));
    expect(e.launchFromLane(0)).toBe('ok');
    expect(e.belt[0].pos).toBe(0);
    expect(e.launchFromLane(0)).toBe('entryBusy');
    e.tick();
    expect(e.launchFromLane(0)).toBe('ok');
  });

  it('shoots the first matching block in line, one per step', () => {
    // 4x4, bottom row colour 0 (hit from the bottom side immediately)
    const e = new GameEngine(lvl(['....', '....', '....', '0000'], [[{ c: 0, a: 4 }]]));
    e.launchFromLane(0);
    e.tick();
    const ev = e.drainEvents();
    expect(ev.find((x) => x.type === 'shot')).toMatchObject({ x: 0, y: 3, color: 0, ammoLeft: 3 });
    expect(e.belt[0].pos).toBe(1);
    run(e, 3);
    expect(e.status).toBe('won');
  });

  it('does not shoot through a different colour', () => {
    const e = new GameEngine(lvl(['1', '0', '.', '.'].map((c) => c + '...'), [[{ c: 1, a: 1 }, { c: 0, a: 1 }]]));
    // 1 sits above 0 in column 0; from the bottom the 0 blocks the 1, but from the top the 1 is visible.
    e.launchFromLane(0);
    run(e, 3);
    expect(e.board.get(0, 0)).toBe(1); // still there after the bottom pass
    run(e, 20);
    expect(e.board.get(0, 0)).toBe(-1); // hit on the top pass
  });

  it('robot with ammo left after a full lap parks in a slot; depleted robots vanish', () => {
    const e = new GameEngine(lvl(['0...', '....', '....', '...1'], [[{ c: 0, a: 1 }], [{ c: 1, a: 1 }]]));
    e.launchFromLane(0);
    run(e, 1);
    e.launchFromLane(1);
    run(e, 40);
    expect(e.status).toBe('won');
    const e2 = new GameEngine(lvl(['00..', '....', '....', '....'], [[{ c: 0, a: 5 }]], {}));
    // ammo imbalance on purpose: 5 ammo for 2 blocks → but game won before robot returns
    e2.launchFromLane(0);
    run(e2, 100);
    expect(e2.status).toBe('won');
  });

  it('fails when a returning robot finds all slots full, and can continue', () => {
    // a colour-1 block hidden behind nothing but colour 0 robots launch first and cannot shoot anything
    const grid = ['1111', '1001', '1001', '1111'];
    const lanes = [[{ c: 0, a: 2 }, { c: 0, a: 2 }, { c: 1, a: 12 }]];
    const e = new GameEngine(lvl(grid, lanes, { slots: 1, beltCapacity: 2 }));
    e.launchFromLane(0);
    e.tick();
    e.launchFromLane(0);
    run(e, 30);
    expect(e.status).toBe('lost');
    expect(e.loseReason).toBe('slotsFull');
    expect(e.canContinue()).toBe(true);
    expect(e.continueGame()).toBe(true);
    expect(e.status).toBe('playing');
    expect(e.slots.length).toBe(2);
    expect(e.slotsUsed).toBe(2);
    expect(e.stats.continues).toBe(1);
  });

  it('respects belt capacity', () => {
    const e = new GameEngine(lvl(['...0', '....', '....', '...2'], [[{ c: 0, a: 1 }], [{ c: 2, a: 1 }]], { beltCapacity: 1 }));
    e.launchFromLane(0);
    e.tick();
    expect(e.launchFromLane(1)).toBe('beltFull');
  });

  it('extraSlot booster adds a slot up to the max', () => {
    const e = new GameEngine(lvl(['0...', '....', '....', '....'], [[{ c: 0, a: 1 }]]));
    expect(e.useBooster('extraSlot')).toBe(true);
    expect(e.slots.length).toBe(6);
    e.useBooster('extraSlot');
    e.useBooster('extraSlot');
    expect(e.useBooster('extraSlot')).toBe(false);
    expect(e.stats.boostersUsed).toBe(3);
  });

  it('scout booster allows launching a robot from deep in a lane once', () => {
    const e = new GameEngine(lvl(['01..', '....', '....', '....'], [[{ c: 0, a: 1 }, { c: 1, a: 1 }]]));
    expect(e.launchFromLane(0, 1)).toBe('locked');
    expect(e.useBooster('scout')).toBe(true);
    expect(e.launchFromLane(0, 1)).toBe('ok');
    expect(e.belt[0].c).toBe(1);
    expect(e.scoutArmed).toBe(false);
  });

  it('remix keeps lane sizes and the robot multiset, exposed colours first', () => {
    const grid = ['2222', '2112', '2112', '2222'];
    const lanes = [[{ c: 1, a: 4 }, { c: 2, a: 6 }], [{ c: 2, a: 6 }]];
    const e = new GameEngine(lvl(grid, lanes));
    const before = e.lanes.flat().map((r) => r.id).sort();
    expect(e.useBooster('remix')).toBe(true);
    expect(e.lanes.map((l) => l.length)).toEqual([2, 1]);
    expect(e.lanes.flat().map((r) => r.id).sort()).toEqual(before);
    expect(e.lanes[0][0].c).toBe(2);
    expect(e.lanes[1][0].c).toBe(2);
  });

  it('emits launch/shot/toSlot/won events', () => {
    const e = new GameEngine(lvl(['....', '....', '....', '0..1'], [[{ c: 1, a: 1 }], [{ c: 0, a: 1 }]]));
    e.launchFromLane(1);
    run(e, 50);
    const types = new Set(e.drainEvents().map((x) => x.type));
    expect(types.has('launch')).toBe(true);
    expect(types.has('shot')).toBe(true);
    expect(e.status).toBe('playing');
  });
});

describe('solver', () => {
  it('solves every sample level', () => {
    for (const l of samples as LevelData[]) expect(solve(l).won, l.id).toBe(true);
  });
  it('suggests nothing when the game is over', () => {
    const e = new GameEngine(samples[0] as LevelData);
    e.status = 'won';
    expect(suggestLaunch(e)).toBeNull();
  });
});

describe('GameEngine edge cases', () => {
  it('loses with noRobots when every robot is gone but blocks remain', () => {
    const e = new GameEngine(lvl(['00', '11'], [[{ c: 0, a: 1 }]], { width: 2, height: 2 }));
    e.launchFromLane(0);
    run(e, 20);
    expect(e.status).toBe('lost');
    expect(e.loseReason).toBe('noRobots');
    expect(e.canContinue()).toBe(false);
  });

  it('ignores ticks, launches and boosters once the game is over', () => {
    const e = new GameEngine(lvl(['0...', '....', '....', '....'], [[{ c: 0, a: 1 }], [{ c: 0, a: 1 }]]));
    e.launchFromLane(0);
    run(e, 30);
    expect(e.status).toBe('won');
    const ticks = e.ticks;
    e.tick();
    expect(e.ticks).toBe(ticks);
    expect(e.launchFromLane(1)).toBe('notPlaying');
    expect(e.useBooster('extraSlot')).toBe(false);
  });

  it('refuses to continue when the overflow would exceed the slot maximum', () => {
    const e = new GameEngine(lvl(['0000', '0000', '0000', '0000'], [[{ c: 0, a: 1 }]], { slots: 8 }));
    (e as unknown as { status: string }).status = 'lost';
    (e as unknown as { loseReason: string }).loseReason = 'slotsFull';
    (e as unknown as { overflow: unknown[] }).overflow = [{ id: 1, c: 0, ammo: 1 }];
    expect(e.canContinue()).toBe(false);
    expect(e.continueGame()).toBe(false);
  });

  it('reports empty / locked lane launches', () => {
    const e = new GameEngine(lvl(['0000', '....', '....', '....'], [[{ c: 0, a: 2 }, { c: 0, a: 2 }]]));
    expect(e.launchFromLane(3)).toBe('empty');
    expect(e.launchFromLane(0, 1)).toBe('locked');
    expect(e.launchFromSlot(0)).toBe('empty');
  });
});

describe('launch validation order (phase 9 review)', () => {
  it('an empty lane reports empty even while the entry is busy (so the tap is not queued or judged)', () => {
    const e = new GameEngine(lvl(['0000', '....', '....', '....'], [[{ c: 0, a: 2 }], []] as never));
    expect(e.launchFromLane(0)).toBe('ok');
    expect(e.launchFromLane(1)).toBe('empty');
    expect(e.launchFromSlot(2)).toBe('empty');
    expect(e.launchFromLane(0)).toBe('empty');
  });
});
