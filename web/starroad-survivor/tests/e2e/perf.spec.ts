import { expect, test } from '@playwright/test';
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { seedSave, waitLobby } from './helpers';

/**
 * 저사양 성능: 적 300 + 무기 11종을 띄우고 CPU 4배 감속(저가형 안드로이드 가정)에서
 * 로직 프레임 비용(World.step 묶음)을 측정한다. 헤드리스는 GPU 가 없어 렌더 fps 는 참고치로만 기록한다.
 */
test('적 300 + 무기 11종, CPU 4배 감속에서 로직 비용 측정', async ({ page }, info) => {
  test.skip(info.project.name !== 'mobile-portrait', '모바일 프로젝트에서만 측정');
  await seedSave(page, { settings: { lang: 'ko', sound: false, shake: false, lowFx: true } });
  await waitLobby(page);
  await page.getByTestId('start').click();
  await page.waitForFunction(() => window.__app?.world?.state === 'playing');
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 4 });
  await page.evaluate(() => {
    const w = window.__app!.world!;
    w.god = true;
    w.spawningEnabled = false;
    // 무기 슬롯은 6칸이지만 부하 측정을 위해 11종 모두 붙인다
    for (const id of ['orbit', 'ring', 'comet', 'beam', 'ribbon', 'aura', 'spark', 'mine', 'slash', 'homing'] as const) w.addWeapon(id);
    w.enemies.clear(); // 시작 직후 생긴 적을 비우고 정확히 300 마리
    // 적 체력을 크게 해서 300 마리가 유지되게 한다
    for (let i = 0; i < 300; i++) {
      const a = (i / 300) * Math.PI * 2;
      const r = 140 + (i % 12) * 30;
      const e = w.spawnEnemy((['drop', 'wing', 'wisp', 'hulk'] as const)[i % 4], w.player.x + Math.cos(a) * r, w.player.y + Math.sin(a) * r)!;
      e.hp = e.maxHp = 1e9;
    }
  });
  await page.waitForTimeout(1500);
  const m = await page.evaluate(async () => {
    const s = window.__app!.scene;
    const samples: number[] = [];
    const frames: number[] = [];
    const steps: number[] = [];
    for (let i = 0; i < 20; i++) {
      await new Promise((r) => setTimeout(r, 150));
      samples.push(s.logicMs);
      frames.push(s.frameMs);
      steps.push(s.stepMs);
    }
    const avg = (a: number[]) => a.reduce((x, y) => x + y, 0) / a.length;
    return { enemies: window.__app!.world!.enemies.count, logicMs: avg(samples), stepMs: avg(steps), frameMs: avg(frames), projectiles: window.__app!.world!.projectiles.count };
  });
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 1 });
  console.info(`[perf] enemies=${m.enemies} projectiles=${m.projectiles} step=${m.stepMs.toFixed(2)}ms logic=${m.logicMs.toFixed(2)}ms/frame (CPU x4) frame=${m.frameMs.toFixed(1)}ms`);
  info.annotations.push({ type: 'perf', description: JSON.stringify(m) });
  expect(m.enemies).toBe(300);
  // 60fps 에선 프레임당 step 1회: 프레임 예산 16.7ms 중 로직은 1/2 이하.
  // (헤드리스는 GPU 가 없어 프레임 간격이 길고 한 프레임에 step 이 여러 번 돌므로 프레임당 합계가 아닌 step 1회 비용으로 본다)
  expect(m.stepMs).toBeLessThan(8);
});

test('번들 크기 3MB 미만 (dist/)', async () => {
  const root = new URL('../../dist/', import.meta.url).pathname;
  const walk = (d: string): number => readdirSync(d).reduce((s, n) => s + (statSync(join(d, n)).isDirectory() ? walk(join(d, n)) : statSync(join(d, n)).size), 0);
  const total = walk(root);
  console.info(`[bundle] ${(total / 1024).toFixed(1)} KB`);
  expect(total).toBeLessThan(3 * 1024 * 1024);
});

test('PWA manifest 와 아이콘', async ({ page, request }) => {
  await page.goto('/');
  const href = await page.locator('link[rel=manifest]').getAttribute('href');
  const res = await request.get(href!);
  expect(res.ok()).toBe(true);
  const man = await res.json();
  expect(man.orientation).toBe('portrait');
  expect(man.display).toBe('standalone');
  for (const ic of man.icons) expect((await request.get(ic.src)).ok()).toBe(true);
  expect((await request.get('sw.js')).ok()).toBe(true);
});
