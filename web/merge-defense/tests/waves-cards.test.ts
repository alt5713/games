import { describe, expect, it } from 'vitest';
import { CARD_BY_ID, CARDS, offerCards } from '../src/core/cards';
import { CHAPTERS } from '../src/core/chapters';
import { ENEMIES } from '../src/core/enemies';
import { defaultMods } from '../src/core/mods';
import { Rng } from '../src/core/rng';
import { GameSim, MAX_DOUBLE_BONUS, REVIVE_SHOCK_BOSS, TICK_RATE } from '../src/core/sim';
import { spawnSchedule, WAVES } from '../src/core/waves';

describe('wave data', () => {
  it('has 40 waves with a boss every 10th wave', () => {
    expect(WAVES.length).toBe(40);
    WAVES.forEach((w, i) => {
      const hasBoss = w.groups.some((g) => ENEMIES[g.enemy].boss);
      expect(hasBoss).toBe((i + 1) % 10 === 0);
      expect(w.hpMul).toBeGreaterThan(0);
      expect(w.bonus).toBeGreaterThan(0);
      expect(spawnSchedule(w).length).toBeGreaterThan(0);
    });
  });

  it('enemy count ramps within each chapter', () => {
    for (const ch of CHAPTERS) {
      const hp = ch.waves.slice(0, 9).map((w) => spawnSchedule(w).reduce((s, e) => s + ENEMIES[e.enemy].hp * w.hpMul, 0));
      expect(hp[8]).toBeGreaterThan(hp[0] * 4);
    }
  });

  it('schedule is time-sorted', () => {
    for (const w of WAVES) {
      const s = spawnSchedule(w);
      for (let i = 1; i < s.length; i++) expect(s[i].at).toBeGreaterThanOrEqual(s[i - 1].at);
    }
  });

  it('4 chapters x 10 waves', () => {
    expect(CHAPTERS.length).toBe(4);
    for (const c of CHAPTERS) expect(c.waves.length).toBe(10);
  });
});

describe('upgrade cards', () => {
  it('has 25 unique cards', () => {
    expect(CARDS.length).toBe(25);
    expect(new Set(CARDS.map((c) => c.id)).size).toBe(25);
  });

  it('every card changes something', () => {
    for (const c of CARDS) {
      const t = { mods: defaultMods(), gold: 0, lives: 10, maxLives: 10 };
      const before = JSON.stringify(t);
      c.apply(t);
      expect(JSON.stringify(t)).not.toBe(before);
    }
  });

  it('offers distinct cards and respects stack limits', () => {
    const rng = new Rng(1);
    for (let i = 0; i < 200; i++) {
      const o = offerCards(rng, {});
      expect(o.length).toBe(3);
      expect(new Set(o).size).toBe(3);
    }
    const maxed = Object.fromEntries(CARDS.filter((c) => c.id !== 'jackpot').map((c) => [c.id, c.maxStacks]));
    expect(offerCards(rng, maxed)).toEqual(['jackpot']);
  });

  it('epic cards are rarer than common ones', () => {
    const rng = new Rng(9);
    const count: Record<string, number> = {};
    for (let i = 0; i < 3000; i++) for (const id of offerCards(rng, {}, 1)) count[CARD_BY_ID[id].rarity] = (count[CARD_BY_ID[id].rarity] ?? 0) + 1;
    expect(count.epic).toBeLessThan(count.rare);
    expect(count.rare).toBeLessThan(count.common);
  });
});

describe('roguelite flow in sim', () => {
  const ch = CHAPTERS[0];
  const strong = () => {
    const s = new GameSim({ seed: 4, layout: ch.layout, waves: ch.waves, startGold: 0 });
    s.placeUnit('spark', 6, { col: 1, row: 0 });
    s.placeUnit('chord', 6, { col: 1, row: 2 });
    s.placeUnit('beat', 6, { col: 5, row: 2 });
    return s;
  };
  const runUntil = (s: GameSim, pred: () => boolean, maxSec = 120) => {
    for (let i = 0; i < maxSec * TICK_RATE && !pred(); i++) s.step();
  };

  it('offers cards after a cleared wave and applies the pick', () => {
    const s = strong();
    s.startWave();
    runUntil(s, () => s.phase === 'cardPick');
    expect(s.phase).toBe('cardPick');
    expect(s.offers.length).toBe(3);
    expect(s.startWave()).toBe(false);
    expect(s.chooseCard('nope')).toBe(false);
    const pick = s.offers[0];
    expect(s.chooseCard(pick)).toBe(true);
    expect(s.cards[pick]).toBe(1);
    expect(s.phase).toBe('prep');
  });

  it('cards modify unit stats immediately', () => {
    const s = strong();
    const before = s.units[0].stats.damage;
    s.applyCard('powerChord');
    expect(s.units[0].stats.damage).toBeCloseTo(before * 1.15);
    const g = s.gold;
    s.applyCard('jackpot');
    expect(s.gold).toBe(g + 120);
  });

  it('reroll needs a token', () => {
    const s = strong();
    s.startWave();
    runUntil(s, () => s.phase === 'cardPick');
    expect(s.rerollCards()).toBe(false);
    s.rerolls = 1;
    expect(s.rerollCards()).toBe(true);
    expect(s.rerolls).toBe(0);
  });

  it('strong board clears the whole chapter including the boss', () => {
    const s = strong();
    for (let w = 0; w < 10 && !s.over; w++) {
      s.startWave();
      runUntil(s, () => s.phase !== 'wave', 300);
      if (s.phase === 'cardPick') s.chooseCard(s.offers[0]);
    }
    expect(s.phase).toBe('won');
    expect(s.stats.kills).toBeGreaterThan(100);
  });

  it('revive restores lives once and double bonus works once', () => {
    const s = new GameSim({ seed: 1, layout: ch.layout, waves: ch.waves, startLives: 1 });
    s.startWave();
    runUntil(s, () => s.phase === 'lost');
    expect(s.phase).toBe('lost');
    expect(s.revive()).toBe(true);
    expect(s.lives).toBe(1); // capped by max lives
    expect(s.phase).toBe('wave');
    runUntil(s, () => s.phase === 'lost');
    expect(s.revive()).toBe(false);

    const t = strong();
    t.startWave();
    runUntil(t, () => t.phase === 'cardPick');
    const g = t.gold;
    expect(t.doubleWaveBonus()).toBe(true);
    expect(t.gold).toBe(g + t.lastWaveBonus);
    expect(t.doubleWaveBonus()).toBe(false);
    t.doubleBonusUses = MAX_DOUBLE_BONUS;
    t.bonusDoubled = false;
    expect(t.canDoubleWaveBonus()).toBe(false);
  });

  it('the enemy that ends the run survives into a revive', () => {
    const s = new GameSim({ seed: 1, layout: ch.layout, waves: ch.waves, startLives: 10 });
    s.startWave();
    const boss = s.spawnEnemy('bossRoar', 1, ch.layout.length - 0.05);
    for (let i = 0; i < TICK_RATE && s.phase !== 'lost'; i++) s.step();
    expect(s.phase).toBe('lost');
    expect(s.revive()).toBe(true);
    expect(boss.alive).toBe(true);
    expect(s.enemies).toContain(boss);
    expect(boss.dist).toBeLessThan(ch.layout.length - 2);
    expect(boss.hp).toBeCloseTo(boss.maxHp * (1 - REVIVE_SHOCK_BOSS));
  });

  it('boss abilities fire', () => {
    const s = new GameSim({ seed: 1, layout: CHAPTERS[1].layout, waves: CHAPTERS[1].waves });
    const boss = s.spawnEnemy('bossGlitch', 1);
    const n = s.enemies.length;
    for (let i = 0; i < 5 * TICK_RATE; i++) s.step();
    expect(s.enemies.length).toBeGreaterThan(n);
    const t = new GameSim({ seed: 1, layout: CHAPTERS[2].layout, waves: CHAPTERS[2].waves });
    const b2 = t.spawnEnemy('bossDiscord', 1);
    for (let i = 0; i < 6.1 * TICK_RATE; i++) t.step();
    expect(b2.shieldUntil).toBeGreaterThan(t.time);
    expect(boss.alive).toBe(true);
  });
});
