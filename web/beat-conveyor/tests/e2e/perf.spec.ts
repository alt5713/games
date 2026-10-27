import { expect, test } from '@playwright/test';
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { autoplay, seedSave } from './helpers';

test.describe.configure({ mode: 'serial' });

test('static bundle stays under 3MB', async ({ browserName: _b }, info) => {
  test.skip(info.project.name !== 'desktop', 'once is enough');
  const root = join(process.cwd(), 'dist');
  const walk = (d: string): number => readdirSync(d).reduce((s, f) => {
    const p = join(d, f);
    return s + (statSync(p).isDirectory() ? walk(p) : statSync(p).size);
  }, 0);
  const total = walk(root);
  info.annotations.push({ type: 'bundle', description: `${(total / 1024).toFixed(0)} KB` });
  expect(total).toBeLessThan(3 * 1024 * 1024);
});

test('largest level keeps per-frame CPU cost within the 60fps budget', async ({ page }, info) => {
  await seedSave(page, { unlocked: 39 });
  await page.goto('/?level=40');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  await page.evaluate(() => window.__beat!.frameCost());
  const end = Date.now() + 5000;
  while (Date.now() < end) {
    const tap = await page.evaluate(() => window.__beat?.suggestTap() ?? null);
    if (tap) await page.mouse.click(tap.x, tap.y);
    await page.waitForTimeout(150);
  }
  const cost = await page.evaluate(() => window.__beat!.frameCost());
  const fps = await page.evaluate(() => window.__beat!.fps());
  const msg = `L40 game update avg ${cost.updateAvgMs.toFixed(2)}ms / max ${cost.updateMaxMs.toFixed(1)}ms; whole frame incl. software-GL submit avg ${cost.avgMs.toFixed(1)}ms; headless fps ${fps.toFixed(1)} (${cost.frames} frames)`;
  info.annotations.push({ type: 'perf', description: msg });
  console.info(`[perf:${info.project.name}] ${msg}`);
  // 60fps 한 프레임 = 16.7ms. 우리 로직/연출 갱신은 그 1/4 이하를 예산으로 잡는다.
  // (헤드리스는 GPU 없이 SwiftShader 로 그리므로 전체 프레임 시간·fps 는 참고값)
  expect(cost.updateAvgMs).toBeLessThan(4);
});

test('replaying a level does not leak game objects', async ({ page }) => {
  test.setTimeout(180_000);
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.evaluate(() => window.__beat!.setSpeed(4));
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  const first = await page.evaluate(() => window.__beat!.objectCount());
  for (let i = 0; i < 3; i++) {
    expect((await autoplay(page))?.status).toBe('won');
    await page.click('[data-action="replay"]');
    await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  }
  const after = await page.evaluate(() => window.__beat!.objectCount());
  expect(after).toBeLessThanOrEqual(first + 2);
});
