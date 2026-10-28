import { expect, test, type Page } from '@playwright/test';

/* eslint-disable @typescript-eslint/no-explicit-any */
type Win = Window & { __game: any; __md: any };
const GW = 540;
const GH = 960;

async function at(page: Page, x: number, y: number) {
  const box = (await page.locator('canvas').boundingBox())!;
  return { x: box.x + (x / GW) * box.width, y: box.y + (y / GH) * box.height };
}
async function tap(page: Page, x: number, y: number) {
  const p = await at(page, x, y);
  await page.mouse.click(p.x, p.y);
}
const md = <T>(page: Page, fn: (m: any) => T) => page.evaluate(`(${fn.toString()})(window.__md)`) as Promise<T>;
const scene = (page: Page) => page.evaluate(() => (window as unknown as Win).__game.scene.getScenes(true).map((s: any) => s.scene.key).join(','));

async function startChapter1(page: Page) {
  await page.goto('/?debug=1');
  await expect.poll(() => scene(page)).toBe('Menu');
  await tap(page, GW / 2, 296);
  await expect.poll(() => scene(page)).toBe('Game');
  await expect.poll(() => page.evaluate(() => !!(window as unknown as Win).__md?.sim)).toBe(true);
}

/** Place two matching units and return their pixel centers. */
async function pair(page: Page) {
  return page.evaluate(() => {
    const s = (window as unknown as Win).__md.sim;
    const free = s.emptySlots();
    const a = s.placeUnit('beat', 3, free[0]);
    const b = s.placeUnit('beat', 3, free[1]);
    return [a, b].map((u: any) => ({ x: 18 + (u.col + 0.5) * 72, y: 128 + (u.row + 0.5) * 72, id: u.id }));
  });
}

test('tab hidden: run pauses, stays paused after return, drag in progress is cancelled', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await startChapter1(page);
  const [a, b] = await pair(page);
  await page.waitForTimeout(150);
  const from = await at(page, a.x, a.y);
  const to = await at(page, b.x, b.y);
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move(to.x, to.y, { steps: 6 });
  // the app goes to the background mid-drag
  await page.evaluate(() => (window as unknown as Win).__game.events.emit('hidden'));
  await page.mouse.up();
  expect(await md(page, (m) => m.paused)).toBe(true);
  expect(await page.evaluate((id) => (window as unknown as Win).__md.sim.units.find((u: any) => u.id === id)?.tier, b.id)).toBe(3); // no merge
  const tick = await md(page, (m) => m.sim.tick);
  await page.evaluate(() => (window as unknown as Win).__game.events.emit('visible'));
  await page.waitForTimeout(400);
  expect(await md(page, (m) => m.sim.tick)).toBe(tick); // still paused until the player resumes
  await tap(page, GW / 2, 460); // resume
  await expect.poll(() => md(page, (m) => m.sim.tick)).toBeGreaterThan(tick);
  expect(errors).toEqual([]);
});

test('2x speed survives pause/resume and runs exactly twice as many ticks', async ({ page }) => {
  await startChapter1(page);
  await tap(page, 400, 92); // 2x
  await tap(page, 494, 92); // pause
  const t0 = await md(page, (m) => m.sim.tick);
  await page.waitForTimeout(300);
  expect(await md(page, (m) => m.sim.tick)).toBe(t0);
  await tap(page, GW / 2, 460);
  expect(await md(page, (m) => m.speed)).toBe(2);
  // Drive the scene's own update() with 60 synthetic 1/60s frames (headless frame pacing is too uneven to time).
  const drive = () => md(page, (m) => {
    const t0 = m.sim.tick;
    for (let i = 0; i < 60; i++) m.update(0, 1000 / 60);
    return m.sim.tick - t0;
  });
  expect(await drive()).toBe(120);
  await tap(page, 400, 92); // back to 1x
  expect(await drive()).toBe(60);
});

test('restart from the pause menu starts a fresh run and records the old one', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await startChapter1(page);
  await page.evaluate(() => (window as unknown as Win).__md.sim.placeUnit('spark', 5, (window as unknown as Win).__md.sim.emptySlots()[0]));
  const oldSim = await md(page, (m) => m.sim.rng.state);
  await tap(page, 494, 92);
  await tap(page, GW / 2, 670); // restart
  await expect.poll(() => md(page, (m) => m.sim.units.length)).toBe(0);
  expect(await md(page, (m) => m.sim.rng.state)).not.toBe(oldSim);
  expect(await md(page, (m) => [m.paused, m.speed, m.sim.phase])).toEqual([false, 1, 'prep']);
  const save = await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save')!));
  expect(save.stats.runs).toBe(1);
  // the restarted scene is fully interactive
  await tap(page, 170, 880);
  await expect.poll(() => md(page, (m) => m.sim.units.length)).toBe(1);
  expect(errors).toEqual([]);
});

test.describe('phone rotation', () => {
  test.use({ hasTouch: true, isMobile: true, viewport: { width: 390, height: 844 } });

  test('landscape shows a hint and holds the run; portrait releases it', async ({ page }) => {
    const errors: string[] = [];
    page.on('pageerror', (e) => errors.push(e.message));
    await page.goto('/?debug=1');
    await expect.poll(() => scene(page)).toBe('Menu');
    await page.evaluate(() => (window as unknown as Win).__game.scene.start('Game', { chapter: 0 }));
    await expect.poll(() => page.evaluate(() => !!(window as unknown as Win).__md?.sim)).toBe(true);
    await expect(page.locator('#rotate')).toBeHidden();
    await page.setViewportSize({ width: 844, height: 390 });
    await expect(page.locator('#rotate')).toBeVisible();
    await expect.poll(() => md(page, (m) => m.clock.has('rotate'))).toBe(true);
    const tick = await md(page, (m) => m.sim.tick);
    await page.waitForTimeout(300);
    expect(await md(page, (m) => m.sim.tick)).toBe(tick);
    await page.setViewportSize({ width: 390, height: 844 });
    await expect(page.locator('#rotate')).toBeHidden();
    await expect.poll(() => md(page, (m) => m.clock.has('rotate'))).toBe(false);
    expect(await md(page, (m) => m.paused)).toBe(true); // pause menu stays until the player resumes
    await page.evaluate(() => (window as unknown as Win).__md.closeOverlay());
    await expect.poll(() => md(page, (m) => m.sim.tick)).toBeGreaterThan(tick);
    expect(errors).toEqual([]);
  });
});
