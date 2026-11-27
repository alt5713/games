import { expect, test, type Page } from '@playwright/test';
import { boardLayout, cellCenter } from '../../src/render/layout.ts';

function watchErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));
  return errors;
}

async function phase(page: Page): Promise<string> {
  return (await page.getAttribute('#app', 'data-phase')) ?? '';
}

async function clickCell(page: Page, index: number): Promise<void> {
  const box = await page.locator('.board-host canvas').boundingBox();
  if (!box) throw new Error('no board canvas');
  const layout = boardLayout(box.width, box.height);
  const { x, y } = cellCenter(layout, index);
  await page.mouse.click(box.x + x, box.y + y);
}

test('title → tutorial → pin and shake → pour → workbench or result, no console errors', async ({ page }) => {
  const errors = watchErrors(page);
  await page.goto('/?seed=42');
  await expect(page.locator('.logo')).toContainText('별그물');
  await page.click('[data-action=newNight]');
  await page.click('[data-action=startNight][data-arg=calm]');
  await expect(page.locator('#app')).toHaveAttribute('data-phase', 'pickStart');
  await page.click('[data-action=pickStart] >> nth=0');
  await expect(page.locator('#app')).toHaveAttribute('data-phase', 'chooseMode');
  await page.click('[data-action=mode][data-arg=wide]');
  await expect(page.locator('#app')).toHaveAttribute('data-phase', 'observe');
  await expect(page.locator('.coach')).toBeVisible();
  await page.click('[data-action=tutOk]');
  await expect(page.locator('[data-testid=locks]')).toContainText(/^고정 0/);

  let pinned = false;
  for (const cell of [0, 1, 2, 4, 5, 6]) {
    await clickCell(page, cell);
    if (/^고정 1/.test((await page.textContent('[data-testid=locks]')) ?? '')) {
      pinned = true;
      break;
    }
  }
  expect(pinned).toBe(true);

  await page.click('[data-action=tutOk]');
  await expect(page.locator('[data-testid=shakes]')).toContainText('5');
  await page.click('[data-action=shake]');
  await expect(page.locator('[data-testid=shakes]')).toContainText('4');
  await page.keyboard.press('Enter');
  await expect(page.locator('[data-testid=shakes]')).toContainText('3');
  while ((await phase(page)) === 'observe') await page.click('[data-action=shake]');
  await expect(page.locator('#app')).toHaveAttribute('data-phase', 'deposit');
  const obs = Number((await page.textContent('[data-testid=obs]'))?.replace(/\D/g, ''));
  await page.click('[data-action=deposit]');
  await expect(page.locator('[data-testid=jar]')).toHaveText(obs.toLocaleString('ko-KR'));

  for (let i = 0; i < 60; i++) {
    const p = await phase(page);
    const screen = await page.getAttribute('#app', 'data-screen');
    if (p === 'shop' || screen === 'result') break;
    if (p === 'sealOffer') await page.click('[data-action=seal]');
    else if (p === 'chooseMode') await page.click('[data-action=mode][data-arg=deep]');
    else if (p === 'observe') await page.click('[data-action=shake]');
    else if (p === 'deposit') await page.click('[data-action=deposit]');
  }
  const reached = (await page.getAttribute('#app', 'data-screen')) === 'result' ? 'result' : await phase(page);
  expect(['shop', 'result']).toContain(reached);
  if (reached === 'shop') {
    await expect(page.locator('[data-testid=shop]')).toBeVisible();
    await page.click('[data-action=leaveShop]');
    await expect(page.locator('.stage-chip')).toContainText('2');
  }
  expect(errors).toEqual([]);
});

test('settings: switch language to English and back, volume slider, reset confirm', async ({ page }) => {
  const errors = watchErrors(page);
  await page.goto('/');
  await page.click('[data-action=openSettings]');
  await expect(page.locator('[data-testid=settings]')).toBeVisible();
  await page.click('[data-action=lang][data-arg=en]');
  await expect(page.locator('[data-testid=settings] h2')).toHaveText('Settings');
  await page.locator('[data-setting=bgm]').fill('0');
  await expect(page.locator('[data-testid=settings]')).toContainText('Music 0');
  await page.click('[data-action=askReset]');
  await expect(page.locator('[role=alertdialog]')).toBeVisible();
  await page.click('[data-key=confirm-no]');
  await page.click('[data-action=closeModal]');
  await expect(page.locator('.logo')).toContainText('Starloom');
  await page.reload();
  await expect(page.locator('.logo')).toContainText('Starloom');
  await page.click('[data-action=openSettings]');
  await page.click('[data-action=lang][data-arg=ko]');
  await expect(page.locator('[data-testid=settings] h2')).toHaveText('설정');
  expect(errors).toEqual([]);
});

test('meta progress survives a reload', async ({ page }) => {
  const errors = watchErrors(page);
  await page.goto('/?seed=42');
  await page.click('[data-action=newNight]');
  await page.click('[data-action=startNight][data-arg=calm]');
  await page.click('[data-action=pickStart] >> nth=0');
  await page.click('[data-action=mode][data-arg=deep]');
  await page.click('[data-action=tutSkip]');
  for (let i = 0; i < 3; i++) await page.click('[data-action=shake]');
  await page.click('[data-action=openPause]');
  await page.click('[data-action=askGiveUp]');
  await page.click('[data-action=giveUp]');
  await expect(page.locator('[data-testid=result]')).toBeVisible();
  await page.reload();
  await page.click('[data-action=openCodex]');
  await expect(page.locator('[data-testid=best-stage]')).toHaveText('1');
  await expect(page.locator('[data-testid=codex] .achievements li.got').first()).toBeVisible();
  const saved = await page.evaluate(() => JSON.parse(localStorage.getItem('starnet_save') ?? '{}'));
  expect(saved.version).toBe(2);
  expect(saved.meta.runs).toBe(1);
  expect(saved.meta.tutorialDone).toBe(true);
  expect(errors).toEqual([]);
});

test('portrait phone 360x640: board and main action fit without horizontal scroll', async ({ browser }) => {
  const page = await browser.newPage({ viewport: { width: 360, height: 640 }, hasTouch: true });
  const errors = watchErrors(page);
  await page.goto('/?seed=5');
  await page.click('[data-action=newNight]');
  await page.click('[data-action=startNight][data-arg=calm]');
  await page.click('[data-action=pickStart] >> nth=0');
  await page.click('[data-action=mode][data-arg=wide]');
  await page.click('[data-action=tutSkip]');
  const canvas = await page.locator('.board-host canvas').boundingBox();
  expect(canvas?.width ?? 0).toBeGreaterThan(200);
  expect((canvas?.x ?? -1) >= 0 && (canvas?.x ?? 0) + (canvas?.width ?? 0) <= 360).toBe(true);
  const shake = page.locator('[data-action=shake]');
  await shake.scrollIntoViewIfNeeded();
  const box = await shake.boundingBox();
  expect(box?.height ?? 0).toBeGreaterThanOrEqual(44);
  await shake.tap();
  await expect(page.locator('[data-testid=shakes]')).toContainText('4');
  const scrollW = await page.evaluate(() => document.documentElement.scrollWidth);
  expect(scrollW).toBeLessThanOrEqual(360);
  expect(errors).toEqual([]);
  await page.close();
});
