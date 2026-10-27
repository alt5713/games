import { expect, test } from '@playwright/test';
import { seedSave, waitLobby, SAVE_KEY } from './helpers';

test('오프라인 2시간 → 환영 알림 → 받기 / 광고 보고 2배', async ({ page }) => {
  const twoHoursAgo = Date.now() - 2 * 3600_000;
  await seedSave(page, { idle: { level: 1, stored: 0, lastTickAt: twoHoursAgo, lastSeenAt: twoHoursAgo } });
  await waitLobby(page);
  await expect(page.getByTestId('toast')).toContainText('40');
  await page.getByTestId('idle-notice').click();
  const stored = Number(await page.getByTestId('idle-stored').textContent());
  expect(stored).toBeGreaterThanOrEqual(40);
  // 2배: Mock 광고를 끝까지 본다
  await page.getByTestId('claim2x').click();
  await page.getByTestId('mock-ad').waitFor();
  await page.getByTestId('ad-done').click({ timeout: 5000 });
  await expect(page.getByTestId('shards')).toHaveText(String(stored * 2));
  const saved = await page.evaluate((k) => JSON.parse(localStorage.getItem(k)!), SAVE_KEY);
  expect(saved.shards).toBe(stored * 2);
  expect(saved.idle.stored).toBeLessThan(1);
});

test('광고를 닫으면 2배 보상 없음 (쌓인 양 유지)', async ({ page }) => {
  const ago = Date.now() - 3600_000;
  await seedSave(page, { idle: { level: 1, stored: 0, lastTickAt: ago, lastSeenAt: ago } });
  await waitLobby(page);
  await page.getByTestId('tab-practice').click();
  await page.getByTestId('claim2x').click();
  await page.getByTestId('ad-skip').click();
  await expect(page.getByTestId('shards')).toHaveText('0');
  await page.getByTestId('claim').click();
  await expect(page.getByTestId('shards')).toHaveText('20');
});

test('시계를 되돌린 흔적이 있으면 경고하고 보상 없음', async ({ page }) => {
  const future = Date.now() + 10 * 3600_000;
  await seedSave(page, { idle: { level: 1, stored: 0, lastTickAt: future, lastSeenAt: future } });
  await waitLobby(page);
  await expect(page.getByTestId('toast')).toContainText('기기 시간');
  await page.getByTestId('tab-practice').click();
  await expect(page.getByTestId('idle-stored')).toHaveText('0');
});
