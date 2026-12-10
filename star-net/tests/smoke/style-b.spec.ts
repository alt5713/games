import { expect, test, type Page } from '@playwright/test';
import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { boardLayout, cellCenter } from '../../src/render/layout.ts';
import { STARS, THEME } from '../../src/content/theme.ts';
import { countNear, decodePng, distinctColours } from './png.ts';

const SHOTS = join(import.meta.dirname, '../../docs/screenshots/style-b');
mkdirSync(SHOTS, { recursive: true });
const TAURI_CSP: string = JSON.parse(readFileSync(join(import.meta.dirname, '../../src-tauri/tauri.conf.json'), 'utf8')).app.security.csp;

function watchErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));
  return errors;
}

async function startNight(page: Page, query: string): Promise<void> {
  await page.goto(`/${query}`);
  await page.click('[data-action=newNight]');
  await page.click('[data-action=startNight][data-arg=calm]');
  await page.click('[data-action=pickStart] >> nth=0');
  await page.click('[data-action=mode][data-arg=wide]');
  const skip = page.locator('[data-action=tutSkip]');
  if (await skip.count()) await skip.click();
}

async function clickCell(page: Page, index: number): Promise<void> {
  const box = await page.locator('.board-host canvas').boundingBox();
  if (!box) throw new Error('no board canvas');
  const { x, y } = cellCenter(boardLayout(box.width, box.height), index);
  await page.mouse.click(box.x + x, box.y + y);
}

async function boardPixels(page: Page) {
  return decodePng(await page.locator('.board-host canvas').screenshot());
}

async function expectBoardDrawn(page: Page): Promise<void> {
  const px = await boardPixels(page);
  expect(px.width).toBeGreaterThan(200);
  expect(distinctColours(px)).toBeGreaterThan(200);
  expect(countNear(px, THEME.wood.base, 30)).toBeGreaterThan(2000);
  const starPixels = Object.values(STARS).reduce((n, s) => n + countNear(px, s.color, 30), 0);
  expect(starPixels).toBeGreaterThan(1500);
}

test('style B screenshots: main, combo, workbench, phone; no console errors', async ({ page, browser }) => {
  test.setTimeout(120_000);
  const errors = watchErrors(page);

  await startNight(page, '?seed=76');
  const app = page.locator('#app');
  for (let i = 0; i < 300; i++) {
    const phase = await app.getAttribute('data-phase');
    const stage = Number((await page.textContent('.cloud-badge'))?.match(/^(\d+)/)?.[1] ?? 0);
    if (phase === 'observe' && stage === 3 && (await page.textContent('.obs-info'))?.includes('2 / 3') && (await page.textContent('[data-testid=shakes]'))?.includes('3')) break;
    if (phase === 'chooseMode') await page.click('[data-action=mode][data-arg=wide]');
    else if (phase === 'choosePromise') await page.click('[data-action=promise] >> nth=1');
    else if (phase === 'observe') await page.click('[data-action=shake]');
    else if (phase === 'deposit') await page.click('[data-action=deposit]');
    else if (phase === 'sealOffer') await page.click('[data-action=seal]');
    else if (phase === 'shop') {
      for (let k = 0; k < 6 && (await page.locator('.thread-slot[data-action=selectThread]').count()) < 4; k++) {
        const buy = page.locator('[data-action=buy]:not([disabled])').first();
        if (!(await buy.count())) break;
        await buy.click();
      }
      await page.click('[data-action=leaveShop]');
    }
  }
  await page.waitForTimeout(2200);
  await expect(page.locator('.cloud-badge')).toContainText('3/8');
  await expect(page.locator('.thread-slot')).toHaveCount(5);
  await expect(page.locator('.thread-slot[data-action=selectThread]')).toHaveCount(4);
  await expect(page.locator('[data-testid=mult]')).toHaveText('x4');
  await expect(page.locator('[data-testid=target]')).toHaveText('160');
  await expectBoardDrawn(page);
  await page.screenshot({ path: join(SHOTS, 'main.png') });

  await startNight(page, '?seed=10');
  await page.click('[data-action=shake]');
  await page.waitForTimeout(920);
  const lines = (await page.locator('.log li').allTextContents()).join(' ');
  expect(lines).toMatch(/실/);
  expect(lines).toMatch(/무리/);
  expect(lines).toMatch(/고리/);
  const px = await boardPixels(page);
  expect(countNear(px, THEME.thread.color, 24)).toBeGreaterThan(1200);
  await page.screenshot({ path: join(SHOTS, 'combo.png') });

  for (let i = 0; i < 80; i++) {
    const phase = await page.getAttribute('#app', 'data-phase');
    if (phase === 'shop' || (await page.getAttribute('#app', 'data-screen')) === 'result') break;
    if (phase === 'sealOffer') await page.click('[data-action=seal]');
    else if (phase === 'chooseMode') await page.click('[data-action=mode][data-arg=wide]');
    else if (phase === 'observe') await page.click('[data-action=shake]');
    else if (phase === 'deposit') await page.click('[data-action=deposit]');
  }
  await page.waitForTimeout(3000);
  await page.screenshot({ path: join(SHOTS, 'shop_or_result.png') });
  expect(errors).toEqual([]);

  const phone = await browser.newPage({ viewport: { width: 360, height: 640 }, hasTouch: true });
  const phoneErrors = watchErrors(phone);
  await startNight(phone, '?seed=42');
  await phone.locator('[data-action=shake]').tap();
  await phone.waitForTimeout(1300);
  await phone.screenshot({ path: join(SHOTS, 'main_mobile_360x640.png') });
  for (const sel of ['.score-card', '.jar-card', '.dew-panel', '[data-action=shake]']) {
    const box = await phone.locator(sel).boundingBox();
    expect(box && box.x >= 0 && box.x + box.width <= 360, sel).toBe(true);
  }
  expect(phoneErrors).toEqual([]);
  await phone.close();
});

test('no character art: the title, coach and result use stars and lanterns only', async ({ page }) => {
  const errors = watchErrors(page);
  await page.goto('/?seed=42');
  await expect(page.locator('.sil')).toHaveCount(0);
  await expect(page.locator('.hoop-art')).toBeVisible();
  await page.click('[data-action=newNight]');
  await page.click('[data-action=startNight][data-arg=calm]');
  await page.click('[data-action=pickStart] >> nth=0');
  await page.click('[data-action=mode][data-arg=deep]');
  await expect(page.locator('.coach .coach-star')).toBeVisible();
  await page.click('[data-action=tutSkip]');
  await page.click('[data-action=openPause]');
  await page.click('[data-action=askGiveUp]');
  await page.click('[data-action=giveUp]');
  await expect(page.locator('[data-testid=result] .result-lantern')).toBeVisible();
  await expect(page.locator('.sil')).toHaveCount(0);
  expect(errors).toEqual([]);
});

test('?renderer=fallback: the Canvas 2D board draws the hoop and stars and takes taps', async ({ page }) => {
  const errors = watchErrors(page);
  await startNight(page, '?seed=42&renderer=fallback');
  await expect(page.locator('.board-host')).toHaveAttribute('data-renderer', 'canvas2d');
  await expectBoardDrawn(page);
  let pinned = false;
  for (const cell of [5, 6, 9, 10]) {
    await clickCell(page, cell);
    if (/^고정 1/.test((await page.textContent('[data-testid=locks]')) ?? '')) {
      pinned = true;
      break;
    }
  }
  expect(pinned).toBe(true);
  await page.click('[data-action=shake]');
  await expect(page.locator('[data-testid=shakes]')).toContainText('4');
  expect(errors).toEqual([]);
});

test('desktop CSP from tauri.conf.json: PixiJS still draws the board, no CSP errors', async ({ page }) => {
  const errors = watchErrors(page);
  await page.route('**/*', async (route) => {
    const res = await route.fetch();
    const headers = { ...res.headers() };
    if (route.request().resourceType() === 'document') headers['content-security-policy'] = TAURI_CSP;
    await route.fulfill({ response: res, headers });
  });
  await page.addInitScript(() => {
    document.addEventListener('securitypolicyviolation', (e) => console.error(`CSP violation: ${e.violatedDirective} ${e.blockedURI}`));
  });
  await startNight(page, '?seed=42');
  await expect(page.locator('.board-host')).toHaveAttribute('data-renderer', /^pixi-/);
  await expectBoardDrawn(page);
  await page.click('[data-action=shake]');
  await expect(page.locator('[data-testid=shakes]')).toContainText('4');
  expect(errors).toEqual([]);
});
