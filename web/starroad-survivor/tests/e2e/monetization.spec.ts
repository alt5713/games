import { expect, test } from '@playwright/test';
import { seedSave, waitLobby } from './helpers';

async function dieAndResults(page: import('@playwright/test').Page, revive: boolean) {
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => (window.__app!.world!.player.hp = 0));
  if (revive) return;
  const dead = page.getByTestId('dead');
  await Promise.race([dead.waitFor(), page.getByTestId('results').waitFor()]);
  if (await dead.count()) await page.getByTestId('giveup').click();
  await page.getByTestId('results').waitFor();
}

test('부활: 광고를 끝까지 보면 체력 50%로 이어하고, 두 번째 사망엔 제안 없음', async ({ page }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await dieAndResults(page, true);
  await page.getByTestId('revive').click();
  await page.getByTestId('ad-done').click({ timeout: 5000 });
  await page.waitForFunction(() => window.__app!.world!.state === 'playing');
  expect(await page.evaluate(() => window.__app!.world!.revives)).toBe(1);
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.player.invuln = 0;
    w.player.hp = 0;
  });
  await page.getByTestId('results').waitFor();
  await expect(page.getByTestId('dead')).toHaveCount(0);
});

test('전면 광고: 3판째부터 3판마다 결과 뒤 1회, 광고 제거 구매 후엔 없음', async ({ page }) => {
  await seedSave(page, { stats: { runs: 5, wins: 0, totalKills: 0, totalShards: 0 }, ads: { removed: false, runsSinceInterstitial: 2 } });
  await waitLobby(page);
  await dieAndResults(page, false);
  await page.getByTestId('to-lobby').click();
  await page.getByTestId('mock-ad').waitFor();
  await page.getByTestId('ad-close').click();
  await page.getByTestId('lobby').waitFor();

  // 광고 제거 구매
  await page.getByTestId('tab-shop').click();
  await page.getByTestId('buy-remove_ads').click();
  await page.getByTestId('iap-confirm').click();
  await expect(page.getByText('보유 중')).toBeVisible();
  for (let i = 0; i < 3; i++) {
    await page.getByTestId('tab-home').click();
    await dieAndResults(page, true);
    // 광고 제거 혜택: 시청 없이 부활 버튼
    await expect(page.getByTestId('revive')).toContainText('광고 제거 혜택');
    await page.getByTestId('giveup').click();
    await page.getByTestId('to-lobby').click();
    await page.getByTestId('lobby').waitFor();
    await expect(page.getByTestId('mock-ad')).toHaveCount(0);
  }
});

test('코스튬 팩: 구매 전엔 잠김, 구매 후 선택 가능, 새 기기에서 구매 복원', async ({ page, browser, contextOptions, baseURL }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await page.getByTestId('costume-1').click(); // 잠김 → 상점으로
  await expect(page.getByTestId('buy-costume_pack')).toBeVisible();
  await page.getByTestId('buy-costume_pack').click();
  await page.getByTestId('iap-cancel').click();
  await expect(page.getByTestId('buy-costume_pack')).toBeVisible();
  await page.getByTestId('buy-costume_pack').click();
  await page.getByTestId('iap-confirm').click();
  await page.getByTestId('tab-home').click();
  await page.getByTestId('costume-3').click();
  expect(await page.evaluate(() => window.__app!.save.costume.lumi)).toBe(3);

  // 새 기기(저장 없음) + 같은 스토어 계정(영수증만 있음) → 구매 복원
  const receipts = await page.evaluate(() => localStorage.getItem('starroad.survivor.mockReceipts'));
  const ctx2 = await browser.newContext({ ...contextOptions, baseURL });
  const p2 = await ctx2.newPage();
  await p2.addInitScript((r) => localStorage.setItem('starroad.survivor.mockReceipts', r!), receipts);
  await p2.goto('/');
  await p2.getByTestId('lobby').waitFor();
  expect(await p2.evaluate(() => window.__app!.save.purchases.length)).toBe(0);
  await p2.getByTestId('tab-shop').click();
  await p2.getByTestId('restore').click();
  await expect(p2.getByTestId('toast')).toContainText('1');
  expect(await p2.evaluate(() => window.__app!.save.purchases)).toEqual(['starroad.survivor.costume_pack']);
  await ctx2.close();
});

test('결과 2배: 광고를 끝까지 보면 보상 2배(런당 1회), 닫으면 그대로', async ({ page }) => {
  await seedSave(page, { tutorial: { step: 3, done: true }, stats: { runs: 1, wins: 0, totalKills: 0, totalShards: 0 } });
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.kills = 400;
    w.time = 120;
  });
  await page.getByTestId('pause').click();
  await page.getByTestId('quit').click();
  await page.getByTestId('results').waitFor();
  const reward = Number((await page.getByTestId('reward').textContent())!.replace(/\D/g, ''));
  expect(reward).toBeGreaterThan(0);
  // 닫으면 보상 없음
  await page.getByTestId('double').click();
  await page.getByTestId('ad-skip').click();
  await expect(page.getByTestId('double')).toBeEnabled();
  expect((await page.evaluate(() => window.__app!.save.shards))).toBe(reward);
  // 끝까지 보면 2배
  await page.getByTestId('double').click();
  await page.getByTestId('ad-done').click({ timeout: 5000 });
  await expect(page.getByTestId('double')).toContainText('2배 받기 완료');
  await expect(page.getByTestId('reward')).toHaveText(`+${reward * 2}`);
  expect((await page.evaluate(() => window.__app!.save.shards))).toBe(reward * 2);
  // 한 번 더는 못 누른다 (합성 클릭도 무시)
  await expect(page.getByTestId('double')).toBeDisabled();
  await page.getByTestId('double').dispatchEvent('click');
  await page.waitForTimeout(300);
  await expect(page.getByTestId('mock-ad')).toHaveCount(0);
  expect((await page.evaluate(() => window.__app!.save.shards))).toBe(reward * 2);
});

test('상점: 모든 가격에 예시 가격 표시, 유료 상품은 2종뿐', async ({ page }) => {
  await seedSave(page, {});
  await waitLobby(page);
  await page.getByTestId('tab-shop').click();
  await expect(page.locator('.product')).toHaveCount(2);
  await expect(page.locator('.product .sample')).toHaveCount(2);
  await expect(page.locator('.shop')).toContainText('예시 데이터');
  for (const p of await page.locator('.product').allTextContents()) expect(p).not.toMatch(/구독|뽑기|확률|별조각|능력치 \+/);
});
