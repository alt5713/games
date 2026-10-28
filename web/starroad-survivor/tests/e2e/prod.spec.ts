import { expect, test } from '@playwright/test';
import { PROD_PORT } from '../../playwright.config';

/** 실제 배포 빌드(dist/)를 띄워 디버그·치트 훅이 없는지, 그래도 게임이 정상 동작하는지 확인 */
test.use({ baseURL: `http://127.0.0.1:${PROD_PORT}` });

test('배포 빌드: ?debug=1 이어도 디버그 훅·패널이 없고 게임은 정상 시작', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  await page.goto('/?debug=1');
  await page.getByTestId('lobby').waitFor();
  expect(await page.evaluate(() => typeof (window as unknown as { __app?: unknown }).__app)).toBe('undefined');
  await expect(page.getByTestId('debug-panel')).toHaveCount(0);
  await page.getByTestId('start').click();
  await expect(page.getByTestId('timer')).toBeVisible();
  const t0 = await page.getByTestId('timer').textContent();
  await page.keyboard.press('g'); // 개발 빌드의 무적 단축키 — 배포 빌드에선 아무 일도 없어야 한다
  await page.waitForTimeout(1600);
  expect(await page.getByTestId('timer').textContent()).not.toBe(t0);
  expect(errors).toEqual([]);
});

test('배포 빌드: sw.js 캐시 버전이 빌드 해시로 채워지고, 미리 캐시할 파일이 모두 존재', async ({ request }) => {
  const sw = await (await request.get('/sw.js')).text();
  const id = sw.match(/const BUILD_ID = '([0-9a-f]{12})'/)?.[1];
  expect(id).toBeTruthy();
  expect(sw).not.toContain('__SW_');
  const list = [...sw.matchAll(/"\.\/((?:assets|icons)\/[^"]+)"/g)].map((m) => m[1]);
  expect(list.length).toBeGreaterThan(3);
  for (const p of list) expect((await request.get(`/${p}`)).ok(), p).toBe(true);
});
