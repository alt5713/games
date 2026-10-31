import { expect, test } from '@playwright/test';
import { computeLayout, slotCenter, cellCenter } from '../src/ui/layout';
import { indexOf } from '../src/core/hex';
import { mouseDrag, startRound } from './helpers';

test('production build: no debug hooks, real drag works, PWA bits present', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto('/?debug');
  await expect(page.getByTestId('play')).toBeVisible();
  expect(await page.evaluate(() => (window as unknown as { __sg?: unknown }).__sg)).toBeUndefined();
  await expect(page.locator('link[rel=manifest]')).toHaveCount(1);
  await startRound(page);
  const l = computeLayout(405, 720);
  // Try each slot toward the empty centre until one lands (any piece fits an empty garden).
  for (let s = 0; s < 3; s++) {
    await mouseDrag(page, slotCenter(l, s), cellCenter(l, indexOf(0, 0)));
    if ((await page.locator('#score').textContent()) !== '0') break;
  }
  await expect(page.locator('#score')).not.toHaveText('0');
  expect(errors).toEqual([]);
});

test('production build works offline after the first visit', async ({ page, context }) => {
  await page.goto('/');
  await page.evaluate(async () => {
    const reg = await navigator.serviceWorker.ready;
    return reg.active?.state;
  });
  await page.reload();
  await page.waitForFunction(() => navigator.serviceWorker.controller !== null);
  await context.setOffline(true);
  await page.reload();
  await expect(page.getByTestId('play')).toBeVisible();
  await context.setOffline(false);
});
