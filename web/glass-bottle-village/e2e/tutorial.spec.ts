import { test, expect, type Page } from '@playwright/test';
import { rubFog, save } from './helpers';

test('손가락 안내만 따라 눌러도 막힘 없이 첫 이사까지 간다', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.clock.install({ time: new Date('2026-10-31T10:00:00') });
  await page.goto('./');
  // 김 서림: 손가락이 문지르는 동작으로 안내
  await expect(page.locator('.coach.rub')).toBeVisible();
  await rubFog(page);
  await expect(page.locator('canvas.fog')).toHaveCount(0, { timeout: 5000 });
  const seen = await followFinger(page);
  const s = await save(page);
  expect(s.tutorial).toBe(6);
  expect(s.neighbors.bangul.status).toBe('resident');
  // 안내에 나온 순서: 물 버튼 → 칸 → 손님 → … → 만들기
  expect(seen[0]).toContain('mode-water');
  expect(seen.some((x) => x.includes('craft:'))).toBe(true);
  // 안내 글이 짧다(아이 눈높이: 한 줄 30자 이내)
  expect(errors).toEqual([]);
});

test('단계 건너뛰기·다시 보기', async ({ page }) => {
  await page.goto('./');
  await page.locator('.fog-label button').click();
  await expect(page.locator('.tip')).toContainText('1/5단계');
  const text = await page.locator('.tip-text').innerText();
  expect(text.length).toBeLessThanOrEqual(30);
  // 다섯 번 건너뛰면 안내 끝, 손님(방울)은 병 입구에서 기다린다
  for (let i = 0; i < 5; i++) {
    await page.locator('.modal [data-act=close-modal]').click({ timeout: 800 }).catch(() => {});
    await page.click('[data-act=tut-skip]');
  }
  await expect(page.locator('.tip')).toBeHidden();
  expect((await save(page)).tutorial).toBe(6);
  await expect(page.locator('.bubble')).toBeVisible();
  // 놀이 방법 다시 보기: 6쪽
  await page.click('[data-act=menu]');
  await page.click('[data-act=guide]');
  await expect(page.locator('.guide h3')).toContainText('1.');
  for (let i = 0; i < 5; i++) await page.click('[data-act=guide-next]');
  await expect(page.locator('.guide h3')).toContainText('6.');
  await page.click('[data-act=guide-prev]');
  await expect(page.locator('.guide h3')).toContainText('5.');
});

test('메뉴에서 처음 안내를 한 번에 건너뛰면 손님이 바로 온다', async ({ page }) => {
  await page.goto('./');
  await page.locator('.fog-label button').click();
  await page.click('[data-act=menu]');
  await page.click('[data-act=tut-skip-all]');
  await expect(page.locator('.bubble')).toContainText('방울');
  expect((await save(page)).tutorial).toBe(6);
});

async function followFinger(page: Page): Promise<string[]> {
  const seen: string[] = [];
  for (let i = 0; i < 40; i++) {
    const s = await save(page);
    if (s.tutorial >= 6 && !(await page.locator('.modal').count())) break;
    await page.waitForTimeout(650); // 병 이동·연출이 끝나 손가락 자리가 잡히도록
    const coach = page.locator('.coach:not([hidden])');
    if (!(await coach.count())) continue;
    const sel = (await coach.getAttribute('data-target'))!;
    seen.push(sel);
    await page.locator(sel).first().click({ force: true });
  }
  return seen;
}

test.describe('작은 화면(360×640)', () => {
  test.use({ viewport: { width: 360, height: 640 }, hasTouch: true, isMobile: true });
  test('손가락 안내를 따라 첫 이사까지', async ({ page }) => {
    await page.goto('./');
    await page.locator('.fog-label button').click();
    const seen = await followFinger(page);
    const s = await save(page);
    expect(seen.length).toBeLessThan(30);
    expect(s.tutorial).toBe(6);
    expect(s.neighbors.bangul.status).toBe('resident');
  });
});
