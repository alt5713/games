import { expect, test } from '@playwright/test';
import { activeScene, at, collectErrors, md, readSave, tapNamed } from './helpers';

test('first play: 3-step tutorial with real taps and a drag, then never again', async ({ page }) => {
  const errors = collectErrors(page);
  await page.goto('/?debug=1');
  await expect.poll(() => activeScene(page)).toBe('Menu');
  await tapNamed(page, 'chapter-0');
  await expect.poll(() => activeScene(page)).toBe('Game');
  await expect.poll(() => page.evaluate(() => !!(window as unknown as { __md?: unknown }).__md)).toBe(true);
  expect(await md(page, (m) => m.tutorial.step)).toBe('summon');
  // the prep countdown is held during the tutorial
  const tick0 = await md(page, (m) => m.sim.tick);
  await page.waitForTimeout(500);
  expect(await md(page, (m) => m.sim.tick)).toBe(tick0);

  await tapNamed(page, 'summon');
  await tapNamed(page, 'summon');
  await expect.poll(() => md(page, (m) => m.tutorial.step)).toBe('merge');
  const cells = await md(page, (m) => m.sim.units.map((u: { col: number; row: number; type: string }) => ({ x: 18 + (u.col + 0.5) * 72, y: 128 + (u.row + 0.5) * 72, type: u.type })));
  expect(cells.map((c: { type: string }) => c.type)).toEqual(['beat', 'beat']);
  const from = await at(page, cells[0].x, cells[0].y);
  const to = await at(page, cells[1].x, cells[1].y);
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move(to.x, to.y, { steps: 8 });
  await page.mouse.up();
  await expect.poll(() => md(page, (m) => m.tutorial.step)).toBe('wave');
  await expect.poll(() => md(page, (m) => m.sim.tick)).toBeGreaterThan(tick0); // countdown runs again
  await tapNamed(page, 'wave');
  await expect.poll(() => md(page, (m) => m.tutorial.step)).toBe('done');
  expect((await readSave(page)).tutorialDone).toBe(true);

  // next run: no tutorial
  await md(page, (m) => m.scene.restart({ chapter: 0 }));
  await expect.poll(() => md(page, (m) => m.tutorial?.step)).toBe('done');
  expect(errors).toEqual([]);
});

test('daily reward: claim once, then disabled; achievements screen lists 10', async ({ page }) => {
  const errors = collectErrors(page);
  await page.goto('/?debug=1');
  await expect.poll(() => activeScene(page)).toBe('Menu');
  await tapNamed(page, 'daily');
  await tapNamed(page, 'daily-claim');
  await expect.poll(async () => (await readSave(page))?.shards).toBe(10);
  const save = await readSave(page);
  expect(save.daily.streak).toBe(1);
  // claiming again the same day does nothing
  await tapNamed(page, 'daily');
  await tapNamed(page, 'daily-claim');
  await page.waitForTimeout(300);
  expect((await readSave(page)).shards).toBe(10);
  await tapNamed(page, 'daily-close');

  await tapNamed(page, 'achievements');
  await expect.poll(() => activeScene(page)).toBe('Achievements');
  const rows = await page.evaluate(() => {
    const g = (window as unknown as { __game: { scene: { getScene: (k: string) => { children: { list: { type: string; text?: string }[] } } } } }).__game;
    return g.scene.getScene('Achievements').children.list.filter((o) => o.type === 'Text' && (o.text === '☆' || o.text === '★')).length;
  });
  expect(rows).toBe(10);
  await tapNamed(page, 'back');
  await expect.poll(() => activeScene(page)).toBe('Menu');
  expect(errors).toEqual([]);
});
