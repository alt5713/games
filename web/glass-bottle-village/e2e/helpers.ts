import { expect, type Page } from '@playwright/test';

export const cell = (page: Page, id: string) => page.locator(`[data-cell="${id}"] .cell-hit`);

export async function rubFog(page: Page) {
  const fog = page.locator('canvas.fog');
  const box = (await fog.boundingBox())!;
  await page.mouse.move(box.x + 10, box.y + 10);
  await page.mouse.down();
  for (let y = 20; y < box.height; y += 45) {
    await page.mouse.move(box.x + 15, box.y + y, { steps: 2 });
    await page.mouse.move(box.x + box.width - 15, box.y + y, { steps: 5 });
  }
  await page.mouse.up();
}

/** 병이 층·모드 전환으로 움직이는 중(0.45초)일 수 있어 자리가 잡힌 뒤 칸을 누른다 */
export async function tap(page: Page, id: string) {
  await page.waitForTimeout(500);
  await cell(page, id).click({ force: true });
}

export async function dragTo(page: Page, from: string, to: string) {
  await page.waitForTimeout(500);
  const a = (await page.locator(from).first().boundingBox())!;
  const b = (await page.locator(to).boundingBox())!;
  await page.mouse.move(a.x + a.width / 2, a.y + a.height / 2);
  await page.mouse.down();
  await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2, { steps: 12 });
  await page.mouse.up();
}

/** 저장 읽기 */
export const save = (page: Page) => page.evaluate(() => JSON.parse(localStorage.getItem('gbv.save') || 'null'));

/** 탭 숨김/보임 흉내 */
export async function setHidden(page: Page, hidden: boolean) {
  await page.evaluate((h) => {
    Object.defineProperty(document, 'hidden', { configurable: true, get: () => h });
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => (h ? 'hidden' : 'visible') });
    document.dispatchEvent(new Event('visibilitychange'));
  }, hidden);
}

/** 김 서림 버튼으로 닦기(있으면) + 열린 안내창 닫기 */
export async function wipeAndClose(page: Page) {
  await page.locator('.fog-label button').click({ timeout: 3000 }).catch(() => {});
  await page.waitForTimeout(300);
  for (let i = 0; i < 3; i++) {
    const c = page.locator('.modal [data-act=close-modal]').first();
    if (!(await c.isVisible().catch(() => false))) break;
    await c.click();
  }
}

/** 첫 실행 튜토리얼을 끝까지(방울 이사) */
export async function finishTutorial(page: Page) {
  await page.locator('.fog-label button').click();
  await page.click('[data-act=mode-water]');
  await tap(page, 'soil:0');
  await expect(page.locator('.bubble')).toBeVisible();
  await page.click('.bubble');
  await page.click('[data-act=close-modal]');
  await page.click('[data-act=layer-down]');
  await page.click('[data-act=layer-down]');
  await tap(page, 'soil:5');
  await page.click('.bubble');
  await page.click('[data-act=give]');
  await page.click('[data-act=close-modal]');
  await page.click('[data-act=mode-plant]');
  await dragTo(page, '[data-seed=clover]', '[data-cell="soil:1"] .cell-hit');
  await page.click('[data-act=mode-decor]');
  await page.click('[data-act=dtab-craft]');
  await page.click('[data-act="craft:pebble_stool"]');
  await dragTo(page, '[data-item=pebble_stool]', '[data-cell="soil:2"] .cell-hit');
  await expect(page.locator('.modal')).toContainText('이사', { timeout: 5000 });
  await page.click('[data-act=close-modal]');
  await page.click('.modal [data-act=close-modal]');
  await page.click('[data-act=mode-decor]');
}
