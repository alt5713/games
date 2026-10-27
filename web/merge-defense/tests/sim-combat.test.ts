import { describe, expect, it } from 'vitest';
import { LAYOUTS } from '../src/core/grid';
import { defaultMods } from '../src/core/mods';
import { GameSim, SUMMON_BASE, SUMMON_STEP, TICK_RATE } from '../src/core/sim';
import type { WaveDef } from '../src/core/waves';

const wave: WaveDef = { groups: [{ enemy: 'buzz', count: 8, interval: 0.8, delay: 0 }], hpMul: 1, bonus: 10 };
const mk = (gold = 1000, seed = 3) => new GameSim({ seed, layout: LAYOUTS.dawn, waves: [wave, wave], startGold: gold });
const run = (s: GameSim, sec: number) => {
  for (let i = 0; i < sec * TICK_RATE && !s.over; i++) s.step();
};

describe('summon', () => {
  it('costs escalating gold and fills empty slots', () => {
    const s = mk(100);
    expect(s.summonCost()).toBe(SUMMON_BASE);
    const u = s.summon();
    expect(u).not.toBeNull();
    expect(s.gold).toBe(100 - SUMMON_BASE);
    expect(s.summonCost()).toBe(SUMMON_BASE + SUMMON_STEP);
    expect(s.layout.slots.some((c) => c.col === u!.col && c.row === u!.row)).toBe(true);
  });

  it('fails without gold or space', () => {
    const s = mk(5);
    expect(s.summon()).toBeNull();
    const t = mk(1e9);
    for (let i = 0; i < t.layout.slots.length; i++) expect(t.summon()).not.toBeNull();
    expect(t.summon()).toBeNull();
    expect(t.emptySlots().length).toBe(0);
  });

  it('summon cost respects mods', () => {
    const mods = defaultMods();
    mods.summonCost = 0.5;
    const s = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [wave], startGold: 100, mods });
    expect(s.summonCost()).toBe(5);
  });

  it('same seed and inputs summon identical units', () => {
    const a = mk();
    const b = mk();
    for (let i = 0; i < 10; i++) {
      a.summon();
      b.summon();
    }
    expect(a.units.map((u) => [u.type, u.col, u.row])).toEqual(b.units.map((u) => [u.type, u.col, u.row]));
  });
});

describe('merge in sim', () => {
  it('merges matching units into the target slot', () => {
    const s = mk();
    const a = s.placeUnit('beat', 1, s.layout.slots[0]);
    const b = s.placeUnit('beat', 1, s.layout.slots[1]);
    const c = s.placeUnit('chord', 1, s.layout.slots[2]);
    expect(s.canMerge(a.id, c.id)).toBe(false);
    expect(s.merge(a.id, c.id)).toBeNull();
    const r = s.merge(a.id, b.id)!;
    expect(r.id).toBe(b.id);
    expect(r.tier).toBe(2);
    expect(s.units.length).toBe(2);
    expect(s.unitAt(s.layout.slots[0])).toBeUndefined();
    expect(s.stats.maxTier).toBe(2);
  });

  it('can chain merges to tier 7 and no further', () => {
    const s = mk();
    let a = s.placeUnit('echo', 6, s.layout.slots[0]);
    const b = s.placeUnit('echo', 6, s.layout.slots[1]);
    a = s.merge(a.id, b.id) ?? a;
    expect(s.units[0].tier).toBe(7);
    const c = s.placeUnit('echo', 7, s.layout.slots[2]);
    expect(s.merge(c.id, s.units[0].id)).toBeNull();
    expect(a).toBeDefined();
  });

  it('moves units only to empty slots', () => {
    const s = mk();
    const a = s.placeUnit('beat', 1, s.layout.slots[0]);
    s.placeUnit('beat', 1, s.layout.slots[1]);
    expect(s.moveUnit(a.id, s.layout.slots[1])).toBe(false);
    expect(s.moveUnit(a.id, s.layout.slots[5])).toBe(true);
    expect(s.moveUnit(a.id, { col: 0, row: 0 })).toBe(false); // path cell on dawn
  });
});

describe('combat', () => {
  it('units shoot projectiles and kill enemies for gold', () => {
    const s = mk(0);
    // Slot (1,0) is next to the dawn path entry.
    s.placeUnit('spark', 4, { col: 1, row: 0 });
    s.placeUnit('beat', 4, { col: 1, row: 2 });
    s.startWave();
    run(s, 30);
    expect(s.stats.kills).toBe(8);
    expect(s.stats.leaks).toBe(0);
    expect(s.gold).toBeGreaterThan(0);
    expect(s.phase).toBe('cardPick');
  });

  it('without units, everything leaks', () => {
    const s = mk(0);
    s.startWave();
    run(s, 60);
    expect(s.stats.kills).toBe(0);
    expect(s.lives).toBe(12);
  });

  it('chord splash hits groups; tempo slows', () => {
    const s = mk(0);
    s.placeUnit('tempo', 1, { col: 1, row: 0 });
    const e = s.spawnEnemy('buzz', 100, 1.0);
    run(s, 2);
    expect(e.slowUntil).toBeGreaterThan(0);
    expect(e.slowFactor).toBeLessThan(1);

    const t = mk(0);
    t.placeUnit('chord', 2, { col: 1, row: 0 });
    const e1 = t.spawnEnemy('buzz', 100, 1.0);
    const e2 = t.spawnEnemy('buzz', 100, 1.3);
    run(t, 1.5);
    expect(e1.hp).toBeLessThan(e1.maxHp);
    expect(e2.hp).toBeLessThan(e2.maxHp);
  });

  it('echo chains to nearby enemies', () => {
    const s = mk(0);
    s.placeUnit('echo', 3, { col: 1, row: 0 });
    const es = [0.5, 0.9, 1.3, 1.7].map((d) => s.spawnEnemy('thud', 100, d));
    run(s, 1.2);
    expect(es.filter((e) => e.hp < e.maxHp).length).toBeGreaterThanOrEqual(3);
  });

  it('combat is deterministic', () => {
    const play = () => {
      const s = mk(300, 11);
      for (let i = 0; i < 8; i++) s.summon();
      s.startWave();
      run(s, 25);
      return [s.stats.kills, s.stats.damage, s.gold, s.lives, s.tick];
    };
    expect(play()).toEqual(play());
  });
});
