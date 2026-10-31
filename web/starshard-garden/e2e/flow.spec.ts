import { readFileSync } from 'node:fs';
import { expect, test } from '@playwright/test';
import { SETUP, mouseDrag } from './helpers';

/**
 * The whole first session, the way a new player meets it:
 * menu → tutorial (3 guided drags) → real round → plant → row bloom → night end →
 * result + share card → play again. Real mouse drags throughout; debug hooks are only
 * used to prepare board states that would otherwise take minutes to reach.
 */
test('main flow: start → tutorial → plant → bloom → night end → result & share card → restart', async ({ page }) => {
  test.setTimeout(90_000);
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto('/?debug');
  await page.waitForFunction(() => (window as any).__sg);
  await page.evaluate(SETUP);

  // 1. start: the first round opens the tutorial instead
  await page.getByTestId('play').click();
  await expect(page.getByTestId('tutorial')).toBeVisible();
  await expect(page.getByTestId('tutorial-skip')).toBeVisible();

  // 2. tutorial: follow the finger three times
  const texts = ['끌어 와요', '꽃이 피어요', '별자리가 반짝여요'];
  for (const [k, text] of texts.entries()) {
    await expect(page.getByTestId('tutorial-text')).toContainText(text);
    const f = await page.evaluate(() => (window as any).__sg.tutorialFinger());
    expect(f, `finger shown in step ${k + 1}`).not.toBeNull();
    await mouseDrag(page, f.from, f.to, 16);
    await expect.poll(() => page.evaluate(() => (window as any).__sg.tutorial?.waiting ?? true)).toBe(true);
  }
  await expect(page.getByTestId('tutorial-start')).toBeVisible();
  await page.getByTestId('tutorial-start').click();

  // 3. the real round starts (tutorial is remembered and the score is fresh)
  await expect(page.locator('#score')).toHaveText('0');
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.starshard-garden')!).settings.tutorialDone)).toBe(true);

  // 4. plant a shard with a real drag
  const plant = await page.evaluate(() => {
    const t = (window as any).__t;
    (window as any).__sg.game.hand[0] = { shapeId: 'seed-1', color: 1 };
    return { from: t.slot(0), to: t.center(t.idx(-2, 2)) };
  });
  await mouseDrag(page, plant.from, plant.to);
  await expect(page.locator('#score')).toHaveText('1');

  // 5. bloom: complete the top row
  const bloom = await page.evaluate(() => {
    const t = (window as any).__t;
    const g = (window as any).__sg.game;
    const row = [0, 1, 2, 3, 4].map((q) => t.idx(q, -4));
    row.slice(1).forEach((i: number, k: number) => { g.board.color[i] = (k % 2) + 2; g.board.owner[i] = 500 + k; });
    g.hand[1] = { shapeId: 'seed-1', color: 5 };
    return { from: t.slot(1), to: t.center(row[0]), row };
  });
  await mouseDrag(page, bloom.from, bloom.to);
  await expect(page.locator('#sr')).toContainText('개화');
  await expect(page.locator('#score')).toHaveText(String(1 + 1 + 10 + 2 * 5));
  expect(await page.evaluate((r) => r.map((i: number) => (window as any).__sg.game.board.color[i]), bloom.row)).toEqual([0, 0, 0, 0, 0]);

  // 6. night end: fill the garden so the last shard leaves no room
  const last = await page.evaluate(() => {
    const t = (window as any).__t;
    const g = (window as any).__sg.game;
    const hole = (c: { q: number; r: number }) => (((c.q - c.r) % 3) + 3) % 3 === 0;
    t.cells.forEach((c: any, i: number) => { g.board.color[i] = hole(c) ? 0 : (i % 3) + 1; g.board.owner[i] = hole(c) ? 0 : i + 1; g.board.lit[i] = 0; });
    const lineHoles = (c: any, f: (d: any) => number) => t.cells.filter((d: any) => f(d) === f(c) && hole(d)).length;
    const tgt = t.cells.findIndex((c: any) => hole(c) && lineHoles(c, (d) => d.r) > 1 && lineHoles(c, (d) => d.q) > 1 && lineHoles(c, (d) => -d.q - d.r) > 1);
    g.hand = [{ shapeId: 'seed-1', color: 4 }, { shapeId: 'longstem-1', color: 2 }, { shapeId: 'petal-1', color: 2 }];
    return { from: t.slot(0), to: t.center(tgt) };
  });
  await mouseDrag(page, last.from, last.to);

  // 7. result card
  await expect(page.getByTestId('night-end')).toBeVisible();
  await expect(page.getByTestId('final-score')).toHaveText('23');
  await expect(page.getByTestId('new-best')).toBeVisible();
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.starshard-garden')!).best)).toBe(23);

  // 8. share card: a 720×960 PNG is produced (download fallback in headless)
  const [download] = await Promise.all([page.waitForEvent('download'), page.getByTestId('share').click()]);
  expect(download.suggestedFilename()).toMatch(/^starshard-garden-\d{4}-\d{2}-\d{2}-23\.png$/);
  const png = readFileSync((await download.path())!);
  expect(png.subarray(1, 4).toString()).toBe('PNG');
  expect([png.readUInt32BE(16), png.readUInt32BE(20)]).toEqual([720, 960]);
  await expect(page.locator('#toast')).toContainText('결과 카드');

  // 9. restart: a fresh round, no tutorial this time
  await page.getByTestId('again').click();
  await expect(page.getByTestId('tutorial')).toHaveCount(0);
  await expect(page.locator('#score')).toHaveText('0');
  const fresh = await page.evaluate(() => {
    const g = (window as any).__sg.game;
    return { over: g.over, filled: Array.from(g.board.color as Uint8Array).filter((c) => c).length, hand: g.hand.filter(Boolean).length };
  });
  expect(fresh).toEqual({ over: false, filled: 0, hand: 3 });
  expect(errors).toEqual([]);
});
