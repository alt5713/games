import { expect, test, type Page } from '@playwright/test';

async function autoplay(page: Page, timeoutMs = 90_000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const st = await page.evaluate(() => window.__beat?.status());
    if (st && st.status !== 'playing') return st;
    const tap = await page.evaluate(() => window.__beat?.suggestTap() ?? null);
    if (tap) await page.mouse.click(tap.x, tap.y);
    await page.waitForTimeout(120);
  }
  return page.evaluate(() => window.__beat?.status());
}

test('boots to title and auto-clears the first level by tapping', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await expect(page.locator('[data-screen="title"]')).toBeVisible();
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  const st = await autoplay(page);
  expect(st?.status).toBe('won');
  await expect(page.locator('[data-result="won"]')).toBeVisible({ timeout: 5000 });
  expect(errors).toEqual([]);
});
