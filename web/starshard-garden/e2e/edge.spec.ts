import { expect, test } from '@playwright/test';
import { SETUP, startRound } from './helpers';

test.beforeEach(async ({ page }) => {
  await page.goto('/?debug');
  await page.waitForFunction(() => (window as any).__sg);
  await page.evaluate(SETUP);
});

/** Presses on a tray slot and moves a little, leaving the drag in progress. */
async function beginDrag(page: import('@playwright/test').Page, slot = 0) {
  const from = await page.evaluate((s) => (window as any).__t.slot(s), slot);
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move(from.x, from.y - 60);
  await page.mouse.move(from.x, from.y - 120);
  expect(await page.evaluate(() => (window as any).__sg.view.drag !== null)).toBe(true);
}

test('rotating the phone mid-drag returns the shard and shows a portrait hint', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await startRound(page);
  await beginDrag(page);
  await page.setViewportSize({ width: 720, height: 405 });
  await expect.poll(() => page.evaluate(() => (window as any).__sg.view.drag)).toBeNull();
  await page.mouse.up();
  await expect(page.locator('#score')).toHaveText('0');
  expect(await page.evaluate(() => (window as any).__sg.game.hand[0] !== null)).toBe(true);
  await expect(page.locator('#toast')).toContainText('세로 화면');
  await page.setViewportSize({ width: 405, height: 720 });
  expect(errors).toEqual([]);
});

test('switching tabs cancels the drag, pauses drawing and resumes on return', async ({ page }) => {
  await startRound(page);
  await beginDrag(page, 1);
  const hide = (hidden: boolean) =>
    page.evaluate((h) => {
      Object.defineProperty(document, 'hidden', { configurable: true, get: () => h });
      document.dispatchEvent(new Event('visibilitychange'));
    }, hidden);
  await hide(true);
  expect(await page.evaluate(() => ({ drag: (window as any).__sg.view.drag, running: (window as any).__sg.view.isRunning }))).toEqual({ drag: null, running: false });
  await page.mouse.up();
  await hide(false);
  expect(await page.evaluate(() => (window as any).__sg.view.isRunning)).toBe(true);
  expect(await page.evaluate(() => (window as any).__sg.game.hand[1] !== null)).toBe(true);
});

test('a damaged save is backed up and the game starts fresh with a notice', async ({ page }) => {
  // Damage the save before the app boots (a running app would rewrite it on pagehide).
  await page.addInitScript(() => {
    if (sessionStorage.getItem('damaged')) return;
    sessionStorage.setItem('damaged', '1');
    localStorage.setItem('starroad.starshard-garden', '{"v":2,"best":');
  });
  await page.reload();
  await page.waitForFunction(() => (window as any).__sg);
  await expect(page.locator('#toast')).toContainText('새로 시작');
  await expect(page.getByTestId('play')).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem('starroad.starshard-garden:corrupt'))).toBe('{"v":2,"best":');
});

test('picking up a shard that has no room makes Momo say so (and nothing breaks)', async ({ page }) => {
  await startRound(page);
  await page.evaluate(() => {
    const g = (window as any).__sg.game;
    g.board.color.fill(1);
    g.board.color[0] = 0;
    g.hand = [{ shapeId: 'longstem-1', color: 2 }, { shapeId: 'seed-1', color: 3 }, null];
  });
  await beginDrag(page, 0);
  await page.mouse.up();
  expect(await page.evaluate(() => (window as any).__sg.momo.speech)).toContain('놓을 곳이 없어요');
  await expect(page.locator('#score')).toHaveText('0');
});
