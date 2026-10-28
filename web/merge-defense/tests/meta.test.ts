import { describe, expect, it } from 'vitest';
import { buyMeta, canBuyMeta, META_BY_ID, META_NODES, metaCost, metaEffects, recordRun, runShards } from '../src/core/meta';
import { defaultSave } from '../src/core/save';

describe('meta upgrade tree', () => {
  it('nodes reference existing prerequisites', () => {
    for (const n of META_NODES) if (n.requires) expect(META_BY_ID[n.requires]).toBeDefined();
    expect(META_NODES.length).toBeGreaterThanOrEqual(10);
  });

  it('buying costs shards and respects prerequisites and max level', () => {
    const s = defaultSave();
    s.shards = 1000;
    expect(canBuyMeta(s, 'dmg')).toBe(false); // needs startGold
    expect(buyMeta(s, 'startGold')).toBe(true);
    expect(s.shards).toBe(990);
    expect(metaCost(s, 'startGold')).toBe(20);
    expect(buyMeta(s, 'dmg')).toBe(true);
    for (let i = 0; i < 10; i++) buyMeta(s, 'startGold');
    expect(s.meta.startGold).toBe(5);
    expect(metaCost(s, 'startGold')).toBeNull();
    s.shards = 0;
    expect(buyMeta(s, 'startLives')).toBe(false);
  });

  it('effects stack into run setup', () => {
    const s = defaultSave();
    s.meta = { startGold: 2, startLives: 1, dmg: 3, reroll: 1, fourthCard: 1, summonCost: 2 };
    const fx = metaEffects(s, 60, 20);
    expect(fx.startGold).toBe(80);
    expect(fx.startLives).toBe(22);
    expect(fx.mods.dmg).toBeCloseTo(1.09);
    expect(fx.mods.summonCost).toBeCloseTo(0.94);
    expect(fx.rerolls).toBe(1);
    expect(fx.cardChoices).toBe(4);
  });

  it('awards shards per wave and for first clears', () => {
    expect(runShards(0, 5, false, 30, false)).toBe(10);
    expect(runShards(1, 10, true, 45, true)).toBe(30 + 45 + 20);
    const s = defaultSave();
    const a = recordRun(s, { chapter: 0, wavesCleared: 10, win: true, kills: 100, clearShards: 30 });
    const b = recordRun(s, { chapter: 0, wavesCleared: 10, win: true, kills: 100, clearShards: 30 });
    expect(a - b).toBe(20);
    expect(s.chapters[0].cleared).toBe(true);
    expect(s.stats).toMatchObject({ runs: 2, wins: 2, kills: 200 });
    recordRun(s, { chapter: 0, wavesCleared: 10, win: true, kills: 5, clearShards: 30, merges: 7, maxTier: 5, bossKills: 1, leaks: 0 });
    expect(s.stats).toEqual({ runs: 3, wins: 3, kills: 205, merges: 7, maxTier: 5, bossKills: 1, perfectClears: 1 });
  });
});
