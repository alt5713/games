import { expect, test, type Page } from '@playwright/test';
import { activeScene, collectErrors, md, type Win } from './helpers';

/* eslint-disable @typescript-eslint/no-explicit-any */
const MIN_TOUCH = 66; // game px: ~44 CSS px on a 360px-wide phone

/** Collect undersized touch targets and off-screen text in the active scenes. */
async function audit(page: Page) {
  return page.evaluate((min) => {
    const g = (window as unknown as Win).__game;
    const small: string[] = [];
    const overflow: string[] = [];
    const visit = (o: any, sx: number, sy: number) => {
      const scaleX = sx * (o.scaleX ?? 1);
      const scaleY = sy * (o.scaleY ?? 1);
      if (o.visible === false) return;
      if (o.input?.enabled) {
        const w = (o.input.hitArea?.width ?? o.width) * scaleX;
        const h = (o.input.hitArea?.height ?? o.height) * scaleY;
        if (Math.min(w, h) < min - 0.5) small.push(`${o.name || o.type} ${Math.round(w)}x${Math.round(h)}`);
      }
      if (o.type === 'Text' && o.text && o.alpha > 0) {
        const b = o.getBounds();
        if (b.x < -1 || b.right > 541 || b.y < -1 || b.bottom > 961) overflow.push(`"${o.text.slice(0, 30)}" [${Math.round(b.x)},${Math.round(b.right)}]`);
      }
      if (o.list) for (const c of o.list) visit(c, scaleX, scaleY);
    };
    for (const s of g.scene.getScenes(true)) for (const o of s.children.list) visit(o, 1, 1);
    return { small, overflow };
  }, MIN_TOUCH);
}

const go = (page: Page, key: string, data?: unknown) =>
  page.evaluate(([k, d]) => (window as unknown as Win).__game.scene.getScenes(true)[0].scene.start(k, d), [key, data] as const);

test.use({ viewport: { width: 360, height: 640 } });

for (const lang of ['ko', 'en'] as const) {
  test(`touch targets >= 44 CSS px and no text overflow (${lang})`, async ({ page }) => {
    const errors = collectErrors(page);
    await page.goto('/?debug=1');
    await expect.poll(() => activeScene(page)).toBe('Menu');
    await page.evaluate((l) => {
      const g = (window as unknown as Win).__game;
      // switch language through the real settings path
      g.scene.getScene('Menu').scene.start('Settings');
      return l;
    }, lang);
    await expect.poll(() => activeScene(page)).toBe('Settings');
    const current = await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? '{}').settings?.lang ?? null);
    const langNow = await page.evaluate(() => document.documentElement.lang);
    void langNow;
    if ((current ?? 'en') !== lang) {
      // the language button toggles ko <-> en
      await page.evaluate(() => {
        const s = (window as unknown as Win).__game.scene.getScene('Settings');
        const btn = s.children.getByName('lang');
        btn.emit('pointerdown');
        btn.emit('pointerup');
      });
    }
    const results: Record<string, { small: string[]; overflow: string[] }> = {};
    for (const [key, data] of [['Menu'], ['Settings'], ['Meta'], ['Shop'], ['Achievements'], ['Result', { win: true, chapter: 0, wave: 10, kills: 120, maxTier: 5, shards: 70, achievements: ['firstWin', 'perfect'] }]] as [string, unknown?][]) {
      await go(page, key, data);
      await expect.poll(() => activeScene(page)).toBe(key);
      await page.waitForTimeout(700);
      results[key] = await audit(page);
    }
    // daily popup
    await go(page, 'Menu');
    await expect.poll(() => activeScene(page)).toBe('Menu');
    await page.evaluate(() => (window as unknown as Win).__game.scene.getScene('Menu').openDaily());
    results.Daily = await audit(page);
    // in-game: HUD, tutorial bubble, pause menu, card offer with reroll + ad button
    await go(page, 'Game', { chapter: 0 });
    await expect.poll(() => page.evaluate(() => !!(window as unknown as Win).__md?.sim)).toBe(true);
    await page.waitForTimeout(500);
    results.Game = await audit(page);
    await md(page, (m) => m.openPause());
    results.Pause = await audit(page);
    await md(page, (m) => {
      m.closeOverlay();
      m.skipTutorial();
      m.sim.rerolls = 1;
      m.sim.lastWaveBonus = 20;
      m.sim.phase = 'cardPick';
      m.sim.offers = ['powerChord', 'savings', 'headliner'];
      m.openCards(m.sim.offers);
    });
    await page.waitForTimeout(500);
    results.Cards = await audit(page);
    for (const [k, r] of Object.entries(results)) {
      expect(r.small, `${k} small targets`).toEqual([]);
      expect(r.overflow, `${k} text overflow`).toEqual([]);
    }
    expect(errors).toEqual([]);
  });
}

test('settings: color-blind, reduce motion and sound toggles persist', async ({ page }) => {
  const errors = collectErrors(page);
  await page.goto('/?debug=1');
  await expect.poll(() => activeScene(page)).toBe('Menu');
  const { tapNamed, readSave } = await import('./helpers');
  await tapNamed(page, 'settings');
  await expect.poll(() => activeScene(page)).toBe('Settings');
  for (const name of ['colorblind', 'reduceMotion', 'sound', 'music']) {
    await tapNamed(page, name);
    await page.waitForTimeout(250);
  }
  const s = (await readSave(page)).settings;
  expect(s).toMatchObject({ colorblind: true, reduceMotion: true, sound: false, music: false });
  expect(errors).toEqual([]);
});
