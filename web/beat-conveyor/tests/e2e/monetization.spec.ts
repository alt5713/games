import { expect, test } from '@playwright/test';
import { autoplay, seedSave } from './helpers';

test.describe.configure({ mode: 'parallel' });

test('mock IAP: remove ads + booster pack, then restore', async ({ page }) => {
  await seedSave(page, {});
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="shop"]');
  await page.click('[data-action="buy-iap"]');
  await expect(page.locator('[data-mock-purchase]')).toBeVisible();
  await page.click('[data-confirm-purchase]');
  await expect(page.getByText('구매 완료')).toBeVisible();
  const save = await page.evaluate(() => window.__beat!.save());
  expect(save.ads.removed).toBe(true);
  expect(save.boosters.remix).toBe(6);
  expect(save.stars).toBe(350);
  // 진행을 잃은 기기에서 '구매 복원'
  await page.evaluate(() => {
    const k = 'starroad.beatConveyor.save';
    const s = JSON.parse(localStorage.getItem(k)!);
    s.purchases = [];
    s.ads.removed = false;
    localStorage.setItem(k, JSON.stringify(s));
  });
  await page.reload();
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="shop"]');
  await page.click('[data-action="restore"]');
  await expect(page.getByText('구매 완료')).toBeVisible();
  expect((await page.evaluate(() => window.__beat!.save())).ads.removed).toBe(true);
});

test('interstitial shows after the 3rd clear (not before level 3) and is skippable', async ({ page }) => {
  await seedSave(page, { unlocked: 3, cleared: [0, 1, 2], ads: { removed: false, clearsSinceInterstitial: 2 } });
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  const st = await autoplay(page);
  expect(st?.status).toBe('won');
  await page.click('[data-action="next"]');
  await expect(page.locator('[data-ad="interstitial"]')).toBeVisible();
  await page.click('[data-ad-close]');
  await page.waitForFunction(() => window.__beat?.status()?.level === 5);
  expect((await page.evaluate(() => window.__beat!.save())).ads.clearsSinceInterstitial).toBe(0);
});

test('rewarded ad grants a booster when none are left', async ({ page }) => {
  await seedSave(page, { boosters: { extraSlot: 0, remix: 0, scout: 0 }, stars: 0 });
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  await page.click('[data-booster="extraSlot"]');
  await page.click('[data-action="ad-booster"]');
  await expect(page.locator('[data-ad="rewarded"]')).toBeVisible();
  await page.waitForTimeout(3200);
  await page.click('[data-ad-close]');
  await expect.poll(async () => (await page.evaluate(() => window.__beat!.save())).boosters.extraSlot).toBe(1);
  await expect(page.locator('[data-booster="extraSlot"] .count')).toHaveText('1');
});
