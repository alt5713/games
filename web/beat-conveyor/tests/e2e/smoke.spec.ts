import { expect, test } from '@playwright/test';
import { autoplay } from './helpers';

test('boots to title and auto-clears the first level by tapping', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await expect(page.locator('[data-screen="title"]')).toBeVisible();
  await expect(page.getByText('특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품').or(page.getByText('not affiliated with any agency'))).toBeVisible();
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  // 부스터 버튼에 보유 수량이 보여야 한다 (기본 1개씩)
  await expect(page.locator('[data-booster="remix"] .count')).toHaveText('1');
  const st = await autoplay(page);
  expect(st?.status).toBe('won');
  await expect(page.locator('[data-result="won"]')).toBeVisible({ timeout: 5000 });
  const save = await page.evaluate(() => window.__beat!.save());
  expect(save.cleared).toContain(0);
  expect(save.unlocked).toBe(1);
  // 새로고침해도 진행이 남아 있어야 한다
  await page.reload();
  await page.waitForFunction(() => window.__beat?.ready);
  expect((await page.evaluate(() => window.__beat!.save())).unlocked).toBe(1);
  expect(errors).toEqual([]);
});

test('world 2: a level with amp blocks and a tunnel is playable to the end (new track loaded)', async ({ page }) => {
  test.setTimeout(180_000);
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/?level=43');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.evaluate(() => window.__beat!.setSpeed(4));
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  const st = await autoplay(page, 150_000);
  expect(st?.status).toBe('won');
  await expect(page.locator('[data-result="won"]')).toBeVisible({ timeout: 5000 });
  await expect(page.locator('[data-rating]')).toBeVisible();
  expect(errors).toEqual([]);
});
