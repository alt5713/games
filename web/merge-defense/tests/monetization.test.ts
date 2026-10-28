import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { runBot } from '../src/core/bot';
import { CHAPTERS } from '../src/core/chapters';
import { metaEffects } from '../src/core/meta';
import { defaultSave } from '../src/core/save';
import { MONETIZATION } from '../src/platform/catalog';
import { PRODUCTS } from '../src/platform/purchases';

const walk = (d: string): string[] => readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(join(d, e.name)) : [join(d, e.name)]));

describe('monetization policy', () => {
  it('only one-time purchases: no subscriptions, no consumables', () => {
    for (const p of PRODUCTS) expect(p.type).toBe('non_consumable');
    expect(MONETIZATION.every((m) => m.kind !== ('subscription' as string))).toBe(true);
  });

  it('nothing paid or watched has a random reward (no gacha)', () => {
    for (const m of MONETIZATION) expect(m.randomReward).toBe(false);
  });

  it('purchases never change combat power (no pay-to-win)', () => {
    for (const m of MONETIZATION.filter((x) => x.kind === 'one_time_purchase')) expect(m.affectsPower).toBe(false);
    const free = defaultSave();
    const paid = defaultSave();
    paid.purchases = { removeAds: true, starterPack: true };
    expect(metaEffects(paid, 60, 20)).toEqual(metaEffects(free, 60, 20));
    const a = runBot({ chapter: CHAPTERS[1], seed: 9, skill: 'expert', save: free });
    const b = runBot({ chapter: CHAPTERS[1], seed: 9, skill: 'expert', save: paid });
    expect(b).toEqual(a);
  });

  it('gameplay code never reads purchase flags (they are cosmetic/ad settings only)', () => {
    for (const f of walk('src/core')) {
      if (f.endsWith('save.ts') || f.endsWith('i18n.ts')) continue; // storage/validation and display strings only
      expect(readFileSync(f, 'utf8'), f).not.toMatch(/purchases|starterPack|removeAds/);
    }
  });

  it('every product in the store is listed in the catalog with matching example prices', () => {
    for (const p of PRODUCTS) {
      const m = MONETIZATION.find((x) => x.id === p.id)!;
      expect(m).toBeDefined();
      expect([m.priceKRW, m.priceUSD]).toEqual([p.priceKRW, p.priceUSD]);
    }
  });

  it('the shop marks prices as example data and the mock store as not real', async () => {
    const { STRINGS } = await import('../src/core/i18n');
    expect(STRINGS.ko['shop.priceExample']).toContain('예시');
    expect(STRINGS.en['shop.priceExample'].toLowerCase()).toContain('example');
    expect(STRINGS.ko['shop.note']).toContain('Mock');
  });
});
