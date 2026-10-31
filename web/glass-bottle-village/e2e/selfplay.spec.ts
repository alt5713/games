import { test, expect } from '@playwright/test';
import { dragTo, finishTutorial, save, setHidden, tap, wipeAndClose } from './helpers';

test('셀프 플레이 3일: 오프라인 경과·탭 복귀·시계 되돌리기·새로고침', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.clock.install({ time: new Date('2026-10-31T10:00:00') });
  await page.goto('./');
  await finishTutorial(page);

  // 1일째: 이슬방울꽃 심기(3시간)
  await page.click('[data-act=mode-plant]');
  await dragTo(page, '[data-seed=dewbell]', '[data-cell="soil:6"] .cell-hit');
  await expect(page.locator('[data-cell="soil:6"] .plant')).toHaveCount(1);
  await page.click('[data-act=mode-plant]');

  // 탭을 숨긴 채 9시간: 숨긴 동안은 시각이 갱신되지 않아야 한다
  await setHidden(page, true);
  const hiddenAt = (await save(page)).lastSeen;
  await page.clock.fastForward('09:00:00');
  expect((await save(page)).lastSeen).toBe(hiddenAt);
  // 돌아오면 김 서림 + 밤사이 생긴 일
  await setHidden(page, false);
  await expect(page.locator('canvas.fog')).toBeVisible();
  await page.locator('.fog-label button').click();
  await expect(page.locator('.modal')).toContainText('만에 돌아왔네요');
  await expect(page.locator('.modal')).toContainText('다 자랐어요');
  await page.click('.modal [data-act=close-modal]');

  // 다 자란 것 거두기(클로버·이슬방울꽃)
  await tap(page, 'soil:1');
  await tap(page, 'soil:6');
  expect((await save(page)).stats.harvests).toBe(3);
  // 이웃 1명 + 수확 3번 → 이끼 언덕 열림
  expect((await save(page)).layers.moss.open).toBe(true);

  // 2일째 아침: 다음 날 → 물뿌리개 다시 채움, 두 번째 손님(꼬물 또는 똑딱)
  await setHidden(page, true);
  await page.clock.fastForward('14:00:00');
  await setHidden(page, false);
  await page.locator('.fog-label button').click();
  await expect(page.locator('.modal')).toContainText('물뿌리개가 가득 찼어요');
  await page.click('.modal [data-act=close-modal]');
  const day2 = await save(page);
  expect(day2.waterCharges).toBe(5);
  // 첫 이사 뒤 다음 손님은 약 36시간 뒤(예시 값): 뚜껑 화면이 기다릴 시간을 알려 준다
  expect(day2.guest).toBeNull();
  await page.click('[data-act=lid]');
  await expect(page.locator('.modal')).toContainText('다음 손님은 약');
  await page.click('.modal [data-act=close-modal]');

  // 심어 두고 시계를 이틀 되돌려도 오류 없이, 새 날을 다시 받지 않는다
  // 이끼 언덕이 열리며 병이 위층으로 옮겨 갔으므로 흙층으로 내려온다
  await page.click('[data-act=layer-down]');
  await page.click('[data-act=layer-down]');
  await page.click('[data-act=mode-plant]');
  await dragTo(page, '.tray [data-seed]', '[data-cell="soil:7"] .cell-hit');
  await expect(page.locator('[data-cell="soil:7"] .plant')).toHaveCount(1);
  await page.click('[data-act=mode-plant]');
  await page.clock.setSystemTime(new Date('2026-10-30T09:00:00'));
  await page.reload();
  await wipeAndClose(page);
  await page.click('[data-act=layer-down]');
  await page.click('[data-act=layer-down]');
  const back = await save(page);
  expect(back.lastDay).toBe(day2.lastDay);
  expect(back.waterCharges).toBeLessThanOrEqual(5);
  await expect(page.locator('[data-cell="soil:7"] .plant')).toHaveCount(1);

  // 3일째: 병을 닫고(페이지 닫기) 하루 반 뒤에 다시 열기 → 새 날, 식물이 계속 자라 있다
  const ctx = page.context();
  await page.close();
  const p3 = await ctx.newPage();
  p3.on('pageerror', (e) => errors.push(e.message));
  await p3.clock.setSystemTime(new Date('2026-11-02T08:00:00'));
  await p3.goto('./');
  await p3.locator('.fog-label button').click();
  await expect(p3.locator('.modal')).toContainText('밤사이');
  await p3.click('.modal [data-act=close-modal]');
  await expect(p3.locator('.bubble')).toBeVisible();
  const d3 = await save(p3);
  expect(d3.lastDay > day2.lastDay).toBe(true);
  await p3.click('[data-act=layer-down]');
  await p3.click('[data-act=layer-down]');
  await expect(p3.locator('[data-cell="soil:7"] .plant.st3')).toHaveCount(1);

  expect(errors).toEqual([]);
});
