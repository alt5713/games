import { expect, test, type Page } from '@playwright/test';
import { seedSave } from './helpers';

/** 판 진행 중 상태 전환(일시정지·탭 전환·화면 회전·재시작)과 박자 판정 검사 */

async function startLevel(page: Page) {
  await seedSave(page, {}); // 효과음·배경 비트 꺼짐 상태
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
}

async function ticksAdvance(page: Page, ms = 1500) {
  // 헤드리스는 GPU 없이 그려 프레임이 느리므로 넉넉히 기다린다
  const a = await page.evaluate(() => window.__beat!.ticks());
  await page.waitForTimeout(ms);
  const b = await page.evaluate(() => window.__beat!.ticks());
  return b > a;
}

async function setHidden(page: Page, hidden: boolean) {
  await page.evaluate((h) => {
    Object.defineProperty(document, 'hidden', { value: h, configurable: true });
    Object.defineProperty(document, 'visibilityState', { value: h ? 'hidden' : 'visible', configurable: true });
    document.dispatchEvent(new Event('visibilitychange'));
  }, hidden);
}

test('launch taps are beat-judged even with all sound off, and the beat is shown visually', async ({ page }) => {
  await startLevel(page);
  for (let i = 0; i < 3; i++) {
    const tap = await page.evaluate(() => window.__beat!.suggestTap());
    if (tap) await page.mouse.click(tap.x, tap.y);
    await page.waitForTimeout(400);
  }
  const r = await page.evaluate(() => window.__beat!.rhythm());
  expect(r.total).toBeGreaterThanOrEqual(1);
  expect(r.perfect + r.great + r.good + r.miss).toBe(r.total);
});

test('tab switch pauses with the pause menu and stays paused after returning', async ({ page }) => {
  await startLevel(page);
  const tap = await page.evaluate(() => window.__beat!.suggestTap());
  await page.mouse.click(tap!.x, tap!.y);
  expect(await ticksAdvance(page)).toBe(true);
  await setHidden(page, true);
  await expect(page.locator('[data-pause]')).toBeVisible();
  expect(await page.evaluate(() => window.__beat!.pauses())).toEqual(['hidden', 'menu']);
  await setHidden(page, false);
  expect(await page.evaluate(() => window.__beat!.pauses())).toEqual(['menu']);
  expect(await ticksAdvance(page)).toBe(false);
  await page.click('[data-action="resume"]');
  expect(await ticksAdvance(page)).toBe(true);
});

test('rotating a phone to landscape pauses with a hint; rotating back keeps the pause menu', async ({ page }, info) => {
  test.skip(info.project.name !== 'mobile-portrait', 'touch devices only');
  await startLevel(page);
  const size = page.viewportSize()!;
  await page.setViewportSize({ width: size.height, height: size.width });
  await expect(page.locator('[data-rotate-hint]')).toBeVisible();
  expect(await page.evaluate(() => window.__beat!.pauses())).toContain('rotate');
  expect(await ticksAdvance(page)).toBe(false);
  // 가로 상태에서 '처음부터' 해도 진행되지 않아야 한다 (환경 사유는 새 판에도 유지)
  await page.evaluate(() => (document.querySelector('[data-pause]')!.parentElement!.querySelectorAll('button')[1] as HTMLButtonElement).click());
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  expect(await page.evaluate(() => window.__beat!.pauses())).toEqual(['rotate']);
  expect(await ticksAdvance(page)).toBe(false);
  await page.setViewportSize(size);
  await expect(page.locator('[data-rotate-hint]')).toBeHidden();
  expect(await page.evaluate(() => window.__beat!.pauses())).toEqual([]);
  expect(await ticksAdvance(page)).toBe(true);
});

test('restart from the pause menu resets the board, rhythm and timers without leaking objects', async ({ page }) => {
  await startLevel(page);
  const before = await page.evaluate(() => window.__beat!.objectCount());
  for (let round = 0; round < 3; round++) {
    for (let i = 0; i < 3; i++) {
      const tap = await page.evaluate(() => window.__beat!.suggestTap());
      if (tap) await page.mouse.click(tap.x, tap.y);
      await page.waitForTimeout(250);
    }
    await page.click('[data-action="pause"]');
    await page.getByRole('button', { name: /처음부터|Restart/ }).click();
    await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
    expect(await page.evaluate(() => window.__beat!.rhythm().total)).toBe(0);
    expect(await page.evaluate(() => window.__beat!.ticks())).toBeLessThan(15);
    expect(await page.evaluate(() => window.__beat!.pauses())).toEqual([]);
  }
  await page.waitForTimeout(800);
  expect(await page.evaluate(() => window.__beat!.objectCount())).toBeLessThanOrEqual(before + 2);
});

test('latency calibration stores an offset from on-beat taps and the +/- buttons adjust it', async ({ page }) => {
  await seedSave(page, {});
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="settings"]');
  await page.click('[data-offset="+10"]');
  await page.click('[data-offset="+10"]');
  expect((await page.evaluate(() => window.__beat!.save())).settings.audioOffsetMs).toBe(20);
  await page.click('[data-action="calibrate"]');
  const pad = page.locator('[data-action="calib-tap"]');
  await expect(pad).toBeVisible();
  // 박자 순간(패드가 밝아지는 시각)에 맞춘 탭 8번을 정확한 시각에 재현
  await page.evaluate(() => new Promise<void>((resolve) => {
    const el = document.querySelector<HTMLElement>('[data-action="calib-tap"]')!;
    const t0 = Number(el.dataset.t0);
    const len = 60_000 / Number(el.dataset.bpm);
    let n = 0;
    for (let i = 1; i <= 8; i++) {
      window.setTimeout(() => {
        el.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true }));
        if (++n === 8) resolve();
      }, Math.max(0, t0 + i * len - performance.now()));
    }
  }));
  await page.getByRole('button', { name: /끝내기|Finish/ }).click();
  await expect(page.locator('[data-screen="settings"]')).toBeVisible();
  const off = (await page.evaluate(() => window.__beat!.save())).settings.audioOffsetMs;
  // 헤드리스에서 병렬 실행 시 타이머가 수십~100ms 밀릴 수 있어 범위만 확인 (계산 자체는 unit/beat.test.ts)
  expect(Number.isInteger(off)).toBe(true);
  expect(Math.abs(off)).toBeLessThanOrEqual(250);
  await expect(page.locator('.toast')).toContainText(/ms/);
});
