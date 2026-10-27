import { expect, test } from '@playwright/test';

test('boots and renders a canvas', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/');
  await expect(page.locator('#game-root canvas')).toBeVisible();
  expect(errors).toEqual([]);
});
