import { test, expect, type Page } from '@playwright/test';
import { encodeSeedCode } from '../src/core/share';

const cell = (page: Page, id: string) => page.locator(`[data-cell="${id}"] .cell-hit`);

async function rubFog(page: Page) {
  const fog = page.locator('canvas.fog');
  const box = (await fog.boundingBox())!;
  await page.mouse.move(box.x + 10, box.y + 10);
  await page.mouse.down();
  for (let y = 20; y < box.height; y += 45) {
    await page.mouse.move(box.x + 15, box.y + y, { steps: 2 });
    await page.mouse.move(box.x + box.width - 15, box.y + y, { steps: 5 });
  }
  await page.mouse.up();
}

async function dragTo(page: Page, from: string, to: string) {
  const a = (await page.locator(from).first().boundingBox())!;
  const b = (await page.locator(to).boundingBox())!;
  await page.mouse.move(a.x + a.width / 2, a.y + a.height / 2);
  await page.mouse.down();
  await page.mouse.move(b.x + b.width / 2, b.y + b.height / 2, { steps: 12 });
  await page.mouse.up();
}

test('첫 실행부터 이사·꾸미기·수확·사진·저장 유지까지', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  const external: string[] = [];
  page.on('request', (r) => { const u = r.url(); if (/^https?:/.test(u) && !u.startsWith('http://localhost:4173')) external.push(u); });

  await page.clock.install({ time: new Date('2026-10-31T10:00:00') });
  await page.goto('./');

  // 첫 실행: 김 서린 병
  await expect(page.locator('canvas.fog')).toBeVisible();
  await expect(page.locator('.fog-label')).toContainText('문질러');

  // 닦기
  await rubFog(page);
  await expect(page.locator('canvas.fog')).toHaveCount(0, { timeout: 5000 });
  await expect(page.locator('.tip')).toContainText('물');

  // 물 → 방울이 깨어나 병 입구에 손님으로
  await page.click('[data-act=mode-water]');
  await cell(page, 'soil:0').click({ force: true });
  await expect(page.locator('.bubble')).toContainText('방울');

  // 인사 → 다 자란 클로버 거두기 → 건네기 → 힌트
  await page.click('.bubble');
  await page.click('[data-act=close-modal]');
  await page.click('[data-act=layer-down]');
  await page.click('[data-act=layer-down]');
  await cell(page, 'soil:5').click({ force: true });
  await expect(page.locator('.toast').last()).toContainText('거둠');
  await page.click('.bubble');
  await page.click('[data-act=give]');
  await expect(page.locator('.modal')).toContainText('이런 칸을 좋아해요');
  await page.click('[data-act=close-modal]');

  // 심기: 클로버 씨앗을 끌어다 놓기
  await page.click('[data-act=mode-plant]');
  await dragTo(page, '[data-seed=clover]', '[data-cell="soil:1"] .cell-hit');
  await expect(page.locator('[data-cell="soil:1"] .plant')).toHaveCount(1);

  // 꾸미기: 조약돌 의자를 만들어 놓으면 방울 이사
  await page.click('[data-act=mode-decor]');
  await page.click('[data-act=dtab-craft]');
  await page.click('[data-act="craft:pebble_stool"]');
  await dragTo(page, '[data-item=pebble_stool]', '[data-cell="soil:2"] .cell-hit');
  await expect(page.locator('.modal')).toContainText('이사 왔어요', { timeout: 5000 });
  await page.click('[data-act=close-modal]');
  // 첫 이사 뒤 홈 화면 추가 안내
  await expect(page.locator('.modal')).toContainText('홈 화면');
  await page.click('.modal [data-act=close-modal]');
  await expect(page.locator('[data-cell="soil:2"] g[transform]')).not.toHaveCount(0);

  // 두 번 탭 회전
  await cell(page, 'soil:2').click({ force: true });
  await page.click('[data-act=rotate-sel]');
  await page.click('[data-act=mode-decor]');

  // 시간 경과 모킹(3시간) 후 거두기
  await page.clock.fastForward('03:01:00');
  await page.click('[data-act=lid]');
  await expect(page.locator('.modal')).toContainText('뚜껑을 살짝 닫아 둘게요');
  await page.click('[data-act=close-modal]');
  await cell(page, 'soil:1').click({ force: true });
  await expect(page.locator('.toast').last()).toContainText('클로버 새싹 거둠');

  // 사진
  await page.click('[data-act=photo]');
  await expect(page.locator('img.photo-preview')).toBeVisible({ timeout: 10000 });
  const w = await page.locator('img.photo-preview').evaluate((img: HTMLImageElement) => img.naturalWidth);
  expect(w).toBe(1080);
  await page.click('[data-act=close-modal]');

  // 새로고침 후 저장 유지
  await page.reload();
  await page.locator('.fog-label button').click({ timeout: 3000 }).catch(() => {});
  await page.locator('[data-act=close-modal]').click({ timeout: 3000 }).catch(() => {});
  await page.click('[data-act=dex]');
  await expect(page.locator('.modal')).toContainText('이웃 도감 1/8');
  await page.click('[data-act="dexsel:bangul"]');
  await expect(page.locator('.dex-detail')).toContainText('돌로 만든');
  await page.click('[data-act=close-modal]');
  await expect(page.locator('[data-neighbor=bangul]')).toHaveCount(1);
  await expect(page.locator('[data-cell="soil:2"] g[transform]')).not.toHaveCount(0);

  expect(errors).toEqual([]);
  expect(external).toEqual([]);
});

test('씨앗 나눔 링크는 한 번만 받는다', async ({ page }) => {
  const code = encodeSeedCode('starvine', 'abc123');
  await page.goto('./?seed=' + code);
  await expect(page.locator('.toast').first()).toContainText('씨앗 선물을 받았어요');
  await expect(page).not.toHaveURL(/seed=/);
  await page.goto('./?seed=' + code);
  await expect(page.locator('.toast').first()).toContainText('이미 받은');
  await page.goto('./?seed=00-abcdef-zz');
  await expect(page.locator('.toast').first()).toContainText('올바르지 않아요');
});

test('병 열쇠 내보내기 → 불러오기', async ({ page }) => {
  await page.goto('./');
  await page.locator('.fog-label button').click();
  await page.click('[data-act=menu]');
  await page.click('[data-act=key-export]');
  const key = await page.locator('#key-out').inputValue();
  expect(key).toMatch(/^GBV\d+\./);
  await page.click('[data-act=close-modal]');
  await page.click('[data-act=menu]');
  await page.click('[data-act=key-import]');
  await page.fill('#key-in', key);
  await page.click('[data-act=key-apply]');
  await expect(page.locator('.toast').last()).toContainText('불러왔어요');
});

test('가게는 예시 데이터·Mock 라벨을 보여 준다', async ({ page }) => {
  await page.goto('./');
  await page.locator('.fog-label button').click();
  await page.click('[data-act=menu]');
  await page.click('[data-act=shop]');
  await expect(page.locator('.modal')).toContainText('예시 데이터');
  await expect(page.locator('.modal')).toContainText('5,900원');
  await expect(page.locator('.modal')).not.toContainText('물뿌리개 한 번 더');
  await page.click('[data-act="buy:cork_set"]');
  await expect(page.locator('.modal')).toContainText('Mock 결제');
  await page.click('[data-act=mock-yes]');
  await expect(page.locator('.modal')).toContainText('가짐');
});
