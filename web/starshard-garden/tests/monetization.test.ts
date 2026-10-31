import { describe, expect, it } from 'vitest';
import { CATALOG, REWARDED } from '../src/platform/catalog';
import { MockAdProvider, createAdProvider, readAdConfig } from '../src/platform/ads';
import { MockPurchaseProvider } from '../src/platform/purchases';
import { MAX_HINTS, RESCUE_RADIUS, canContinue, canHint, isNightOver, newGame, rescue } from '../src/core/game';
import { bestMove } from '../src/core/bot';
import { CELLS, hexDistance, indexOf } from '../src/core/hex';
import { recordRound } from '../src/core/meta';
import { defaultSave } from '../src/core/save';

describe('catalogue policy (no pay-to-win)', () => {
  it('only one-time cosmetic/convenience products, no consumables', () => {
    for (const p of CATALOG) {
      expect(['cosmetic', 'convenience']).toContain(p.kind);
      expect(p.consumable).toBe(false);
      expect(p.priceKrw).toBeGreaterThan(0);
    }
    const ids = CATALOG.map((p) => p.id).join(' ');
    for (const banned of ['gacha', 'box', 'multiplier', 'boost', 'piece', 'subscription', 'continue']) expect(ids).not.toContain(banned);
  });

  it("today's garden allows no continue and no hints", () => {
    expect(REWARDED.find((r) => r.placement === 'continue')!.dailyAllowed).toBe(false);
    expect(REWARDED.find((r) => r.placement === 'hint')!.dailyAllowed).toBe(false);
    const d = newGame('daily', 1);
    d.over = true;
    expect(canContinue(d)).toBe(false);
    expect(rescue(d)).toBeNull();
    d.over = false;
    expect(canHint(d)).toBe(false);
  });
});

describe('continue (별빛 바람)', () => {
  it('clears the centre once, keeps the hand, and only after night end', () => {
    const g = newGame('garden', 5);
    expect(canContinue(g)).toBe(false);
    g.board.color.fill(1);
    g.hand = [{ shapeId: 'longstem-1', color: 2 }, { shapeId: 'petal-1', color: 3 }, null];
    g.over = isNightOver(g);
    expect(g.over).toBe(true);
    const hand = JSON.stringify(g.hand);
    const cleared = rescue(g)!;
    expect(cleared.length).toBe(19);
    for (const i of cleared) expect(hexDistance(CELLS[i], { q: 0, r: 0 })).toBeLessThanOrEqual(RESCUE_RADIUS);
    expect(JSON.stringify(g.hand)).toBe(hand);
    expect(g.over).toBe(false);
    g.over = true;
    expect(canContinue(g)).toBe(false);
    expect(rescue(g)).toBeNull();
  });

  it('recording a continued round twice does not double count plays/score/codex', () => {
    const s = defaultSave();
    const g = newGame('garden', 1);
    g.score = 100;
    g.bloomedCodex = { 'c1-t1': 1 };
    recordRound(s, g, '2026-10-30');
    const snap = { score: 100, codex: { 'c1-t1': 1 } };
    g.score = 180;
    g.bloomedCodex = { 'c1-t1': 2, 'c2-t1': 1 };
    const r = recordRound(s, g, '2026-10-30', undefined, snap);
    expect(s.games).toBe(1);
    expect(s.totalScore).toBe(180);
    expect(s.codex).toEqual({ 'c1-t1': 2, 'c2-t1': 1 });
    expect(r.firstCodex).toEqual(['c2-t1']);
    expect(s.best).toBe(180);
  });
});

describe('hint bot', () => {
  it('suggests a legal move and prefers a bloom', () => {
    const g = newGame('garden', 9);
    // row r=-4 (5 cells) missing only its first cell; give a seed
    const row = [0, 1, 2, 3, 4].map((k) => indexOf(k, -4));
    row.slice(1).forEach((i, k) => { g.board.color[i] = (k % 2) + 1; g.board.owner[i] = 50 + k; });
    g.hand = [{ shapeId: 'seed-1', color: 5 }, null, null];
    const mv = bestMove(g)!;
    expect(mv.slot).toBe(0);
    expect(mv.anchor).toBe(row[0]);
    expect(MAX_HINTS).toBe(3);
  });

  it('returns null when nothing fits', () => {
    const g = newGame('garden', 9);
    g.board.color.fill(1);
    expect(bestMove(g)).toBeNull();
  });
});

describe('mock providers', () => {
  it('ad config reads VITE_AD_* env and falls back to mock', () => {
    const cfg = readAdConfig({ VITE_AD_PROVIDER: 'somesdk', VITE_AD_APP_ID: 'app-x', VITE_AD_REWARDED_ID: 'rw-y' });
    expect(cfg).toEqual({ provider: 'somesdk', appId: 'app-x', rewardedId: 'rw-y' });
    const warn = console.warn;
    console.warn = () => {};
    expect(createAdProvider(cfg).name).toBe('mock');
    console.warn = warn;
    expect(readAdConfig({}).provider).toBe('mock');
  });

  it('mock rewarded ad resolves with the configured outcome and logs the placement', async () => {
    const ads = new MockAdProvider();
    ads.autoOutcome = 'dismissed';
    expect(await ads.showRewarded('hint')).toBe('dismissed');
    ads.autoOutcome = 'rewarded';
    expect(await ads.showRewarded('continue')).toBe('rewarded');
    expect(ads.shown).toEqual(['hint', 'continue']);
  });

  it('mock store purchases and restores', async () => {
    const store = new MockPurchaseProvider();
    store.autoOutcome = 'cancelled';
    expect(await store.purchase('ad_free')).toBe('cancelled');
    store.autoOutcome = 'purchased';
    expect(await store.purchase('theme_dawn')).toBe('purchased');
    expect(await store.restore()).toEqual(['theme_dawn']);
    expect((await store.getProducts()).length).toBe(CATALOG.length);
  });
});
