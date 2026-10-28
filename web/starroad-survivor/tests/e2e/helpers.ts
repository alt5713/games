/* eslint-disable @typescript-eslint/no-explicit-any */
import type { Page } from '@playwright/test';

export const SAVE_KEY = 'starroad.survivor.save';

/** 첫 로드에만 저장 데이터를 심는다 (새로고침 시 유지 확인용). 체크섬 없는 v2 형식 → 앱이 v3 로 마이그레이션 */
export async function seedSave(page: Page, patch: Record<string, unknown>) {
  await page.addInitScript(
    ([key, p]) => {
      if (sessionStorage.getItem('__seeded')) return;
      sessionStorage.setItem('__seeded', '1');
      const now = Date.now();
      const base = {
        version: 2, shards: 0, meta: {}, unlocked: ['lumi'], selected: 'lumi', costume: {},
        idle: { level: 1, stored: 0, lastTickAt: now, lastSeenAt: now },
        best: { time: 0, kills: 0, level: 0 }, stats: { runs: 0, wins: 0, totalKills: 0, totalShards: 0 },
        ads: { removed: false, runsSinceInterstitial: 0 }, purchases: [],
        settings: { lang: 'ko', sound: false, shake: false, lowFx: false },
      };
      localStorage.setItem(key as string, JSON.stringify({ ...base, ...(p as object) }));
    },
    [SAVE_KEY, patch] as const,
  );
}

/** 저장 본문 읽기 (v3 봉투 { version, sum, data } 안의 data) */
export async function readSave(page: Page): Promise<Record<string, any>> {
  return page.evaluate((k) => {
    const raw = JSON.parse(localStorage.getItem(k)!);
    return raw.data ?? raw;
  }, SAVE_KEY);
}

export async function waitLobby(page: Page) {
  await page.goto('/');
  await page.getByTestId('lobby').waitFor();
}

/** 화면 좌표 → 페이지 좌표 (캔버스는 FIT 스케일) */
export async function canvasPoint(page: Page, gx: number, gy: number) {
  return page.evaluate(([x, y]) => {
    const c = document.querySelector('#game-root canvas')!.getBoundingClientRect();
    return { x: c.left + (x / 540) * c.width, y: c.top + (y / 960) * c.height };
  }, [gx, gy] as const);
}

/** 실제 터치(모바일) 또는 마우스(데스크톱)로 끌기 */
export async function drag(page: Page, from: { x: number; y: number }, to: { x: number; y: number }, holdMs: number, touch: boolean) {
  if (touch) {
    const cdp = await page.context().newCDPSession(page);
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: from.x, y: from.y }] });
    for (let i = 1; i <= 5; i++) {
      const x = from.x + ((to.x - from.x) * i) / 5;
      const y = from.y + ((to.y - from.y) * i) / 5;
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x, y }] });
    }
    await page.waitForTimeout(holdMs);
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  } else {
    await page.mouse.move(from.x, from.y);
    await page.mouse.down();
    await page.mouse.move(to.x, to.y, { steps: 5 });
    await page.waitForTimeout(holdMs);
    await page.mouse.up();
  }
}

/** 남은 시간을 시뮬레이션으로 빨리 감는다 (무적) */
export async function fastForward(page: Page, seconds: number) {
  await page.evaluate((sec) => {
    const w = window.__app!.world!;
    w.god = true;
    for (let i = 0; i < sec * 60 && (w.state === 'playing' || w.state === 'levelup'); i++) {
      w.step(1 / 60);
      if (w.state === 'levelup') w.choose(0);
    }
  }, seconds);
}
