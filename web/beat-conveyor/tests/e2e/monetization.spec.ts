import { expect, test } from '@playwright/test';
import { autoplay, seedSave } from './helpers';

test.describe.configure({ mode: 'parallel' });

test('mock IAP: remove ads (no stars/boosters granted), then restore', async ({ page }) => {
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
  // 페이투윈 금지: 결제는 재화·부스터를 주지 않는다
  expect(save.boosters.remix).toBe(1);
  expect(save.stars).toBe(50);
  await expect(page.locator('[data-policy]')).toBeVisible();
  // 진행을 잃은 기기에서 '구매 복원'
  await page.evaluate(() => {
    // 진행 저장만 지운다 (Mock 영수증은 별도 키에 남음 = 스토어 계정)
    localStorage.removeItem('starroad.beatConveyor.save');
  });
  await page.reload();
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="shop"]');
  await page.click('[data-action="restore"]');
  // 저장이 지워져 언어가 브라우저 기본값으로 돌아갔으므로 문구 대신 구조로 확인
  await expect(page.locator('[data-product] .reward')).toBeVisible();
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

test('cosmetic skin pack: buy via mock store, equip, no gameplay change', async ({ page }) => {
  await seedSave(page, {});
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="shop"]');
  await page.click('[data-buy-skin="shades"]');
  await expect(page.locator('[data-mock-purchase]')).toContainText(/예시|sample/);
  await page.click('[data-confirm-purchase]');
  await page.click('[data-equip="shades"]');
  const save = await page.evaluate(() => window.__beat!.save());
  expect(save.settings.skin).toBe('shades');
  expect(save.stars).toBe(50);
  await expect(page.locator('[data-skin="shades"]')).toContainText(/장착 중|Equipped/);
  await page.click('[aria-label="뒤로"], [aria-label="Back"]');
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
});

test('rewarded hint: watching the ad highlights a bot; closing early gives nothing', async ({ page }) => {
  await seedSave(page, { unlocked: 5, cleared: [0, 1, 2, 3, 4] });
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  await page.click('[data-action="hint"]');
  await page.click('[data-action="ad-hint"]');
  await page.click('[data-ad-close]'); // 3초 전에 닫음 → 보상 없음
  await page.click('[data-action="hint"]');
  await expect(page.locator('[data-action="ad-hint"]')).toBeVisible();
  await page.click('[data-action="ad-hint"]');
  await page.waitForTimeout(3200);
  await page.click('[data-ad-close]');
  await page.click('[data-action="hint"]');
  await expect(page.locator('.toast').last()).toContainText(/힌트 표시 중|Hint on/);
});

test('rewarded double stars on the win screen, once per clear', async ({ page }) => {
  await seedSave(page, {});
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.evaluate(() => window.__beat!.setSpeed(4));
  await page.click('[data-action="play"]');
  expect((await autoplay(page))?.status).toBe('won');
  const before = (await page.evaluate(() => window.__beat!.save())).stars;
  await page.click('[data-action="ad-double"]');
  await page.waitForTimeout(3200);
  await page.click('[data-ad-close]');
  await expect(page.locator('[data-doubled]')).toBeVisible();
  const after = (await page.evaluate(() => window.__beat!.save())).stars;
  expect(after - before).toBeGreaterThanOrEqual(10);
  await expect(page.locator('[data-action="ad-double"]')).toHaveCount(0);
});
