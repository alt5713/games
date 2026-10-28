import { expect, test, type Page } from '@playwright/test';

/* eslint-disable @typescript-eslint/no-explicit-any */
type Win = Window & { __game: any; __md: any };

const GW = 540;
const GH = 960;

/** Convert game coordinates to page coordinates using the canvas box. */
async function at(page: Page, x: number, y: number) {
  const box = (await page.locator('canvas').boundingBox())!;
  return { x: box.x + (x / GW) * box.width, y: box.y + (y / GH) * box.height };
}

async function tap(page: Page, x: number, y: number) {
  const p = await at(page, x, y);
  await page.mouse.click(p.x, p.y);
}

async function activeScene(page: Page): Promise<string> {
  return page.evaluate(() => (window as unknown as Win).__game.scene.getScenes(true).map((s: any) => s.scene.key).join(','));
}

function collectErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  return errors;
}

test('boots to the menu with manifest and icons', async ({ page, request }) => {
  const errors = collectErrors(page);
  await page.goto('/');
  await expect(page.locator('canvas')).toBeVisible();
  await expect.poll(() => activeScene(page)).toBe('Menu');
  const manifest = await (await request.get('/manifest.webmanifest')).json();
  expect(manifest.orientation).toBe('portrait');
  for (const icon of manifest.icons) expect((await request.get('/' + icon.src)).ok()).toBe(true);
  expect(errors).toEqual([]);
});

test('plays a run: summon, drag-merge, speed, pause, wave, card pick, results', async ({ page }) => {
  const errors = collectErrors(page);
  await page.goto('/?debug=1');
  await expect.poll(() => activeScene(page)).toBe('Menu');
  await tap(page, GW / 2, 296); // chapter 1
  await expect.poll(() => activeScene(page)).toBe('Game');

  // summon with the real button (start gold 60, cost 10+)
  for (let i = 0; i < 3; i++) await tap(page, 170, 880);
  await expect.poll(() => page.evaluate(() => (window as unknown as Win).__md.sim.units.length)).toBe(3);

  // drag one unit onto a matching one
  const cells = await page.evaluate(() => {
    const s = (window as unknown as Win).__md.sim;
    const free = s.emptySlots();
    const a = s.placeUnit('chord', 2, free[0]);
    const b = s.placeUnit('chord', 2, free[1]);
    return [a, b].map((u: any) => ({ x: 18 + (u.col + 0.5) * 72, y: 128 + (u.row + 0.5) * 72, id: u.id }));
  });
  const from = await at(page, cells[0].x, cells[0].y);
  const to = await at(page, cells[1].x, cells[1].y);
  await page.waitForTimeout(200);
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move((from.x + to.x) / 2, (from.y + to.y) / 2, { steps: 5 });
  await page.mouse.move(to.x, to.y, { steps: 5 });
  await page.mouse.up();
  await expect.poll(() => page.evaluate((id) => (window as unknown as Win).__md.sim.units.find((u: any) => u.id === id)?.tier, cells[1].id)).toBe(3);

  // speed toggle and pause/resume
  await tap(page, 400, 92);
  expect(await page.evaluate(() => (window as unknown as Win).__md.speed)).toBe(2);
  await tap(page, 494, 92);
  expect(await page.evaluate(() => (window as unknown as Win).__md.paused)).toBe(true);
  await tap(page, GW / 2, 460);
  expect(await page.evaluate(() => (window as unknown as Win).__md.paused)).toBe(false);

  // strong guard so the first wave clears quickly; time the per-frame game logic while it runs
  await page.evaluate(() => {
    const md = (window as unknown as Win).__md;
    const s = md.sim;
    s.placeUnit('spark', 6, s.emptySlots()[0]);
    const orig = md.sys.sceneUpdate;
    const stats = { total: 0, frames: 0, worst: 0 };
    (window as any).__frameStats = stats;
    md.sys.sceneUpdate = function (this: unknown, t: number, d: number) {
      const t0 = performance.now();
      orig.call(this, t, d);
      const dt = performance.now() - t0;
      stats.total += dt;
      stats.frames++;
      stats.worst = Math.max(stats.worst, dt);
    };
  });
  await tap(page, 420, 880);
  await expect.poll(() => page.evaluate(() => (window as unknown as Win).__md.sim.phase), { timeout: 40_000 }).toBe('cardPick');

  // 60fps budget is 16.7ms per frame; game logic must leave most of it to rendering.
  // (Headless CI renders WebGL in software, so raw FPS is only logged, not asserted.)
  const perf = await page.evaluate(() => {
    const s = (window as any).__frameStats;
    return { avgMs: s.total / s.frames, worstMs: s.worst, frames: s.frames, fps: (window as unknown as Win).__game.loop.actualFps };
  });
  console.info('frame logic', JSON.stringify(perf));
  expect(perf.avgMs).toBeLessThan(6);

  await tap(page, GW / 2, 285); // first card
  await expect.poll(() => page.evaluate(() => (window as unknown as Win).__md.sim.phase)).toBe('prep');
  expect(Object.keys(await page.evaluate(() => (window as unknown as Win).__md.sim.cards)).length).toBe(1);

  // give up via pause menu -> results; progress is saved
  await tap(page, 494, 92);
  await tap(page, GW / 2, 570);
  await expect.poll(() => activeScene(page)).toBe('Result');
  const save = await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? 'null'));
  expect(save.version).toBe(3);
  expect(typeof save.sum).toBe("string");
  expect(save.stats.runs).toBe(1);
  expect(save.chapters[0].bestWave).toBe(1);
  expect(save.shards).toBeGreaterThan(0);
  expect(errors).toEqual([]);
});

test('language toggle persists and meta/shop screens open', async ({ page }) => {
  const errors = collectErrors(page);
  await page.goto('/');
  await expect.poll(() => activeScene(page)).toBe('Menu');
  const before = await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? '{}').settings?.lang ?? null);
  await tap(page, 110, 740);
  await expect.poll(() => page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? '{}').settings?.lang)).not.toBe(before);
  await tap(page, 175, 646);
  await expect.poll(() => activeScene(page)).toBe('Meta');
  await tap(page, 70, 50);
  await expect.poll(() => activeScene(page)).toBe('Menu');
  await tap(page, 405, 646);
  await expect.poll(() => activeScene(page)).toBe('Shop');
  await tap(page, 410, 300); // buy "remove ads" (mock)
  await expect.poll(() => page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? '{}').purchases?.removeAds)).toBe(true);
  expect(errors).toEqual([]);
});
