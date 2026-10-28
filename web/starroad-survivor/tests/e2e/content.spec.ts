import { expect, test } from '@playwright/test';
import { readSave, seedSave, waitLobby } from './helpers';

/** 폴리싱 P5 콘텐츠: 스테이지 선택·잠금, 스테이지 2 보스, 무기 진화 카드 */

test('스테이지 2 는 잠겨 있다가, 스테이지 1 을 완주하면 열리고 선택해 시작할 수 있다', async ({ page }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await expect(page.getByTestId('stage-rooftop')).toBeDisabled();
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  expect(await page.evaluate(() => window.__app!.world!.stage.id)).toBe('street');
  // 완주
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    w.time = 299.9;
  });
  await page.getByTestId('results').waitFor();
  await expect(page.getByTestId('toast').filter({ hasText: '오로라 옥상' })).toBeVisible();
  await page.getByTestId('to-lobby').click();
  await page.getByTestId('lobby').waitFor();
  await expect(page.getByTestId('stage-rooftop')).toBeEnabled();
  await page.getByTestId('stage-rooftop').click();
  await expect(page.getByTestId('stage-rooftop')).toHaveAttribute('aria-pressed', 'true');
  expect((await readSave(page)).stage).toEqual({ selected: 'rooftop', cleared: ['street'] });
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  expect(await page.evaluate(() => window.__app!.world!.stage.id)).toBe('rooftop');
});

test('스테이지 2: 4:00 에 폭주 메트로놈 경고 배너, 화면 오류 없음', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await seedSave(page, { stats: { runs: 3, wins: 1, totalKills: 0, totalShards: 0 }, stage: { selected: 'rooftop', cleared: ['street'] } });
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    for (let i = 0; i < 60 * 241 && (w.state === 'playing' || w.state === 'levelup'); i++) {
      w.step(1 / 60);
      if (w.state === 'levelup') w.choose(0);
    }
  });
  await expect(page.locator('.banner')).toContainText('폭주 메트로놈');
  await page.waitForTimeout(500);
  expect(await page.evaluate(() => window.__app!.world!.enemies.items.slice(0, window.__app!.world!.enemies.count).some((e) => e.kind === 'metronome'))).toBe(true);
  expect(errors).toEqual([]);
});

test('무기 진화: Lv5 별빛 탄 + 빠른 템포 → 진화 카드 → 고르면 HUD 에 ★', async ({ page }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    for (let i = 0; i < 4; i++) w.addWeapon('bolt');
    w.addPassive('tempo');
    w.addXp(w.xpNext);
  });
  await page.getByTestId('levelup').waitFor();
  await expect(page.getByTestId('choice-0')).toContainText('은하 연발');
  await page.getByTestId('choice-0').click();
  await expect(page.locator('.hud .slots .evo')).toHaveCount(1);
  expect(await page.evaluate(() => window.__app!.world!.weapons[0].evolved)).toBe(true);
});
