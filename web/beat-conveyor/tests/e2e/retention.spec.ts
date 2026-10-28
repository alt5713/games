import { expect, test } from '@playwright/test';
import { autoplay, seedSave } from './helpers';

test('first play runs the 3-step tutorial and remembers completion', async ({ page }) => {
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  const coach = page.locator('[data-tutorial]');
  await expect(coach).toHaveAttribute('data-step', 'launch');
  let tap = await page.evaluate(() => window.__beat!.suggestTap());
  await page.mouse.click(tap!.x, tap!.y);
  await expect(coach).toHaveAttribute('data-step', /match|beat/, { timeout: 5000 });
  await expect(coach).toHaveAttribute('data-step', 'beat', { timeout: 20_000 });
  for (let i = 0; i < 4 && (await coach.count()); i++) {
    tap = await page.evaluate(() => window.__beat!.suggestTap());
    if (tap) await page.mouse.click(tap.x, tap.y);
    await page.waitForTimeout(600);
  }
  await expect(coach).toHaveCount(0, { timeout: 10_000 });
  expect((await page.evaluate(() => window.__beat!.save())).tutorial).toBe(3);
  // 다시 시작해도 튜토리얼은 나오지 않는다
  await page.click('[data-action="pause"]');
  await page.getByRole('button', { name: /처음부터|Restart/ }).click();
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  await expect(page.locator('[data-tutorial]')).toHaveCount(0);
});

test('daily challenge: plays today\'s level, rewards once, unlocks the achievement', async ({ page }) => {
  test.setTimeout(180_000);
  await seedSave(page, {});
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.evaluate(() => window.__beat!.setSpeed(4));
  const before = (await page.evaluate(() => window.__beat!.save())).stars;
  await page.click('[data-action="challenge"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  await expect(page.locator('.hud-top .title')).toContainText(/일일 도전|Daily Challenge/);
  expect((await autoplay(page, 150_000))?.status).toBe('won');
  await expect(page.locator('[data-challenge]')).toBeVisible({ timeout: 5000 });
  const save = await page.evaluate(() => window.__beat!.save());
  expect(save.challenge.total).toBe(1);
  expect(save.achievements).toContain('daily_challenge');
  expect(save.stars).toBeGreaterThanOrEqual(before + 30 + 15);
  expect(save.cleared).toEqual([]); // 일반 진행과 분리
  await page.click('[data-action="home"]');
  await page.click('[data-action="achievements"]');
  await expect(page.locator('[data-achievement="daily_challenge"]')).toHaveClass(/done/);
  await expect(page.locator('[data-achievement]')).toHaveCount(10);
});
