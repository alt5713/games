import { describe, expect, it } from 'vitest';
import { applyClear, RATING_STAR_BONUS, buyBooster, BOOSTER_PRICE_STARS, claimDaily, consumeBooster, dailyState, localDateString, markInterstitialShown, payContinue, shouldShowInterstitial } from '../../src/core/economy';
import { defaultSave } from '../../src/core/save';

describe('clear rewards', () => {
  it('gives more on first clear, perfect bonus once, unlocks next level', () => {
    const s = defaultSave();
    const before = s.stars;
    const r = applyClear(s, 0, 40, true);
    expect(r).toEqual({ stars: 10, perfectBonus: 5, ratingBonus: 0, firstClear: true, perfect: true, rating: 1, newBest: true });
    expect(s.stars).toBe(before + 15);
    expect(s.unlocked).toBe(1);
    const again = applyClear(s, 0, 40, true);
    expect(again.stars + again.perfectBonus).toBe(2);
    applyClear(s, 39, 40, false);
    expect(s.unlocked).toBe(39);
    expect(applyClear(defaultSave(), 25, 40, false).stars).toBe(20);
  });
});

describe('boosters & continue', () => {
  it('buy/consume respects balances', () => {
    const s = defaultSave();
    s.stars = BOOSTER_PRICE_STARS;
    expect(buyBooster(s, 'remix')).toBe(true);
    expect(buyBooster(s, 'remix')).toBe(false);
    expect(s.boosters.remix).toBe(2);
    expect(consumeBooster(s, 'remix')).toBe(true);
    s.boosters.scout = 0;
    expect(consumeBooster(s, 'scout')).toBe(false);
    expect(payContinue(s)).toBe(false);
  });
});

describe('interstitial policy', () => {
  it('never before level 3, at most once per 3 clears, never when removed', () => {
    const s = defaultSave();
    applyClear(s, 0, 40, false);
    applyClear(s, 1, 40, false);
    expect(shouldShowInterstitial(s, 1)).toBe(false);
    applyClear(s, 2, 40, false);
    expect(shouldShowInterstitial(s, 2)).toBe(true);
    markInterstitialShown(s);
    applyClear(s, 3, 40, false);
    applyClear(s, 4, 40, false);
    expect(shouldShowInterstitial(s, 4)).toBe(false);
    applyClear(s, 5, 40, false);
    expect(shouldShowInterstitial(s, 5)).toBe(true);
    s.ads.removed = true;
    expect(shouldShowInterstitial(s, 5)).toBe(false);
  });
});

describe('daily reward', () => {
  it('claims once per day and builds a 7-day streak that wraps', () => {
    const s = defaultSave();
    const days = ['2026-10-01', '2026-10-02', '2026-10-03', '2026-10-04', '2026-10-05', '2026-10-06', '2026-10-07', '2026-10-08'];
    const got = days.map((d) => {
      const st = dailyState(s, d);
      claimDaily(s, d);
      return st.day;
    });
    expect(got).toEqual([1, 2, 3, 4, 5, 6, 7, 1]);
    expect(claimDaily(s, '2026-10-08')).toBeNull();
    expect(s.boosters.extraSlot).toBe(2); // 1 default + day-7 pack
  });
  it('resets streak after a missed day and handles month/year boundaries', () => {
    const s = defaultSave();
    claimDaily(s, '2026-12-31');
    expect(dailyState(s, '2027-01-01')).toEqual({ canClaim: true, day: 2, streakBroken: false });
    expect(dailyState(s, '2027-01-02')).toEqual({ canClaim: true, day: 1, streakBroken: true });
  });
  it('cannot be re-claimed by moving the clock backwards', () => {
    const s = defaultSave();
    claimDaily(s, '2026-10-28');
    expect(dailyState(s, '2026-10-27').canClaim).toBe(false);
    expect(claimDaily(s, '2026-10-27')).toBeNull();
    expect(s.daily.lastClaim).toBe('2026-10-28');
  });
  it('formats local dates', () => {
    expect(localDateString(new Date(2026, 0, 5))).toBe('2026-01-05');
  });
});

describe('clear rewards edge cases', () => {
  it('never unlocks past the last level and replays give the small reward', () => {
    const s = defaultSave();
    applyClear(s, 39, 40, false);
    expect(s.unlocked).toBe(39);
    expect(applyClear(s, 39, 40, false).stars).toBe(2);
    expect(s.stats.wins).toBe(2);
  });
});

describe('beat rating rewards', () => {
  it('pays a bonus only the first time each extra ★ is reached', () => {
    const s = defaultSave();
    const a = applyClear(s, 0, 40, false, 2);
    expect(a.ratingBonus).toBe(RATING_STAR_BONUS);
    expect(s.best[0]).toBe(2);
    const b = applyClear(s, 0, 40, false, 1);
    expect(b.ratingBonus).toBe(0);
    expect(s.best[0]).toBe(2);
    const c = applyClear(s, 0, 40, false, 3);
    expect(c.ratingBonus).toBe(RATING_STAR_BONUS);
    expect(c.newBest).toBe(true);
    expect(applyClear(s, 0, 40, false, 9).rating).toBe(3);
  });
});
