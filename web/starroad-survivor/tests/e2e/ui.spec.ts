import { expect, test, type Page } from '@playwright/test';
import { seedSave, waitLobby } from './helpers';

/** 폴리싱 P8: 터치 영역 44px, 모바일 세로 한 손 조작, 접근성 설정 */

async function smallButtons(page: Page): Promise<string[]> {
  return page.evaluate(() => {
    const out: string[] = [];
    for (const el of document.querySelectorAll<HTMLElement>('#ui-root button')) {
      const r = el.getBoundingClientRect();
      const st = getComputedStyle(el);
      if (r.width === 0 || st.visibility === 'hidden' || st.display === 'none') continue;
      if (r.width < 44 || r.height < 44) out.push(`${el.dataset.testid ?? el.className} ${Math.round(r.width)}x${Math.round(r.height)}`);
    }
    return out;
  });
}

test('모든 탭·모달의 버튼은 44×44px 이상', async ({ page }) => {
  await seedSave(page, { shards: 2000, purchases: [] });
  await waitLobby(page);
  for (const tab of ['home', 'practice', 'missions', 'upgrade', 'shop', 'settings']) {
    await page.getByTestId(`tab-${tab}`).click();
    expect(await smallButtons(page), tab).toEqual([]);
  }
  await page.getByTestId('tab-home').click();
  await page.getByTestId('start').click();
  await page.getByTestId('coach-skip').click();
  expect(await smallButtons(page), 'hud').toEqual([]);
  await page.getByTestId('pause').click();
  expect(await smallButtons(page), 'pause').toEqual([]);
  await page.getByTestId('resume').click();
  await page.evaluate(() => window.__app!.world!.addXp(window.__app!.world!.xpNext));
  await page.getByTestId('levelup').waitFor();
  expect(await smallButtons(page), 'levelup').toEqual([]);
  await page.getByTestId('choice-0').click();
  await page.evaluate(() => (window.__app!.world!.player.hp = 0));
  await page.getByTestId('dead').waitFor();
  expect(await smallButtons(page), 'dead').toEqual([]);
  await page.getByTestId('giveup').click();
  await page.getByTestId('results').waitFor();
  expect(await smallButtons(page), 'results').toEqual([]);
});

test('모바일 세로 한 손: 출발 버튼·레벨업 카드·결과 버튼이 엄지가 닿는 화면 아래쪽 절반에 있다', async ({ page, isMobile }) => {
  test.skip(!isMobile, '모바일');
  await seedSave(page, { tutorial: { step: 3, done: true }, stats: { runs: 1, wins: 0, totalKills: 0, totalShards: 0 } });
  await waitLobby(page);
  const vh = page.viewportSize()!.height;
  const centerY = async (id: string) => {
    const b = (await page.getByTestId(id).boundingBox())!;
    return (b.y + b.height / 2) / vh;
  };
  expect(await centerY('start')).toBeGreaterThan(0.5);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => window.__app!.world!.addXp(window.__app!.world!.xpNext));
  await page.getByTestId('levelup').waitFor();
  expect(await centerY('choice-0')).toBeGreaterThan(0.5);
  await page.getByTestId('choice-0').click();
  await page.getByTestId('pause').click();
  expect(await centerY('resume')).toBeGreaterThan(0.5);
  await page.getByTestId('quit').click();
  await page.getByTestId('results').waitFor();
  expect(await centerY('retry')).toBeGreaterThan(0.5);
  expect(await centerY('to-lobby')).toBeGreaterThan(0.5);
});

test('접근성 설정: 색약 모드·흔들림 끄기·소리 끄기가 즉시 반영되고 저장된다', async ({ page }) => {
  await seedSave(page, { tutorial: { step: 3, done: true } });
  await waitLobby(page);
  await page.getByTestId('tab-settings').click();
  await page.getByTestId('set-colorblind').click();
  await expect(page.getByTestId('set-colorblind')).toHaveAttribute('aria-checked', 'true');
  await page.getByTestId('set-sound').click(); // 기본 seed 는 sound:false → 켬
  await page.getByTestId('set-sound').click(); // 다시 끔
  await expect(page.locator('#ui-root')).toHaveClass(/\bcb\b/);
  const st = await page.evaluate(() => ({ opts: window.__app!.scene.opts, sound: window.__app!.audio.enabled }));
  expect(st).toEqual({ opts: { lowFx: false, shake: false, colorblind: true }, sound: false });
  // 색약 모드에서 적 탄은 고대비 텍스처
  await page.getByTestId('tab-home').click();
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    w.fireShot(w.player.x + 200, w.player.y, 0, 0, 1, 8, 5);
  });
  await page.waitForTimeout(200);
  expect(await page.evaluate(() => (window.__app!.scene as unknown as { shotImgs: { texture: { key: string } }[] }).shotImgs[0].texture.key)).toBe('shot_cb');
  await page.reload();
  await page.getByTestId('lobby').waitFor();
  expect(await page.evaluate(() => window.__app!.save.settings.colorblind)).toBe(true);
});

test('동작 줄이기(prefers-reduced-motion)를 켠 기기에서 처음 시작하면 화면 흔들림이 꺼져 있다', async ({ browser }) => {
  const ctx = await browser.newContext({ reducedMotion: 'reduce' });
  const page = await ctx.newPage();
  await page.goto('/');
  await page.getByTestId('lobby').waitFor();
  expect(await page.evaluate(() => window.__app!.save.settings.shake)).toBe(false);
  await ctx.close();
});
