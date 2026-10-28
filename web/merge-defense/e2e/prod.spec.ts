import { expect, test, type Page } from '@playwright/test';

/** Production build checks: no hooks are reachable, and the game still plays. */
const GW = 540;
const GH = 960;

async function tap(page: Page, x: number, y: number) {
  const box = (await page.locator('canvas').boundingBox())!;
  await page.mouse.click(box.x + (x / GW) * box.width, box.y + (y / GH) * box.height);
}

const readSave = (page: Page) => page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? 'null'));

test('production build boots without debug hooks, even with ?debug=1', async ({ page, request }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/?debug=1');
  await expect(page.locator('canvas')).toBeVisible();
  await page.waitForTimeout(1500);
  const globals = await page.evaluate(() => {
    const w = window as unknown as Record<string, unknown>;
    return { game: typeof w.__game, md: typeof w.__md, flag: typeof w.__srDebug };
  });
  expect(globals).toEqual({ game: 'undefined', md: 'undefined', flag: 'undefined' });
  const html = await (await request.get('/')).text();
  const scripts = [...html.matchAll(/src="\.?\/?(assets\/[^"]+\.js)"/g)].map((m) => m[1]);
  expect(scripts.length).toBeGreaterThan(0);
  for (const s of scripts) expect(await (await request.get('/' + s)).text()).not.toContain('__md');
  expect(errors).toEqual([]);
});

test('production build plays a run and saves progress', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/');
  await expect(page.locator('canvas')).toBeVisible();
  await page.waitForTimeout(1000);
  await tap(page, GW / 2, 330); // chapter 1
  await page.waitForTimeout(800);
  await tap(page, 494, 92); // pause
  await page.waitForTimeout(300);
  await tap(page, GW / 2, 570); // quit
  await expect.poll(async () => (await readSave(page))?.stats?.runs).toBe(1);
  const save = await readSave(page);
  expect(typeof save.sum).toBe('string');
  expect(errors).toEqual([]);
});

test('production build runs under the CSP from firebase.json', async ({ page }) => {
  const fs = await import('node:fs');
  const cfg = JSON.parse(fs.readFileSync('firebase.json', 'utf8'));
  const all = cfg.hosting.headers.flatMap((h: { headers: { key: string; value: string }[] }) => h.headers);
  const csp = all.find((h: { key: string }) => h.key === 'Content-Security-Policy').value as string;
  await page.route('**/*', async (route) => {
    const res = await route.fetch();
    await route.fulfill({ response: res, headers: { ...res.headers(), 'content-security-policy': csp } });
  });
  const violations: string[] = [];
  await page.exposeFunction('__cspViolation', (v: string) => violations.push(v));
  await page.addInitScript(() => {
    document.addEventListener('securitypolicyviolation', (e) => (window as unknown as { __cspViolation: (v: string) => void }).__cspViolation(`${e.violatedDirective} ${e.blockedURI}`));
  });
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('/');
  await expect(page.locator('canvas')).toBeVisible();
  await tap(page, GW / 2, 330);
  await page.waitForTimeout(1500);
  expect(violations).toEqual([]);
  expect(errors).toEqual([]);
});
