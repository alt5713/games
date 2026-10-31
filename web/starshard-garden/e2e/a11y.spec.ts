import { expect, test } from '@playwright/test';
import { SETUP, startRound } from './helpers';

test.beforeEach(async ({ page }) => {
  await page.goto('/?debug');
  await page.waitForFunction(() => (window as any).__sg);
  await page.evaluate(SETUP);
});

test('keyboard only: pick with 2, move with arrows, plant with Enter, Esc puts back', async ({ page }) => {
  await startRound(page);
  await page.evaluate(() => {
    const g = (window as any).__sg.game;
    g.hand = [{ shapeId: 'stem-1', color: 1 }, { shapeId: 'seed-1', color: 3 }, { shapeId: 'sprout-2', color: 4 }];
    (document.activeElement as HTMLElement | null)?.blur();
  });
  await page.keyboard.press('2');
  await expect(page.locator('#sr')).toContainText('2번 별조각');
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('Enter');
  await expect(page.locator('#score')).toHaveText('1');
  const cell = await page.evaluate(() => { const t = (window as any).__t; return (window as any).__sg.game.board.color[t.idx(2, 0)]; });
  expect(cell).toBe(3);
  // Esc puts a picked shard back; Enter then does nothing
  await page.keyboard.press('3');
  await page.keyboard.press('Escape');
  await page.keyboard.press('Enter');
  await expect(page.locator('#score')).toHaveText('1');
  // planting onto an occupied cell is refused with a spoken reason
  await page.keyboard.press('3');
  await page.keyboard.press('Enter');
  await expect(page.locator('#sr')).toContainText('놓을 수 없어요');
});

test('the garden canvas is focusable and described for screen readers', async ({ page }) => {
  await startRound(page);
  const info = await page.evaluate(() => {
    const c = document.getElementById('stage')!;
    return { tab: c.tabIndex, label: c.getAttribute('aria-label'), help: document.getElementById(c.getAttribute('aria-describedby')!)?.textContent };
  });
  expect(info.tab).toBe(0);
  expect(info.label).toContain('별조각 정원');
  expect(info.help).toContain('Enter');
});

test('large text and reduce motion settings apply immediately and persist', async ({ page }) => {
  const before = await page.getByTestId('play').evaluate((b) => parseFloat(getComputedStyle(b).fontSize));
  await page.getByTestId('settings').click();
  await page.getByTestId('large-text').click();
  await page.getByTestId('motion').click();
  await page.getByTestId('settings-back').click();
  const after = await page.getByTestId('play').evaluate((b) => parseFloat(getComputedStyle(b).fontSize));
  expect(after).toBeGreaterThan(before * 1.2);
  expect(await page.evaluate(() => document.documentElement.className)).toMatch(/large-text.*reduce-motion|reduce-motion.*large-text/);
  await page.reload();
  await page.waitForFunction(() => (window as any).__sg);
  expect(await page.evaluate(() => JSON.parse(localStorage.getItem('starroad.starshard-garden')!).settings)).toMatchObject({ largeText: true, reduceMotion: true });
  expect(await page.evaluate(() => document.documentElement.classList.contains('large-text'))).toBe(true);
});
