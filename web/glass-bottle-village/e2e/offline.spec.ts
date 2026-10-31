import { test, expect } from '@playwright/test';

test('서비스 워커: 한 번 연 뒤에는 오프라인에서도 열리고, 따로 불러오는 화면(도감)도 열린다', async ({ page, context }) => {
  await page.goto('./');
  await page.evaluate(async () => { await navigator.serviceWorker.ready; });
  // 처음 설치 때 페이지를 제어하도록(clients.claim) 잠깐 기다림
  await expect.poll(() => page.evaluate(() => !!navigator.serviceWorker.controller), { timeout: 10_000 }).toBe(true);
  const cached = await page.evaluate(async () => {
    const keys = await caches.keys();
    const c = await caches.open(keys.find((k) => k.startsWith('gbv-'))!);
    return (await c.keys()).map((r) => new URL(r.url).pathname);
  });
  expect(cached.some((p) => /screens-.*\.js$/.test(p))).toBe(true);
  await context.setOffline(true);
  await page.reload();
  await page.locator('.fog-label button').click();
  await page.click('[data-act=dex]');
  await expect(page.locator('.modal')).toContainText('이웃 도감');
  await context.setOffline(false);
});
