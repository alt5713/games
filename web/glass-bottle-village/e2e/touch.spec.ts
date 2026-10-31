import { test, expect } from '@playwright/test';
import { createInitialState } from '../src/core/state';
import { serialize } from '../src/core/save';
import { PLANTS } from '../src/data/plants';

test.use({ viewport: { width: 360, height: 640 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });

const small = () => [...document.querySelectorAll('button, [data-seed], [data-item], .cell-hit, [data-act]')]
  .map((e) => { const r = e.getBoundingClientRect(); return { n: e.getAttribute('data-act') || e.className.toString(), w: r.width, h: r.height }; })
  .filter((x) => x.w > 0 && x.h > 0 && (x.w < 44 || x.h < 44));

test('360px 화면: 모든 터치 대상이 44px 이상(심기·꾸미기·메뉴)', async ({ page }) => {
  await page.goto('./');
  await page.locator('.fog-label button').click();
  expect(await page.evaluate(small)).toEqual([]);
  await page.click('[data-act=mode-plant]');
  expect(await page.evaluate(small)).toEqual([]);
  await page.click('[data-act=mode-decor]');
  await page.click('[data-act=dtab-craft]');
  expect(await page.evaluate(small)).toEqual([]);
  await page.click('[data-act=menu]');
  expect(await page.evaluate(small)).toEqual([]);
});

test('트레이를 옆으로 밀면 목록이 넘어가고 끌어다 놓기가 시작되지 않는다', async ({ page }) => {
  const s = createInitialState(Date.now());
  s.tutorial = 6;
  s.seeds = Object.fromEntries(PLANTS.map((p) => [p.id, 2]));
  await page.addInitScript((txt) => localStorage.setItem('gbv.save', txt), serialize(s));
  await page.goto('./');
  await page.locator('.modal [data-act=close-modal]').click({ timeout: 2000 }).catch(() => {});
  await page.click('[data-act=mode-plant]');
  const row = page.locator('.tray .row');
  const box = (await page.locator('.tray [data-seed]').nth(1).boundingBox())!;
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await page.mouse.down();
  await page.mouse.move(box.x - 140, box.y + box.height / 2 + 4, { steps: 10 });
  await expect(page.locator('.ghost')).toBeHidden();
  await page.mouse.up();
  expect(await row.evaluate((el) => el.scrollLeft)).toBeGreaterThan(60);
  // 심은 것 없음(드래그 아님)
  expect(await page.locator('.plant').count()).toBe(1);
});

test('위아래 쓸기로 층 이동, 짧은 흔들림은 탭으로 보지 않는다', async ({ page }) => {
  const s = createInitialState(Date.now());
  s.tutorial = 6;
  s.layers.moss.open = true;
  await page.addInitScript((txt) => localStorage.setItem('gbv.save', txt), serialize(s));
  await page.goto('./');
  await page.locator('.modal [data-act=close-modal]').click({ timeout: 2000 }).catch(() => {});
  await expect(page.locator('.layer-name')).toContainText('흙층');
  const st = (await page.locator('.stage').boundingBox())!;
  await page.mouse.move(st.x + st.width / 2, st.y + 120);
  await page.mouse.down();
  await page.mouse.move(st.x + st.width / 2, st.y + 260, { steps: 8 });
  await page.mouse.up();
  await expect(page.locator('.layer-name')).toContainText('이끼 언덕');
});
