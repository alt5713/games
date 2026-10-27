import { describe, expect, it } from 'vitest';
import { CHAPTERS } from '../src/core/chapters';
import { cellKey } from '../src/core/grid';
import { Rng } from '../src/core/rng';
import { GameSim } from '../src/core/sim';
import { MAX_TIER } from '../src/core/units';

/** Random-input fuzz: whatever the player does, core invariants must hold. */
function fuzz(seed: number, chapter = 0, steps = 20_000) {
  const ch = CHAPTERS[chapter];
  const sim = new GameSim({ seed, layout: ch.layout, waves: ch.waves, startGold: 500, startLives: ch.startLives });
  const r = new Rng(seed * 31 + 7);
  const slots = new Set(sim.layout.slots.map(cellKey));
  for (let i = 0; i < steps && !sim.over; i++) {
    const roll = r.next();
    if (roll < 0.02) sim.summon();
    else if (roll < 0.04 && sim.units.length >= 2) sim.merge(r.pick(sim.units).id, r.pick(sim.units).id);
    else if (roll < 0.05 && sim.units.length > 0) sim.moveUnit(r.pick(sim.units).id, { col: r.int(-1, 7), row: r.int(-1, 9) });
    else if (roll < 0.06) sim.startWave();
    else if (roll < 0.07 && sim.phase === 'cardPick') sim.chooseCard(r.pick(sim.offers));
    else if (roll < 0.075) sim.doubleWaveBonus();
    else if (roll < 0.08) sim.rerollCards();
    sim.step();
    sim.drainEvents();
    // invariants (plain checks: expect() per tick is too slow for 20k ticks)
    const fail = (msg: string) => {
      throw new Error(`tick ${sim.tick}: ${msg}`);
    };
    if (sim.gold < 0) fail('negative gold');
    if (sim.lives < 0 || sim.lives > sim.maxLives) fail('lives out of range');
    const keys = sim.units.map((u) => cellKey(u));
    if (new Set(keys).size !== keys.length) fail('two units share a slot');
    for (const u of sim.units) {
      if (!slots.has(cellKey(u))) fail('unit off a slot');
      if (u.tier < 1 || u.tier > MAX_TIER) fail('tier out of range');
    }
    for (const e of sim.enemies) if (!Number.isFinite(e.hp + e.x + e.y)) fail('non-finite enemy');
    if (sim.doubleBonusUses > 3) fail('double bonus over cap');
  }
  expect(sim.tick).toBeGreaterThan(0);
  return sim;
}

describe('simulation invariants under random input', () => {
  for (const seed of [1, 2, 3]) {
    it(`seed ${seed}: gold/lives/slots/tiers stay valid`, () => {
      fuzz(seed, seed % CHAPTERS.length);
    });
  }

  it('no action is accepted after the run is over', () => {
    const ch = CHAPTERS[0];
    const sim = new GameSim({ seed: 9, layout: ch.layout, waves: ch.waves, startGold: 100, startLives: 1 });
    sim.startWave();
    while (!sim.over) sim.step();
    expect(sim.phase).toBe('lost');
    expect(sim.summon()).toBeNull();
    expect(sim.startWave()).toBe(false);
    const before = sim.tick;
    sim.step();
    expect(sim.tick).toBe(before);
  });
});
