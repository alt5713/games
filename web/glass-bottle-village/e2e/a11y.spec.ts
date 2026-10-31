import { test, expect } from '@playwright/test';
import { save } from './helpers';

test('키보드만으로: 닦기 → 물 → 칸 이동·누르기 → 창 Esc로 닫기', async ({ page }) => {
  await page.goto('./');
  // 김 서림 화면에서는 '버튼으로 닦기'에 초점이 가 있다
  await expect(page.locator('.fog-label button')).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page.locator('canvas.fog')).toHaveCount(0, { timeout: 5000 });
  await page.locator('[data-act=mode-water]').focus();
  await page.keyboard.press('Enter');
  await expect(page.locator('[data-act=mode-water]')).toHaveAttribute('aria-pressed', 'true');
  // 칸으로 초점 → 화살표로 옆 칸 → Enter(물 단계: 방울이 깨어남)
  await page.locator('[data-cell="soil:5"]').focus();
  await page.keyboard.press('ArrowLeft');
  await expect(page.locator('[data-cell="soil:4"]')).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page.locator('.bubble')).toBeVisible();
  expect((await save(page)).tutorial).toBe(2);
  // 손님 창 열고 Esc로 닫으면 초점이 돌아온다
  await page.locator('.bubble').focus();
  await page.keyboard.press('Enter');
  await expect(page.locator('.modal[role=dialog]')).toHaveAttribute('aria-labelledby', 'modal-title');
  await page.keyboard.press('Escape');
  await expect(page.locator('.modal')).toHaveCount(0);
  await expect(page.locator('.bubble')).toBeFocused();
});

test('스크린리더 라벨·설정(글자 크게·움직임 줄이기)·대비', async ({ page }) => {
  await page.goto('./');
  await page.locator('.fog-label button').click();
  // 병은 그룹(안의 칸 버튼을 읽을 수 있게), 칸 라벨에 층·줄·상태
  await expect(page.locator('.bottle-svg')).toHaveAttribute('role', 'group');
  await expect(page.locator('[data-cell="soil:5"]')).toHaveAttribute('aria-label', /흙층 2줄 2번째 칸, 클로버 새싹, 다 자랐어요/);
  // 아이콘 버튼은 모두 이름이 있다
  const unnamed = await page.evaluate(() => [...document.querySelectorAll('button')].filter((b) => !(b.getAttribute('aria-label') || b.textContent?.trim())).length);
  expect(unnamed).toBe(0);
  await page.click('[data-act=menu]');
  await page.click('[data-act=big-text]');
  await expect(page.locator('#app')).toHaveClass(/big/);
  await page.click('[data-act=calm]');
  await expect(page.locator('#app')).toHaveClass(/calm/);
  const s = await save(page);
  expect(s.bigText && s.calm).toBe(true);
  // 강조 버튼 글자 대비 4.5:1 이상
  const ratio = await page.locator('.pill.primary').first().evaluate((el) => {
    const rgb = (c: string) => c.match(/\d+/g)!.slice(0, 3).map(Number);
    const lum = (c: number[]) => { const v = c.map((x) => x / 255).map((x) => (x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4)); return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; };
    const cs = getComputedStyle(el); const a = lum(rgb(cs.color)), b = lum(rgb(cs.backgroundColor));
    return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
  });
  expect(ratio).toBeGreaterThanOrEqual(4.5);
});

test('움직임 줄이기(OS 설정)면 연출 조각을 만들지 않는다', async ({ browser }) => {
  const ctx = await browser.newContext({ reducedMotion: 'reduce', viewport: { width: 412, height: 915 }, hasTouch: true });
  const page = await ctx.newPage();
  await page.goto('./');
  await page.locator('.fog-label button').click();
  await page.click('[data-act=mode-water]');
  await page.waitForTimeout(500);
  await page.locator('[data-cell="soil:0"] .cell-hit').click({ force: true });
  await page.waitForTimeout(100);
  expect(await page.locator('.fx-layer .fx').count()).toBe(0);
  await ctx.close();
});
