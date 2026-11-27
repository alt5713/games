import { expect, test } from '@playwright/test';

test('@full seed 16: a whole night through the UI reaches dawn, then the endless night', async ({ page }) => {
  test.setTimeout(600_000);
  const errors: string[] = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/?seed=16');
  await page.click('[data-action=newNight]');
  await page.click('[data-action=startNight][data-arg=calm]');
  await page.click('[data-action=pickStart] >> nth=0');
  await page.click('[data-action=mode][data-arg=wide]');
  await page.click('[data-action=tutSkip]');
  const app = page.locator('#app');
  for (let i = 0; i < 1500; i++) {
    if ((await app.getAttribute('data-screen')) === 'result') break;
    const phase = await app.getAttribute('data-phase');
    if (phase === 'chooseMode') await page.click('[data-action=mode][data-arg=wide]');
    else if (phase === 'choosePromise') await page.click('[data-action=promise] >> nth=1');
    else if (phase === 'observe') await page.click('[data-action=shake]');
    else if (phase === 'deposit') await page.click('[data-action=deposit]');
    else if (phase === 'sealOffer') await page.click('[data-action=seal]');
    else if (phase === 'shop') {
      const buy = page.locator('[data-action=buy]:not([disabled])').first();
      if (await buy.count()) await buy.click();
      await page.click('[data-action=leaveShop]');
    }
  }
  await expect(page.locator('[data-testid=result]')).toHaveClass(/dawn/);
  await page.click('[data-action=endless]');
  await expect(app).toHaveAttribute('data-phase', 'shop');
  await page.click('[data-action=leaveShop]');
  await expect(page.locator('.stage-chip')).toContainText('9');
  const saved = await page.evaluate(() => JSON.parse(localStorage.getItem('starnet_save') ?? '{}'));
  expect(saved.meta.dawns).toBe(1);
  expect(saved.meta.unlockedJournals).toContain('one_needle');
  expect(saved.achievements).toEqual(expect.arrayContaining(['FIRST_DAWN', 'ENTER_ENDLESS']));
  expect(errors).toEqual([]);
});
