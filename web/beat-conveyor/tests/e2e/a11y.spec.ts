import { expect, test, type Page } from '@playwright/test';
import { seedSave } from './helpers';

/** 화면에 보이는 모든 버튼이 44x44 CSS px 이상인지 (모바일 세로) */
async function smallButtons(page: Page): Promise<string[]> {
  return page.evaluate(() =>
    [...document.querySelectorAll<HTMLElement>('#ui-root button')]
      .filter((b) => b.offsetParent !== null)
      .map((b) => ({ b, r: b.getBoundingClientRect() }))
      .filter(({ r }) => r.width > 0 && (r.width < 43.5 || r.height < 43.5))
      .map(({ b, r }) => `${(b.textContent ?? '').trim().slice(0, 20) || b.getAttribute('aria-label')} ${r.width.toFixed(0)}x${r.height.toFixed(0)}`),
  );
}

/** 글자가 버튼 밖으로 넘치는지 (긴 번역 문구 점검) */
async function overflowing(page: Page): Promise<string[]> {
  return page.evaluate(() =>
    [...document.querySelectorAll<HTMLElement>('#ui-root .btn, #ui-root .booster')]
      .filter((b) => {
        if (b.offsetParent === null) return false;
        // 수량 배지(.count)는 일부러 모서리 밖에 걸쳐 그리므로 재는 동안 숨긴다
        const badge = b.querySelector<HTMLElement>('.count');
        if (badge) badge.style.display = 'none';
        const over = b.scrollWidth > b.clientWidth + 2;
        if (badge) badge.style.display = '';
        return over;
      })
      .map((b) => (b.textContent ?? '').trim().slice(0, 30)),
  );
}

for (const lang of ['ko', 'en'] as const) {
  test(`touch targets >= 44px and no overflowing labels on every screen (${lang})`, async ({ page }, info) => {
    test.skip(info.project.name !== 'mobile-portrait', 'phone portrait only');
    await seedSave(page, { unlocked: 12, cleared: [0, 1, 2], settings: { lang, sfx: false, music: false, glyphs: false } });
    await page.goto('/');
    await page.waitForFunction(() => window.__beat?.ready);
    const check = async (where: string) => {
      await page.waitForTimeout(400); // 팝업 확대 애니메이션(scale .85→1)이 끝난 뒤 측정
      expect(await smallButtons(page), where).toEqual([]);
      expect(await overflowing(page), where).toEqual([]);
    };
    await check('title');
    for (const [action, screen] of [['levels', 'levels'], ['settings', 'settings'], ['shop', 'shop'], ['achievements', 'achievements']]) {
      await page.click(`[data-action="${action}"]`);
      await expect(page.locator(`[data-screen="${screen}"]`)).toBeVisible();
      await check(screen);
      await page.click('.topbar .btn.icon');
    }
    await page.click('[data-action="daily"]');
    await check('daily');
    await page.keyboard.press('Escape');
    await page.goto('/?level=12');
    await page.waitForFunction(() => window.__beat?.ready);
    await page.click('[data-action="play"]');
    await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
    await check('game hud');
    await page.click('[data-action="pause"]');
    await check('pause');
  });
}

test('colour-symbol option draws a symbol on every block', async ({ page }) => {
  await seedSave(page, {});
  await page.goto('/');
  await page.waitForFunction(() => window.__beat?.ready);
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  const blocks = (await page.evaluate(() => window.__beat!.status()))!.remaining;
  const plain = await page.evaluate(() => window.__beat!.objectCount());
  await page.click('[data-action="pause"]');
  await page.getByRole('button', { name: /레벨 나가기|Quit level/ }).click();
  await page.click('[data-action="settings"]');
  await page.click('[data-setting="settings.colorGlyphs"]');
  await expect(page.locator('[data-setting="settings.colorGlyphs"]')).toHaveAttribute('aria-pressed', 'true');
  await page.click('.topbar .btn.icon');
  await page.click('[data-action="play"]');
  await page.waitForFunction(() => window.__beat?.status()?.status === 'playing');
  expect(await page.evaluate(() => window.__beat!.objectCount())).toBeGreaterThanOrEqual(plain + blocks);
});
