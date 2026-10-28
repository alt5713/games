import { expect, test } from '@playwright/test';
import { canvasPoint, drag, readSave, seedSave, waitLobby } from './helpers';

/** 폴리싱 P6: 첫 플레이 튜토리얼 3단계, 일일 미션, 업적 */

test('튜토리얼: 끌어서 이동 → 보석 줍기 → 레벨업 카드 → 완료 보상, 다음 판엔 안 나온다', async ({ page, isMobile }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  const coach = page.getByTestId('coach');
  await expect(coach).toHaveAttribute('data-step', '0');
  await page.evaluate(() => (window.__app!.world!.god = true));
  await drag(page, await canvasPoint(page, 270, 760), await canvasPoint(page, 380, 760), 1200, isMobile);
  await expect(coach).toHaveAttribute('data-step', '1');
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.dropGem('xp', w.player.x, w.player.y, w.xpNext);
  });
  await page.getByTestId('levelup').waitFor();
  await expect(coach).toHaveAttribute('data-step', '2');
  await page.getByTestId('choice-0').click();
  await expect(coach).toHaveCount(0);
  await expect(page.getByTestId('toast').filter({ hasText: '튜토리얼 완료' })).toBeVisible();
  const s = await readSave(page);
  expect(s.tutorial).toEqual({ step: 3, done: true });
  expect(s.shards).toBe(30);
});

test('튜토리얼 건너뛰기', async ({ page }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.getByTestId('coach-skip').click();
  await expect(page.getByTestId('coach')).toHaveCount(0);
  expect((await readSave(page)).tutorial.done).toBe(true);
});

test('미션 탭: 런 결과로 미션 달성 → 알림 점 → 받기, 업적 받기', async ({ page }) => {
  await seedSave(page, { stats: { runs: 3, wins: 0, totalKills: 0, totalShards: 0 }, tutorial: { step: 3, done: true } });
  await waitLobby(page);
  // 오늘 미션 중 '판 수/처치/레벨' 무엇이든, 한 판 끝내면 최소 '첫 무대' 업적은 받을 수 있다 (runs 3 → 이미 조건 충족)
  await page.getByTestId('tab-missions').click();
  await expect(page.locator('[data-testid^=mission-]')).toHaveCount(3);
  await expect(page.locator('[data-testid^=ach-]')).toHaveCount(10);
  await expect(page.getByTestId('tab-missions').locator('.dot')).toHaveCount(1);
  await page.getByTestId('claim-ach-first_run').click();
  await expect(page.getByTestId('shards')).toHaveText('20');
  await expect(page.getByTestId('ach-first_run')).toContainText('완료');
  // 미션 하나를 강제로 달성 직전으로 만들고 한 판 → 달성 → 받기
  await page.evaluate(() => {
    const d = window.__app!.save.daily;
    d.ids = ['runs2', 'kills300', 'level12'];
    d.progress = { runs2: 1 };
  });
  await page.getByTestId('tab-home').click();
  await page.getByTestId('start').click();
  await page.getByTestId('pause').click();
  await page.getByTestId('quit').click();
  await page.getByTestId('results').waitFor();
  await expect(page.getByTestId('toast').filter({ hasText: '미션 달성' })).toBeVisible();
  await page.getByTestId('to-lobby').click();
  await page.getByTestId('tab-missions').click();
  await page.getByTestId('claim-runs2').click();
  await expect(page.getByTestId('mission-runs2')).toContainText('받음');
  const s = await readSave(page);
  expect(s.daily.claimed).toEqual(['runs2']);
  expect(s.achievements).toEqual(['first_run']);
});
