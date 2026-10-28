import { describe, expect, it } from 'vitest';
import { CARD_BY_ID } from '../src/core/cards';
import { CHAPTERS } from '../src/core/chapters';
import { ENEMIES } from '../src/core/enemies';
import { LAYOUTS } from '../src/core/grid';
import { HIGH_TIER } from '../src/core/mods';
import { GameSim, TICK_RATE } from '../src/core/sim';
import { computeDamage } from '../src/core/units';
import type { WaveDef } from '../src/core/waves';

const one = (enemy: keyof typeof ENEMIES, count = 1): WaveDef[] => [{ hpMul: 1, bonus: 10, groups: [{ enemy, count, interval: 0.5, delay: 0 }] }];

describe('chapter 4: aurora rooftop', () => {
  const ch = CHAPTERS[3];

  it('has 10 waves, its own layout and a single new boss at the end', () => {
    expect(ch.id).toBe('aurora');
    expect(ch.waves.length).toBe(10);
    expect(ch.layout).toBe(LAYOUTS.aurora);
    const bosses = ch.waves.flatMap((w) => w.groups.filter((g) => ENEMIES[g.enemy].boss).map((g) => g.enemy));
    expect(bosses).toEqual(['bossHowl']);
  });

  it('introduces both new monsters', () => {
    const used = new Set(ch.waves.flatMap((w) => w.groups.map((g) => g.enemy)));
    expect(used.has('clang')).toBe(true);
    expect(used.has('hiss')).toBe(true);
  });

  it('the hooked path leaves an enclosed pocket of slots', () => {
    const slots = new Set(LAYOUTS.aurora.slots.map((s) => `${s.col},${s.row}`));
    for (const c of ['1,0', '2,0', '1,1', '2,1', '1,2', '2,2']) expect(slots.has(c)).toBe(true);
    expect(LAYOUTS.aurora.slots.length).toBe(40);
  });
});

describe('new noise monsters', () => {
  it('clang is armored: low tiers barely scratch it, pierce cuts through', () => {
    const armor = ENEMIES.clang.armor;
    const plain = computeDamage({ raw: 8, armor, pierce: 0, crit: false, critMult: 2, shield: 0, bossMul: 1 });
    const pierced = computeDamage({ raw: 8, armor, pierce: armor, crit: false, critMult: 2, shield: 0, bossMul: 1 });
    expect(plain).toBeLessThan(3);
    expect(pierced).toBe(8);
  });

  it('hiss splits into two screechies when defeated', () => {
    const s = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: one('hiss') });
    s.startWave();
    s.step();
    const h = s.enemies[0];
    expect(h.def).toBe('hiss');
    s.spawnEnemy('buzz', 1, 0); // keep the wave open
    s.placeUnit('spark', 7, { col: 1, row: 0 });
    for (let i = 0; i < TICK_RATE * 2 && h.alive; i++) s.step();
    expect(h.alive).toBe(false);
    const ev = s.drainEvents();
    const kills = ev.filter((e) => e.type === 'kill').length;
    const spawnedScreech = s.enemies.filter((e) => e.def === 'screech').length + (kills - 1);
    expect(spawnedScreech).toBeGreaterThanOrEqual(2);
  });

  it('howl tyrant hastes every enemy on the board, but not itself', () => {
    const s = new GameSim({ seed: 1, layout: LAYOUTS.aurora, waves: one('buzz', 1) });
    s.startWave();
    const boss = s.spawnEnemy('bossHowl', 1, 0);
    const minion = s.spawnEnemy('buzz', 100, 0);
    const ab = ENEMIES.bossHowl.ability!;
    if (ab.kind !== 'haste') throw new Error('expected haste');
    for (let i = 0; i < Math.ceil(ab.every * TICK_RATE) + 1; i++) s.step();
    expect(s.drainEvents().some((e) => e.type === 'bossAbility')).toBe(true);
    const d0 = minion.dist;
    const b0 = boss.dist;
    for (let i = 0; i < TICK_RATE / 2; i++) s.step();
    expect(minion.dist - d0).toBeCloseTo(ENEMIES.buzz.speed * ab.factor * 0.5, 1);
    expect(boss.dist - b0).toBeCloseTo(ENEMIES.bossHowl.speed * 0.5, 1);
  });
});

describe('new upgrade cards', () => {
  const sim = () => new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: one('buzz', 3) });

  it('headliner boosts only tier 4+ units', () => {
    const s = sim();
    const low = s.placeUnit('beat', HIGH_TIER - 1, s.layout.slots[0]);
    const high = s.placeUnit('beat', HIGH_TIER, s.layout.slots[1]);
    const [l0, h0] = [low.stats.damage, high.stats.damage];
    s.applyCard('headliner');
    expect(low.stats.damage).toBeCloseTo(l0);
    expect(high.stats.damage).toBeCloseTo(h0 * 1.3);
  });

  it('chain reaction adds an echo chain target', () => {
    const s = sim();
    const u = s.placeUnit('echo', 1, s.layout.slots[0]);
    const n = u.stats.chain!.count;
    s.applyCard('chainReaction');
    expect(u.stats.chain!.count).toBe(n + 1);
  });

  it('long note deepens tempo slow', () => {
    const s = sim();
    const u = s.placeUnit('tempo', 1, s.layout.slots[0]);
    const f = u.stats.slow!.factor;
    s.applyCard('longNote');
    expect(u.stats.slow!.factor).toBeCloseTo(f - 0.1);
  });

  it('savings pays capped interest on wave clear', () => {
    for (const [gold, expected] of [[100, 10], [1000, 30]] as const) {
      const s = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [...one('buzz'), ...one('buzz')], startGold: gold });
      s.applyCard('savings');
      s.placeUnit('spark', 7, { col: 1, row: 0 });
      s.startWave();
      while (s.phase === 'wave') s.step();
      const clear = s.drainEvents().find((e) => e.type === 'waveClear');
      expect(clear && clear.type === 'waveClear' && clear.interest).toBe(expected);
    }
  });

  it('golden mic is a single-stack epic', () => {
    expect(CARD_BY_ID.goldenMic.rarity).toBe('epic');
    expect(CARD_BY_ID.goldenMic.maxStacks).toBe(1);
    const s = sim();
    s.applyCard('goldenMic');
    expect(s.mods.dmg).toBeCloseTo(1.1);
    expect(s.mods.critMult).toBeCloseTo(0.25);
  });
});
