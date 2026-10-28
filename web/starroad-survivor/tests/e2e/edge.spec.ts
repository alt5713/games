import { expect, test, type Page } from '@playwright/test';
import { canvasPoint, readSave, seedSave, waitLobby } from './helpers';

/** Phase 3 버그 수정 재발 방지: 멀티터치·레벨업 중 일시정지/탭 전환/회전·부활/결과 엣지 케이스 */

test.beforeEach(async ({ page }) => {
  await seedSave(page, {});
});

async function startRun(page: Page) {
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    w.spawningEnabled = false;
  });
}

async function setHidden(page: Page, hidden: boolean) {
  await page.evaluate((h) => {
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => (h ? 'hidden' : 'visible') });
    document.dispatchEvent(new Event('visibilitychange'));
  }, hidden);
}

test('멀티터치: 조이스틱 손가락을 떼도 화면에 남은 다른 손가락이 이어받아 계속 움직인다', async ({ page, isMobile }) => {
  test.skip(!isMobile, '터치 전용');
  await startRun(page);
  const cdp = await page.context().newCDPSession(page);
  const a0 = await canvasPoint(page, 200, 700);
  const a1 = await canvasPoint(page, 300, 700);
  const b0 = await canvasPoint(page, 400, 500);
  const b1 = await canvasPoint(page, 400, 380);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: a0.x, y: a0.y, id: 1 }] });
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: a1.x, y: a1.y, id: 1 }] });
  // 두 번째 손가락: 조이스틱을 빼앗지 않는다
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: a1.x, y: a1.y, id: 1 }, { x: b0.x, y: b0.y, id: 2 }] });
  expect(await page.evaluate(() => window.__app!.scene.stick.vector().x)).toBeGreaterThan(0.9);
  // 첫 손가락만 뗀다 (CDP touchEnd 의 touchPoints = 뗄 손가락) → 두 번째가 이어받음
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [{ x: a1.x, y: a1.y, id: 1 }] });
  expect(await page.evaluate(() => window.__app!.scene.stick.active)).toBe(true);
  const y0 = await page.evaluate(() => window.__app!.world!.player.y);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: b1.x, y: b1.y, id: 2 }] });
  await page.waitForTimeout(600);
  const y1 = await page.evaluate(() => window.__app!.world!.player.y);
  expect(y0 - y1).toBeGreaterThan(30); // 위로 이동
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [{ x: b1.x, y: b1.y, id: 2 }] });
  expect(await page.evaluate(() => window.__app!.scene.stick.active)).toBe(false);
});

test('레벨업: 모달이 뜬 직후 연타해도 카드는 하나만 골라진다 (연속 레벨업 대기열)', async ({ page }) => {
  await startRun(page);
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.addXp(w.xpNext);
    w.levelQueue.push('level'); // 두 번 연속 레벨업
  });
  await page.getByTestId('levelup').waitFor();
  const choice = page.getByTestId('choice-0');
  // 뜨자마자 누른 탭은 무시된다
  await choice.dispatchEvent('click'); // disabled 를 우회하는 합성 클릭도 무시돼야 한다
  expect(await page.evaluate(() => window.__app!.world!.levelQueue.length)).toBe(2);
  await expect(choice).toBeEnabled();
  await choice.dblclick();
  await page.waitForTimeout(100);
  // 첫 클릭만 반영, 두 번째 모달은 아직 입력 대기
  expect(await page.evaluate(() => ({ q: window.__app!.world!.levelQueue.length, st: window.__app!.world!.state }))).toEqual({ q: 1, st: 'levelup' });
  await expect(page.getByTestId('choice-0')).toBeEnabled();
  await page.getByTestId('choice-0').click();
  await expect(page.getByTestId('levelup')).toHaveCount(0);
});

test('키보드: Esc 로 일시정지/재개, 레벨업은 숫자 키로 선택', async ({ page, isMobile }) => {
  test.skip(isMobile, '데스크톱 전용');
  await startRun(page);
  await page.keyboard.press('Escape');
  await page.getByTestId('pause-modal').waitFor();
  await page.keyboard.press('Escape');
  await expect(page.getByTestId('pause-modal')).toHaveCount(0);
  await page.evaluate(() => window.__app!.world!.addXp(window.__app!.world!.xpNext));
  await page.getByTestId('levelup').waitFor();
  await expect(page.getByTestId('choice-1')).toBeEnabled();
  await page.keyboard.press('Escape'); // 레벨업 중엔 일시정지 모달로 바꾸지 않는다
  await expect(page.getByTestId('levelup')).toBeVisible();
  await page.keyboard.press('2');
  await expect(page.getByTestId('levelup')).toHaveCount(0);
  expect(await page.evaluate(() => window.__app!.world!.state)).toBe('playing');
});

test('탭 전환: 플레이 중이면 일시정지, 레벨업 선택 중이면 선택 화면 유지 후 이어서 진행', async ({ page }) => {
  await startRun(page);
  await setHidden(page, true);
  await setHidden(page, false);
  await page.getByTestId('pause-modal').waitFor();
  const t0 = await page.evaluate(() => window.__app!.world!.time);
  await page.waitForTimeout(300);
  expect(await page.evaluate(() => window.__app!.world!.time)).toBe(t0);
  await page.getByTestId('resume').click();
  await page.evaluate(() => window.__app!.world!.addXp(window.__app!.world!.xpNext));
  await page.getByTestId('levelup').waitFor();
  await setHidden(page, true);
  await page.waitForTimeout(200);
  await setHidden(page, false);
  await expect(page.getByTestId('levelup')).toBeVisible();
  await expect(page.getByTestId('pause-modal')).toHaveCount(0);
  await page.getByTestId('choice-0').click();
  await page.waitForFunction(() => window.__app!.world!.state === 'playing');
  const t1 = await page.evaluate(() => window.__app!.world!.time);
  await page.waitForTimeout(400);
  expect(await page.evaluate(() => window.__app!.world!.time)).toBeGreaterThan(t1);
});

test('화면 회전: 가로로 눕히면 일시정지 + 세로 안내, 레벨업 모달도 스크롤로 모든 카드에 닿는다', async ({ page, isMobile }) => {
  test.skip(!isMobile, '터치 기기 회전');
  await startRun(page);
  await page.setViewportSize({ width: 915, height: 412 });
  await page.getByTestId('pause-modal').waitFor();
  await expect(page.getByTestId('rotate-hint')).toBeVisible();
  await page.setViewportSize({ width: 412, height: 915 });
  await expect(page.getByTestId('rotate-hint')).toBeHidden();
  await page.getByTestId('resume').click();
  // 레벨업 중 회전: 상태 유지, 다시 세우면 선택 가능
  await page.evaluate(() => window.__app!.world!.addXp(window.__app!.world!.xpNext));
  await page.getByTestId('levelup').waitFor();
  await page.setViewportSize({ width: 915, height: 412 });
  expect(await page.evaluate(() => window.__app!.world!.state)).toBe('levelup');
  await page.setViewportSize({ width: 360, height: 560 }); // 아주 작은 세로 화면
  const last = page.getByTestId('choice-2');
  await last.scrollIntoViewIfNeeded();
  await last.click();
  await page.waitForFunction(() => window.__app!.world!.state === 'playing');
});

test('결과 화면: 버튼을 연타해도 새 런은 한 번만, 전면 광고 카운트도 한 번만', async ({ page }) => {
  await startRun(page);
  await page.getByTestId('pause').click();
  await page.getByTestId('quit').click();
  await page.getByTestId('results').waitFor();
  const before = await readSave(page);
  await page.getByTestId('retry').dblclick();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.waitForTimeout(300);
  const after = await readSave(page);
  expect(after.ads.runsSinceInterstitial).toBe(before.ads.runsSinceInterstitial + 1);
  expect(await page.locator('.hud').count()).toBe(1);
});

test('부활 광고 시청 중엔 결과 버튼이 잠기고, 광고를 닫으면 다시 고를 수 있다', async ({ page }) => {
  await startRun(page);
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = false;
    w.player.hp = 0;
  });
  await page.getByTestId('dead').waitFor();
  await page.getByTestId('revive').click();
  await page.getByTestId('mock-ad').waitFor();
  await expect(page.getByTestId('giveup')).toBeDisabled();
  await page.getByTestId('ad-skip').click();
  await expect(page.getByTestId('giveup')).toBeEnabled();
  expect(await page.evaluate(() => window.__app!.world!.state)).toBe('dead');
  await page.getByTestId('giveup').click();
  await page.getByTestId('results').waitFor();
  expect((await readSave(page)).stats.runs).toBe(1);
});
