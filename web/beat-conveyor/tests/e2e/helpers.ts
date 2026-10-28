import type { Page } from '@playwright/test';

/** 솔버 추천 위치를 실제 마우스/터치 클릭으로 눌러 레벨을 끝까지 플레이한다. */
export async function autoplay(page: Page, timeoutMs = 100_000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const st = await page.evaluate(() => window.__beat?.status());
    if (st && st.status !== 'playing') return st;
    const tap = await page.evaluate(() => window.__beat?.suggestTap() ?? null);
    if (tap) await page.mouse.click(tap.x, tap.y);
    await page.waitForTimeout(100);
  }
  return page.evaluate(() => window.__beat?.status());
}

export async function seedSave(page: Page, patch: Record<string, unknown>) {
  await page.addInitScript((p) => {
    if (sessionStorage.getItem('__seeded')) return;
    sessionStorage.setItem('__seeded', '1');
    // v2 평문 형식으로 넣는다 → 앱이 v3(체크섬) 으로 마이그레이션 (마이그레이션 경로도 함께 검사됨)
    const base = {
      version: 2, stars: 50, unlocked: 0, cleared: [], perfect: [],
      boosters: { extraSlot: 1, remix: 1, scout: 1 },
      daily: { lastClaim: null, streak: 0 },
      ads: { removed: false, clearsSinceInterstitial: 0 },
      purchases: [], settings: { lang: 'ko', sfx: false, music: false, glyphs: false },
      stats: { plays: 0, wins: 0, losses: 0 },
    };
    localStorage.setItem('starroad.beatConveyor.save', JSON.stringify({ ...base, ...p }));
  }, patch);
}
