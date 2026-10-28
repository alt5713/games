// Smoke tests for Tiny Dash v1.1 — run with `npm run test:smoke` (local static server, no network needed).
import { test, expect } from '@playwright/test';

const ORIGIN = 'http://127.0.0.1:4173';

// Block every request that leaves the local server and record it (offline rule).
async function guard(page) {
  const log = { external: [], errors: [], audio: [] };
  await page.route('**/*', r => {
    const u = r.request().url();
    if (/\.(mp3|wav|ogg|m4a)(\?|$)/.test(u)) log.audio.push(u);
    if (!u.startsWith(ORIGIN)) { log.external.push(u); return r.abort(); }
    return r.fallback(); // lets a test-specific route (registered earlier) answer
  });
  page.on('pageerror', e => log.errors.push(String(e)));
  page.on('console', m => { if (m.type() === 'error') log.errors.push(m.text()); });
  return log;
}
async function open(page, initScript) {
  const log = await guard(page);
  if (initScript) await page.addInitScript(initScript);
  await page.goto('./');
  await page.waitForFunction(() => window.gameInstance && document.querySelector('canvas'));
  return log;
}
const st = page => page.evaluate(() => { const g = window.gameInstance; return { z: g.playerGrid.z, score: g.score, over: g.isGameOver, theme: g.currentThemeKey, lane: g.lanes.has(Math.round(g.playerGrid.z)) }; });
const wait = ms => new Promise(r => setTimeout(r, ms));
// Force the first lanes to be safe grass so movement tests are deterministic
async function makeSafe(page) {
  await page.evaluate(() => {
    const g = window.gameInstance;
    g.resetGame(false);
    for (let i = 1; i <= 6; i++) { g.removeObject(g.lanes.get(i).group); g.lanes.set(i, Object.assign(createLaneInstance(i, 'grass', g.currentThemeKey, true), {})); g.scene.add(g.lanes.get(i).group); }
  });
}

test.describe('desktop 1280x720', () => {
  test.use({ viewport: { width: 1280, height: 720 } });

  test('loads offline with no errors, no external or audio requests', async ({ page }) => {
    const log = await open(page);
    await wait(800);
    expect(log.errors).toEqual([]);
    expect(log.external).toEqual([]);
    expect(log.audio).toEqual([]);
  });

  test('keyboard moves the player forward', async ({ page }) => {
    await open(page);
    await makeSafe(page);
    await page.keyboard.press('ArrowUp');
    await wait(400);
    expect((await st(page)).z).toBe(1);
  });

  test('B1: restarting right after death does not show a stale GAME OVER modal', async ({ page }) => {
    await open(page);
    await page.evaluate(() => window.gameInstance.triggerGameOver('test', '💥'));
    await wait(100);
    await page.keyboard.press('Enter');
    await wait(1000);
    expect(await page.locator('#modal-overlay').evaluate(e => getComputedStyle(e).display)).toBe('none');
    expect((await st(page)).over).toBe(false);
  });

  test('B2: cannot walk backwards into empty space', async ({ page }) => {
    await open(page);
    await makeSafe(page);
    for (let i = 0; i < 8; i++) { await page.keyboard.press('ArrowDown'); await wait(230); }
    const s = await st(page);
    expect(s.z).toBeGreaterThanOrEqual(-3);
    expect(s.lane).toBe(true);
  });

  test('B3: T during a run does not wipe the run', async ({ page }) => {
    await open(page);
    await page.evaluate(() => { window.gameInstance.score = 20; });
    const before = (await st(page)).theme;
    await page.keyboard.press('t');
    await wait(200);
    const s = await st(page);
    expect(s.score).toBe(20);
    expect(s.theme).toBe(before);
  });

  test('B9: restarts do not overwrite the chosen theme', async ({ page }) => {
    await open(page, () => { if (!sessionStorage.getItem('x')) { localStorage.setItem('tinydash_theme', 'snow'); sessionStorage.setItem('x', '1'); } });
    for (let i = 0; i < 5; i++) {
      await page.evaluate(() => window.gameInstance.triggerGameOver('test'));
      await page.keyboard.press('Enter');
      await wait(100);
    }
    expect(await page.evaluate(() => localStorage.getItem('tinydash_theme'))).toBe('snow');
  });

  test('B4: GPU geometries stay flat across 20 restarts', async ({ page }) => {
    await open(page);
    await wait(300);
    const g0 = await page.evaluate(() => window.gameInstance.renderer.info.memory.geometries);
    for (let i = 0; i < 20; i++) { await page.evaluate(() => window.gameInstance.resetGame(false)); await wait(40); }
    await wait(300);
    const g1 = await page.evaluate(() => window.gameInstance.renderer.info.memory.geometries);
    expect(g1).toBeLessThan(g0 * 1.25);
  });

  test('storage that throws does not break the game', async ({ page }) => {
    const log = await open(page, () => {
      Storage.prototype.getItem = () => { throw new Error('denied'); };
      Storage.prototype.setItem = () => { throw new Error('denied'); };
    });
    await page.evaluate(() => window.gameInstance.triggerGameOver('test'));
    await wait(800);
    expect(log.errors).toEqual([]);
  });

  test('run is saved once on death: best, daily goal and lifetime lanes', async ({ page }) => {
    await open(page);
    await page.evaluate(() => { const g = window.gameInstance; g.score = 12; g.triggerGameOver('test'); });
    await wait(800);
    const save = await page.evaluate(() => JSON.parse(localStorage.getItem('tinydash_save_v1')));
    expect(save.best).toBe(12);
    expect(save.lifetimeLanes).toBe(12);
    expect(save.runs).toBe(1);
    await expect(page.locator('#run-extra')).toContainText('오늘의 목표');
    await expect(page.locator('#run-extra')).toContainText('NEW BEST');
  });

  test('mute: M toggles and persists after reload', async ({ page }) => {
    await open(page);
    await page.keyboard.press('m');
    expect(await page.evaluate(() => sound.isMuted)).toBe(true);
    await expect(page.locator('#mute-btn')).toHaveText('🔇');
    await page.reload();
    await page.waitForFunction(() => window.gameInstance);
    expect(await page.evaluate(() => sound.isMuted)).toBe(true);
  });

  test('ads are disabled: no ad DOM after game over', async ({ page }) => {
    await open(page);
    await page.evaluate(() => window.gameInstance.triggerGameOver('test'));
    await wait(900);
    expect(await page.locator('[data-ad-slot]').count()).toBe(0);
  });

  test('ad placeholders appear only with an enabled test config', async ({ page }) => {
    await page.route('**/js/config.js', r => r.fulfill({ contentType: 'text/javascript', body:
      "const TD_CONFIG = Object.freeze({ ADS_ENABLED: true, SLOTS: { REWARDED_CONTINUE: true, BANNER: true }, CAPS: { CONTINUE_PER_RUN: 1, INVULN_SEC: 2 } }); globalThis.TD_CONFIG = TD_CONFIG;" }));
    await open(page);
    await page.evaluate(() => window.gameInstance.triggerGameOver('test'));
    await wait(900);
    await expect(page.locator('[data-ad-slot="rewarded-continue"]')).toBeVisible();
    await expect(page.locator('[data-ad-slot="banner"]')).toBeVisible();
  });

  test('skins: unlocked by play, change looks only (hitbox unchanged)', async ({ page }) => {
    await open(page, () => localStorage.setItem('tinydash_save_v1', JSON.stringify({ v: 1, best: 30, lifetimeLanes: 300, runs: 5, goalsDone: 3, unlocked: [], daily: null, streak: { count: 0, last: null } })));
    const sizes = await page.evaluate(() => {
      const g = window.gameInstance; const out = {};
      for (const c of CHARACTERS) {
        g.setCharacter(c.id);
        for (const s of ['none', 'gold', 'night', 'crown']) {
          g.setSkin(s);
          const v = new THREE.Box3().setFromObject(g.player).getSize(new THREE.Vector3());
          out[c.id + ':' + s] = [v.x, v.y, v.z].map(n => +n.toFixed(6)).join(',');
        }
      }
      return out;
    });
    for (const c of ['frog', 'duckling', 'hen', 'pig', 'penguin']) {
      for (const s of ['gold', 'night', 'crown']) expect(sizes[c + ':' + s]).toBe(sizes[c + ':none']);
    }
    await page.evaluate(() => window.gameInstance.setSkin('none'));
    await page.locator('#skin-btn').click();
    expect(await page.evaluate(() => window.gameInstance.skinId)).toBe('gold');
  });

  test('locked skin in storage falls back to the default look', async ({ page }) => {
    await open(page, () => localStorage.setItem('tinydash_skin', 'crown'));
    expect(await page.evaluate(() => window.gameInstance.skinId)).toBe('none');
  });

  test('juice: shake after death decays to 0; particle pool stays 48', async ({ page }) => {
    await open(page);
    for (let i = 0; i < 20; i++) { await page.evaluate(() => { const g = window.gameInstance; g.triggerGameOver('t'); g.resetGame(false); }); }
    await page.evaluate(() => window.gameInstance.triggerGameOver('t'));
    await wait(50);
    const s1 = await page.evaluate(() => window.gameInstance.shake);
    await wait(1200);
    const s2 = await page.evaluate(() => ({ shake: window.gameInstance.shake, pool: window.gameInstance.particles.length }));
    expect(s1).toBeGreaterThan(0);
    expect(s2.shake).toBe(0);
    expect(s2.pool).toBe(48);
  });

  test('reduced motion: no screen shake', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await open(page);
    await page.evaluate(() => window.gameInstance.triggerGameOver('t'));
    await wait(50);
    expect(await page.evaluate(() => window.gameInstance.shake)).toBe(0);
  });
});

for (const vp of [{ width: 390, height: 844 }, { width: 360, height: 640 }]) {
  test.describe(`touch ${vp.width}x${vp.height}`, () => {
    test.use({ viewport: vp, hasTouch: true, isMobile: true });

    test('tap on the playfield moves forward exactly one lane', async ({ page }) => {
      await open(page);
      await makeSafe(page);
      await page.touchscreen.tap(vp.width / 2, vp.height * 0.45);
      await wait(400);
      expect((await st(page)).z).toBe(1);
    });

    test('D-pad up moves exactly one lane (no double move)', async ({ page }) => {
      await open(page);
      await makeSafe(page);
      const b = await page.locator('#btn-up').boundingBox();
      await page.touchscreen.tap(b.x + b.width / 2, b.y + b.height / 2);
      await wait(400);
      expect((await st(page)).z).toBe(1);
    });

    test('swipe right moves one cell sideways', async ({ page }) => {
      await open(page);
      await makeSafe(page);
      const x0 = (await page.evaluate(() => window.gameInstance.playerGrid.x));
      await page.evaluate(([w, h]) => {
        const c = document.querySelector('canvas');
        const mk = (x, y) => new Touch({ identifier: 1, target: c, clientX: x, clientY: y });
        c.dispatchEvent(new TouchEvent('touchstart', { bubbles: true, touches: [mk(w / 2, h / 2)], changedTouches: [mk(w / 2, h / 2)] }));
        c.dispatchEvent(new TouchEvent('touchend', { bubbles: true, touches: [], changedTouches: [mk(w / 2 + 60, h / 2)] }));
      }, [vp.width, vp.height]);
      await wait(400);
      const s = await page.evaluate(() => window.gameInstance.playerGrid);
      expect(s.z).toBe(0);
      expect(Math.abs(s.x - x0)).toBe(1);
    });

    test('HUD, character dock and D-pad do not overlap and stay on screen', async ({ page }) => {
      await open(page);
      await wait(500);
      const rects = await page.evaluate(() => {
        const sel = ['.score-badge', '#theme-badge', '.stage-badge', '.highscore-badge', '#mute-btn', '#daily-chip', '.char-dock', '#mobile-controls'];
        return sel.map(s => { const r = document.querySelector(s).getBoundingClientRect(); return { s, x: r.left, y: r.top, r: r.right, b: r.bottom, w: r.width, h: r.height }; });
      });
      for (const a of rects) {
        expect(a.x, a.s).toBeGreaterThanOrEqual(0);
        expect(a.y, a.s).toBeGreaterThanOrEqual(0);
        expect(a.r, a.s).toBeLessThanOrEqual(vp.width);
        expect(a.b, a.s).toBeLessThanOrEqual(vp.height);
      }
      for (let i = 0; i < rects.length; i++) for (let j = i + 1; j < rects.length; j++) {
        const a = rects[i], b = rects[j];
        const overlap = a.x < b.r && b.x < a.r && a.y < b.b && b.y < a.b;
        expect(overlap, `${a.s} overlaps ${b.s}`).toBe(false);
      }
      const theme = rects.find(r => r.s === '#theme-badge');
      expect(theme.h).toBeLessThan(theme.w); // no one-letter-per-line wrapping
      const btn = await page.locator('#btn-up').boundingBox();
      expect(btn.width).toBeGreaterThanOrEqual(44);
      expect(btn.height).toBeGreaterThanOrEqual(44);
    });
  });
}
