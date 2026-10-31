import { expect, test, type Page } from '@playwright/test';
import { SETUP, startRound } from './helpers';

test.use({ viewport: { width: 360, height: 640 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });

test.beforeEach(async ({ page }) => {
  await page.goto('/?debug');
  await page.waitForFunction(() => (window as any).__sg);
  await page.evaluate(SETUP);
});

/** Every visible button is at least 44px tall and fully inside the 360px viewport. */
async function checkButtons(page: Page) {
  await page.waitForTimeout(300); // let the screen's pop-in scale animation finish
  const bad = await page.evaluate(() =>
    [...document.querySelectorAll('button')]
      .filter((b) => b.offsetParent !== null)
      .map((b) => ({ id: b.dataset.testid ?? b.textContent, r: b.getBoundingClientRect() }))
      .filter(({ r }) => r.height < 44 || r.left < -0.5 || r.right > window.innerWidth + 0.5)
      .map(({ id, r }) => `${id}: ${Math.round(r.left)}..${Math.round(r.right)} h${Math.round(r.height)}`),
  );
  expect(bad).toEqual([]);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(360);
}

test('360px menu: no sideways scroll, every button is thumb-sized', async ({ page }) => {
  await checkButtons(page);
  await page.getByTestId('settings').click();
  await checkButtons(page);
});

test('360px tutorial banner and in-game HUD fit; the whole garden is on screen', async ({ page }) => {
  await page.getByTestId('play').click();
  const banner = await page.getByTestId('tutorial').boundingBox();
  expect(banner!.x).toBeGreaterThanOrEqual(0);
  expect(banner!.x + banner!.width).toBeLessThanOrEqual(360);
  await page.getByTestId('tutorial-skip').click();
  await checkButtons(page);
  const fit = await page.evaluate(() => {
    const l = (window as any).__sg.view.layout;
    const halfW = l.cell * Math.sqrt(3) * 4.5;
    const halfH = l.cell * 6.5;
    return {
      left: l.boardCx - halfW, right: l.boardCx + halfW, top: l.boardCy - halfH, bottom: l.boardCy + halfH,
      hud: l.hudHeight, tray: l.tray.y, trayBottom: l.tray.y + l.tray.h, cell: l.cell,
    };
  });
  expect(fit.left).toBeGreaterThanOrEqual(0);
  expect(fit.right).toBeLessThanOrEqual(360);
  expect(fit.top).toBeGreaterThanOrEqual(fit.hud - 4);
  expect(fit.bottom).toBeLessThanOrEqual(fit.tray);
  expect(fit.trayBottom).toBeLessThanOrEqual(640);
  expect(fit.cell).toBeGreaterThan(14); // cells stay big enough to aim at with a finger
});

test('360px touch drag plants a shard', async ({ page }) => {
  await startRound(page);
  const { from, to } = await page.evaluate(() => {
    const t = (window as any).__t;
    const l = (window as any).__sg.view.layout;
    (window as any).__sg.game.hand[2] = { shapeId: 'seed-1', color: 1 };
    const c = t.center(t.idx(2, 1));
    return { from: t.slot(2), to: { x: c.x, y: c.y + l.cell * 2.6 } };
  });
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: from.x, y: from.y }] });
  for (let i = 1; i <= 10; i++) {
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: from.x + ((to.x - from.x) * i) / 10, y: from.y + ((to.y - from.y) * i) / 10 }] });
  }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await expect(page.locator('#score')).toHaveText('1');
});

test('360px result card fits and its buttons are reachable', async ({ page }) => {
  await startRound(page);
  await page.evaluate(() => {
    const app = (window as any).__sg;
    app.game.board.color.fill(1);
    app.game.hand = [{ shapeId: 'longstem-1', color: 2 }, null, null];
    app.game.over = true;
    app.finishRound();
  });
  await expect(page.getByTestId('night-end')).toBeVisible();
  await page.getByTestId('again').scrollIntoViewIfNeeded();
  await expect(page.getByTestId('again')).toBeInViewport();
  await checkButtons(page);
});
