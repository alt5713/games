import { test, expect, type Page } from '@playwright/test';
import { createInitialState } from '../src/core/state';
import { HOUR } from '../src/core/time';
import { serialize } from '../src/core/save';
import { tap } from './helpers';

const T0 = new Date('2026-10-31T10:00:00').getTime();

/** 저장을 미리 넣고 연다(튜토리얼 끝난 병) */
async function openWith(page: Page, edit: (s: ReturnType<typeof createInitialState>) => void) {
  const s = createInitialState(T0, 42);
  s.tutorial = 6;
  s.homeHintShown = true;
  s.neighbors.bangul = { status: 'resident', hints: ['layer', 'plant', 'decor'], intimacy: 1 };
  s.stats.moveIns = 1;
  edit(s);
  await page.clock.install({ time: new Date(T0 + 60_000) });
  await page.addInitScript((txt) => { if (!sessionStorage.getItem('seeded')) { localStorage.setItem('gbv.save', txt); sessionStorage.setItem('seeded', '1'); } }, serialize(s));
  await page.goto('./');
  await page.locator('.modal [data-act=close-modal]').click({ timeout: 3000 }).catch(() => {});
}

test('거두기: 식물이 튀어 오르고 재료 아이콘이 상태바로 날아간다', async ({ page }) => {
  await openWith(page, () => {});
  await tap(page, 'soil:5');
  await expect(page.locator('.fx.pop')).toHaveCount(1);
  await expect(page.locator('.fx.fly .fly-ico').first()).toBeAttached();
  // 연출 조각은 끝나면 사라진다(쌓이지 않음)
  await page.clock.runFor(2000);
  await expect(page.locator('.fx-layer .fx')).toHaveCount(0, { timeout: 5000 });
});

test('심기·물: 흙 알갱이·물방울 조각', async ({ page }) => {
  await openWith(page, () => {});
  await page.click('[data-act=mode-plant]');
  await page.locator('[data-seed=dewbell]').click();
  await tap(page, 'soil:0');
  await expect(page.locator('.fx-layer .fx.p').first()).toBeAttached();
  await page.click('[data-act=mode-water]');
  await tap(page, 'soil:0');
  await expect(page.locator('.fx i.drop').first()).toBeAttached();
});

test('손님 도착: 병 입구에서 짧은 대사', async ({ page }) => {
  await openWith(page, (s) => { s.nextGuestAt = T0 + HOUR; s.lastSeen = T0 + 50_000; s.maxSeen = T0 + 50_000; });
  await page.clock.fastForward('01:01:00');
  await expect(page.locator('.fx-say')).toBeVisible({ timeout: 5000 });
  await expect(page.locator('.bubble')).toBeVisible();
});

test('이사 축하: 꽃잎 색종이, 층 열기: 큰 글자 띠', async ({ page }) => {
  await openWith(page, (s) => {
    s.stats.harvests = 2;
    s.guest = { id: 'kkomul', arrivedAt: T0, gifted: true };
    s.neighbors.kkomul.status = 'met';
    s.layers.soil.cells[0] = { plant: { id: 'tinyberry', plantedAt: T0 - 9 * HOUR, watered: false } };
    s.layers.soil.cells[1] = { plant: { id: 'tinyberry', plantedAt: T0 - HOUR, watered: false } };
    s.items = { petal_cushion: 1 };
  });
  // 세 번째 수확 → 이끼 언덕 열림 띠
  await tap(page, 'soil:0');
  await expect(page.locator('.fx-banner')).toContainText('이끼 언덕', { timeout: 5000 });
  // 푹신한 것을 놓으면 꼬물 이사 → 색종이 + 축하 창
  await page.click('[data-act=layer-down]');
  await page.click('[data-act=mode-decor]');
  await page.locator('[data-item=petal_cushion]').click();
  await tap(page, 'soil:3');
  await expect(page.locator('.fx-layer .fx.p').first()).toBeAttached();
  await expect(page.locator('.modal')).toContainText('이사 왔어요', { timeout: 5000 });
});
