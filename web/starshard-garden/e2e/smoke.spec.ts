import { expect, test } from '@playwright/test';
import { SETUP, mouseDrag, startRound } from './helpers';

test.beforeEach(async ({ page }) => {
  await page.goto('/?debug');
  await page.waitForFunction(() => (window as unknown as { __sg?: unknown }).__sg);
  await page.evaluate(SETUP);
});

test('drag a shard from the tray onto the garden', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await startRound(page);
  await expect(page.locator('#score')).toHaveText('0');
  const { from, to } = await page.evaluate(() => {
    const t = (window as any).__t;
    (window as any).__sg.game.hand[0] = { shapeId: 'sprout-1', color: 2 };
    return { from: t.slot(0), to: t.center(t.idx(0, 0)) };
  });
  await mouseDrag(page, from, to);
  await expect(page.locator('#score')).toHaveText('2');
  const st = await page.evaluate(() => {
    const g = (window as any).__sg.game;
    return { slot0: g.hand[0], filled: Array.from(g.board.color as Uint8Array).filter((c) => c).length };
  });
  expect(st.slot0).toBeNull();
  expect(st.filled).toBe(2);
  expect(errors).toEqual([]);
});

test('dropping outside the garden returns the shard to the tray', async ({ page }) => {
  await startRound(page);
  const from = await page.evaluate(() => (window as any).__t.slot(1));
  await mouseDrag(page, from, { x: 5, y: 5 });
  await expect(page.locator('#score')).toHaveText('0');
  expect(await page.evaluate(() => (window as any).__sg.game.hand[1] !== null)).toBe(true);
});

test('touch drag works with the finger offset', async ({ browser }) => {
  const ctx = await browser.newContext({ hasTouch: true, viewport: { width: 405, height: 720 }, locale: 'ko-KR' });
  const page = await ctx.newPage();
  await page.goto('/?debug');
  await page.waitForFunction(() => (window as any).__sg);
  await page.evaluate(SETUP);
  await startRound(page);
  const { from, to } = await page.evaluate(() => {
    const t = (window as any).__t;
    const l = (window as any).__sg.view.layout;
    (window as any).__sg.game.hand[0] = { shapeId: 'seed-1', color: 4 };
    const c = t.center(t.idx(0, 0));
    return { from: t.slot(0), to: { x: c.x, y: c.y + l.cell * 2.6 } };
  });
  const cdp = await ctx.newCDPSession(page);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: from.x, y: from.y }] });
  for (let i = 1; i <= 12; i++) {
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: from.x + ((to.x - from.x) * i) / 12, y: from.y + ((to.y - from.y) * i) / 12 }] });
  }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await expect(page.locator('#score')).toHaveText('1');
  expect(await page.evaluate(() => { const t = (window as any).__t; return (window as any).__sg.game.board.color[t.idx(0, 0)]; })).toBe(4);
  await ctx.close();
});

test('completing a row blooms (개화) and clears it', async ({ page }) => {
  await startRound(page);
  const { from, to, row } = await page.evaluate(() => {
    const t = (window as any).__t;
    const g = (window as any).__sg.game;
    const row = [0, 1, 2, 3, 4].map((q) => t.idx(q, -4));
    row.slice(1).forEach((i: number, k: number) => { g.board.color[i] = (k % 2) + 1; g.board.owner[i] = 100 + k; });
    g.hand[0] = { shapeId: 'seed-1', color: 5 };
    return { from: t.slot(0), to: t.center(row[0]), row };
  });
  await mouseDrag(page, from, to);
  await expect(page.locator('#score')).toHaveText(String(1 + 10 + 2 * 5));
  const colors = await page.evaluate((r) => r.map((i: number) => (window as any).__sg.game.board.color[i]), row);
  expect(colors).toEqual([0, 0, 0, 0, 0]);
  await expect(page.locator('#sr')).toContainText('개화');
});

test('night end shows the result card, then play again starts a fresh round', async ({ page }) => {
  await startRound(page);
  const { from, to } = await page.evaluate(() => {
    const t = (window as any).__t;
    const g = (window as any).__sg.game;
    const hole = (c: { q: number; r: number }) => (((c.q - c.r) % 3) + 3) % 3 === 0;
    t.cells.forEach((c: any, i: number) => { g.board.color[i] = hole(c) ? 0 : (i % 3) + 1; g.board.owner[i] = hole(c) ? 0 : i + 1; });
    const lineHoles = (c: any, f: (d: any) => number) => t.cells.filter((d: any) => f(d) === f(c) && hole(d)).length;
    const tgt = t.cells.findIndex((c: any) => hole(c) && lineHoles(c, (d) => d.r) > 1 && lineHoles(c, (d) => d.q) > 1 && lineHoles(c, (d) => -d.q - d.r) > 1);
    g.hand = [{ shapeId: 'seed-1', color: 4 }, { shapeId: 'longstem-1', color: 2 }, { shapeId: 'longstem-2', color: 2 }];
    return { from: t.slot(0), to: t.center(tgt) };
  });
  await mouseDrag(page, from, to);
  await expect(page.getByTestId('night-end')).toBeVisible();
  await expect(page.getByTestId('final-score')).toHaveText('1');
  await expect(page.getByTestId('new-best')).toBeVisible();
  await expect(page.getByTestId('continue')).toBeVisible();
  await page.getByTestId('again').click();
  await expect(page.locator('#score')).toHaveText('0');
  const fresh = await page.evaluate(() => {
    const g = (window as any).__sg.game;
    return { over: g.over, filled: Array.from(g.board.color as Uint8Array).filter((c) => c).length, hand: g.hand.filter(Boolean).length };
  });
  expect(fresh).toEqual({ over: false, filled: 0, hand: 3 });
  // best record persisted
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.starshard-garden')!).best)).toBe(1);
});

test('continue with a (mock) rewarded ad clears the centre once', async ({ page }) => {
  await startRound(page);
  await page.evaluate(() => {
    const app = (window as any).__sg;
    app.services.ads.durationMs = 50;
    const g = app.game;
    g.board.color.fill(1);
    g.hand = [{ shapeId: 'longstem-1', color: 2 }, null, null];
    g.over = true;
    app.onNightOver();
  });
  await page.getByTestId('continue').click();
  await page.getByTestId('ad-reward').click();
  await expect(page.getByTestId('night-end')).toBeHidden();
  const st = await page.evaluate(() => { const g = (window as any).__sg.game; return { over: g.over, continued: g.continued }; });
  expect(st).toEqual({ over: false, continued: true });
});

test("today's garden deals the same shards on every load", async ({ page }) => {
  await startRound(page, 'daily');
  const a = await page.evaluate(() => JSON.stringify((window as any).__sg.game.hand));
  await expect(page.getByTestId('hint-btn')).toHaveCount(0);
  await page.reload();
  await page.waitForFunction(() => (window as any).__sg);
  await page.getByTestId('daily').click();
  const b = await page.evaluate(() => JSON.stringify((window as any).__sg.game.hand));
  expect(b).toBe(a);
});

test('codex, shop and settings screens open and close', async ({ page }) => {
  await page.getByTestId('codex').click();
  await expect(page.getByTestId('codex-c1-t1')).toBeVisible();
  await page.getByTestId('codex-back').click();
  await page.getByTestId('shop').click();
  await expect(page.getByTestId('buy-ad_free')).toBeVisible();
  await page.getByTestId('shop-back').click();
  await page.getByTestId('settings').click();
  await page.getByTestId('lang').click();
  await expect(page.getByTestId('lang')).toHaveText('English');
  await page.getByTestId('settings-back').click();
  await expect(page.getByTestId('play')).toContainText('Tend the Garden');
});
