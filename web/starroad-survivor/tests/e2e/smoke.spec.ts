import { expect, test } from '@playwright/test';
import { canvasPoint, drag, fastForward, seedSave, waitLobby, readSave } from './helpers';

test.beforeEach(async ({ page }, info) => {
  if (!info.title.includes('영입')) await seedSave(page, {});
});

test('로비: 제목·고지 문구·탭이 보이고 콘솔 오류가 없다', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await waitLobby(page);
  await expect(page.getByText('별길 서바이버').first()).toBeVisible();
  await expect(page.getByText('이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.')).toBeVisible();
  for (const tab of ['practice', 'upgrade', 'shop', 'settings', 'home']) {
    await page.getByTestId(`tab-${tab}`).click();
  }
  await expect(page.locator('body')).not.toContainText(/공식|official/i);
  expect(errors).toEqual([]);
});

test('런: 가상 조이스틱으로 이동 → 자동 공격 처치 → 레벨업 선택 → 사망 → 결과 → 별조각 저장', async ({ page, isMobile }) => {
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  // 화면 아래쪽을 눌러 오른쪽으로 끈다 → 플레이어가 오른쪽으로 이동
  const x0 = await page.evaluate(() => window.__app!.world!.player.x);
  const a = await canvasPoint(page, 270, 760);
  const b = await canvasPoint(page, 380, 760);
  await drag(page, a, b, 700, isMobile);
  const x1 = await page.evaluate(() => window.__app!.world!.player.x);
  expect(x1 - x0).toBeGreaterThan(40);

  // 적을 가까이 두고 자동 공격으로 처치되는지
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    for (let i = 0; i < 6; i++) w.spawnEnemy('drop', w.player.x + 70 + i * 6, w.player.y + (i - 3) * 20);
  });
  await page.waitForFunction(() => window.__app!.world!.kills > 0, null, { timeout: 15_000 });

  // 레벨업 → 카드 클릭
  await page.evaluate(() => window.__app!.world!.addXp(window.__app!.world!.xpNext));
  await page.getByTestId('levelup').waitFor();
  await page.getByTestId('choice-0').click();
  await expect(page.getByTestId('levelup')).toHaveCount(0);
  expect(await page.evaluate(() => window.__app!.world!.state)).toBe('playing');

  // 사망 → 부활 제안 거절 → 결과
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = false;
    w.player.hp = 0;
  });
  await page.getByTestId('dead').waitFor();
  await page.getByTestId('giveup').click();
  await page.getByTestId('results').waitFor();
  const reward = Number((await page.getByTestId('reward').textContent())!.replace(/\D/g, ''));
  await page.getByTestId('to-lobby').click();
  await page.getByTestId('lobby').waitFor();
  const saved = await readSave(page);
  // 이 런에서 튜토리얼 3단계(이동·보석·레벨업)를 마쳤으므로 튜토리얼 보상 30 이 더해진다
  expect(saved.tutorial.done).toBe(true);
  expect(saved.shards).toBe(reward + 30);
  expect(saved.stats.runs).toBe(1);

  // 새로고침해도 유지
  await page.reload();
  await page.getByTestId('lobby').waitFor();
  await expect(page.getByTestId('shards')).toHaveText(String(reward + 30));
});

test('5분 완주: 보스 2종 등장 → 완주 결과 → 최고 기록', async ({ page }) => {
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await fastForward(page, 301);
  await page.getByTestId('results').waitFor();
  await expect(page.getByTestId('results')).toContainText('무대 완주');
  const w = await page.evaluate(() => ({ b: window.__app!.world!.bossesSpawned, st: window.__app!.world!.state }));
  expect(w).toEqual({ b: 2, st: 'won' });
  await page.getByTestId('retry').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing' && window.__app.world.time < 5);
});

test('일시정지 → 포기하면 부활 제안 없이 결과', async ({ page }) => {
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.getByTestId('pause').click();
  await page.getByTestId('pause-modal').waitFor();
  const t0 = await page.evaluate(() => window.__app!.world!.time);
  await page.waitForTimeout(400);
  expect(await page.evaluate(() => window.__app!.world!.time)).toBe(t0); // 멈춤
  await page.getByTestId('quit').click();
  await page.getByTestId('results').waitFor();
  await expect(page.getByTestId('dead')).toHaveCount(0);
});

test('캐릭터 영입·선택·강화 구매 후 런에 반영', async ({ page }) => {
  await seedSave(page, { shards: 1000 });
  await waitLobby(page);
  await page.getByTestId('char-harang').click(); // 영입 (300)
  await page.getByTestId('char-harang').click(); // 선택
  await page.getByTestId('tab-upgrade').click();
  await page.getByTestId('meta-hp').click(); // 60
  await expect(page.getByTestId('shards')).toHaveText('640');
  await page.getByTestId('tab-home').click();
  await page.getByTestId('start').click();
  const st = await page.evaluate(() => ({ hp: window.__app!.world!.stats.maxHp, w: window.__app!.world!.weapons.map((x) => x.id) }));
  expect(st).toEqual({ hp: 150, w: ['orbit'] });
});

test('설정: 영어로 바꾸면 문자열이 바뀌고 저장된다', async ({ page }) => {
  await waitLobby(page);
  await page.getByTestId('tab-settings').click();
  await page.getByTestId('lang-en').click();
  await page.getByTestId('tab-home').click();
  await expect(page.getByTestId('start')).toHaveText('To the stage!');
  await page.reload();
  await expect(page.getByTestId('start')).toHaveText('To the stage!');
});

test('게임 시간은 프레임이 느려도(헤드리스 소프트웨어 렌더링) 실제 시간과 같은 속도로 흐른다', async ({ page }) => {
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  const a = await page.evaluate(() => ({ t: window.__app!.world!.time, now: performance.now() }));
  await page.waitForTimeout(2000);
  const b = await page.evaluate(() => ({ t: window.__app!.world!.time, now: performance.now(), frame: window.__app!.scene.frameMs }));
  const ratio = (b.t - a.t) / ((b.now - a.now) / 1000);
  // 프레임이 83ms(=5스텝) 보다 길면 느린 기기 보호로 일부러 따라잡기를 포기하므로 그만큼 기대치를 낮춘다
  const expected = Math.min(1, (5 * 1000) / 60 / Math.max(1, b.frame));
  expect(ratio).toBeGreaterThan(expected * 0.85);
  expect(ratio).toBeLessThan(1.1);
});
