// Quality step 1: readability, Korean first-play hint, feedback. `npm run test:smoke`
import { test, expect } from '@playwright/test';

const ORIGIN = 'http://127.0.0.1:4173';
const wait = ms => new Promise(r => setTimeout(r, ms));
async function open(page) {
  const errors = [];
  await page.route('**/*', r => (r.request().url().startsWith(ORIGIN) ? r.fallback() : r.abort()));
  page.on('pageerror', e => errors.push(String(e)));
  await page.goto('./');
  await page.waitForFunction(() => window.gameInstance && document.querySelector('canvas'));
  return errors;
}
// clear lanes 1–6 and start-lane trees so moves are deterministic
const makeSafe = page => page.evaluate(() => {
  const g = window.gameInstance;
  g.resetGame(false);
  for (let i = 1; i <= 6; i++) { g.removeObject(g.lanes.get(i).group); g.lanes.set(i, createLaneInstance(i, 'grass', g.currentThemeKey, true)); g.scene.add(g.lanes.get(i).group); }
  for (let i = -5; i <= 0; i++) g.lanes.get(i).trees = [];
});

test.describe('desktop 1280x720', () => {
  test.use({ viewport: { width: 1280, height: 720 } });

  test('player stands out: dark outline adds edge pixels around the character', async ({ page }) => {
    await open(page);
    await wait(500);
    const r = await page.evaluate(() => {
      const g = window.gameInstance;
      const count = () => {
        g.renderer.render(g.scene, g.camera);
        const c = g.renderer.domElement, v = g.player.position.clone().setY(0.3).project(g.camera);
        const x = (v.x + 1) / 2 * c.width, y = (1 - v.y) / 2 * c.height;
        const t = document.createElement('canvas'); t.width = t.height = 60;
        const ctx = t.getContext('2d');
        ctx.drawImage(c, x - 30, y - 30, 60, 60, 0, 0, 60, 60);
        const d = ctx.getImageData(0, 0, 60, 60).data;
        let n = 0;
        for (let i = 0; i < d.length; i += 4) if (0.3 * d[i] + 0.59 * d[i + 1] + 0.11 * d[i + 2] < 45) n++;
        return n;
      };
      const withOutline = count();
      g.outline.visible = false;
      const without = count();
      g.outline.visible = true;
      return { withOutline, without };
    });
    expect(r.withOutline).toBeGreaterThan(r.without + 40);
  });

  test('outline and ring follow the player but are not part of the hitbox', async ({ page }) => {
    await open(page);
    await makeSafe(page);
    await page.keyboard.press('ArrowUp');
    await wait(400);
    const r = await page.evaluate(() => {
      const g = window.gameInstance;
      const size = o => new THREE.Box3().setFromObject(o).getSize(new THREE.Vector3()).toArray().map(n => +n.toFixed(5)).join(',');
      return {
        sameHitbox: size(g.player) === size(createCharacter(g.player.userData.charId)),
        outlineAt: g.outline.position.distanceTo(g.player.position),
        ringAt: Math.hypot(g.playerRing.position.x - g.player.position.x, g.playerRing.position.z - g.player.position.z),
        ringVisible: g.playerRing.visible,
        outlineIsChild: g.outline.parent === g.player
      };
    });
    expect(r.sameHitbox).toBe(true);
    expect(r.outlineIsChild).toBe(false);
    expect(r.outlineAt).toBeLessThan(1e-6);
    expect(r.ringAt).toBeLessThan(1e-6);
    expect(r.ringVisible).toBe(true);
  });

  test('outline is rebuilt when the character changes (no stale mesh left behind)', async ({ page }) => {
    await open(page);
    const r = await page.evaluate(() => {
      const g = window.gameInstance;
      const n0 = g.scene.children.length;
      for (const c of CHARACTERS) g.setCharacter(c.id);
      return { n0, n1: g.scene.children.length, parts: g.outline.children.length };
    });
    expect(r.n1).toBe(r.n0);
    expect(r.parts).toBeGreaterThan(3);
  });

  test('first-play hint: short Korean controls, hidden after the first move, back on restart', async ({ page }) => {
    await open(page);
    await makeSafe(page);
    const intro = page.locator('#intro');
    await expect(intro).toBeVisible();
    await expect(intro).toContainText('앞으로');
    await expect(intro).toContainText('조심');
    await page.keyboard.press('ArrowUp');
    await expect(intro).toHaveClass(/hide/);
    await page.evaluate(() => { const g = window.gameInstance; g.triggerGameOver('t'); g.resetGame(false); });
    await expect(intro).not.toHaveClass(/hide/);
  });

  test('HUD shows Korean labels', async ({ page }) => {
    await open(page);
    await expect(page.locator('.score-title')).toHaveText('점수');
    await expect(page.locator('.stage-badge')).toContainText('스테이지');
    await expect(page.locator('.highscore-badge')).toContainText('최고');
    await page.evaluate(() => window.gameInstance.triggerGameOver('t'));
    await wait(900);
    const text = await page.locator('#modal-overlay').innerText();
    expect(text).toContain('게임 오버');
    expect(text).not.toMatch(/GAME OVER|FINAL SCORE|BEST RECORD|SPACE/);
  });

  test('railway lane flashes red while a train is coming; river lanes have foam edges', async ({ page }) => {
    await open(page);
    const r = await page.evaluate(() => {
      const g = window.gameInstance;
      let rail = [...g.lanes.values()].find(l => l.type === 'railway');
      if (!rail) { rail = createLaneInstance(9999, 'grass', 'classic'); }
      for (let i = 0; i < 200 && !rail.warnMesh; i++) rail = createLaneInstance(10 + i, 'grass', 'classic');
      if (!g.lanes.has(rail.index)) { g.lanes.set(rail.index, rail); g.scene.add(rail.group); }
      rail.trainState = 'idle'; rail.trainTimer = 1.0;
      let seen = false;
      for (let i = 0; i < 40; i++) { g.update(1 / 60); if (rail.warnMesh.visible) seen = true; }
      let water = null;
      for (let i = 0; i < 200 && !water; i++) { const l = createLaneInstance(20000 + i, 'grass', 'classic'); if (l.type === 'water') water = l; }
      const foam = water.group.children.filter(m => m.material === CommonMaterials.foam).length;
      return { seen, foam };
    });
    expect(r.seen).toBe(true);
    expect(r.foam).toBe(2);
  });

  test('death feedback: brief hit-stop and a red flash; mid-run new best is announced once', async ({ page }) => {
    await open(page);
    await makeSafe(page);
    await page.evaluate(() => { window.gameInstance.highScore = 1; });
    await page.keyboard.press('ArrowUp'); await wait(300);
    await page.keyboard.press('ArrowUp'); await wait(300);
    expect(await page.evaluate(() => window.gameInstance.bestAnnounced)).toBe(true);
    await expect(page.locator('#stage-toast')).toContainText('신기록');
    const f = await page.evaluate(() => { const g = window.gameInstance; g.triggerGameOver('t'); return { freeze: g.freeze, flash: document.getElementById('flash').classList.contains('on') }; });
    expect(f.freeze).toBeGreaterThan(0);
    expect(f.flash).toBe(true);
  });
});

test.describe('desert contrast (step 1 follow-up)', () => {
  test.use({ viewport: { width: 1280, height: 720 } });

  test('desert: blue ring (dark rim kept) and the dark outline make the lime frog stand out on sand', async ({ page }) => {
    await open(page);
    await page.evaluate(() => {
      const g = window.gameInstance;
      g.setTheme('desert', true, false);
      for (let i = -1; i <= 2; i++) { g.removeObject(g.lanes.get(i).group); g.lanes.set(i, createLaneInstance(i, 'grass', 'desert', true)); g.scene.add(g.lanes.get(i).group); }
    });
    await wait(300);
    const r = await page.evaluate(() => {
      const g = window.gameInstance;
      const grab = (dy, h) => {
        g.renderer.render(g.scene, g.camera);
        const c = g.renderer.domElement, v = g.player.position.clone().project(g.camera);
        const x = (v.x + 1) / 2 * c.width, y = (1 - v.y) / 2 * c.height;
        const t = document.createElement('canvas'); t.width = 80; t.height = h;
        const k = t.getContext('2d'); k.drawImage(c, x - 40, y + dy, 80, h, 0, 0, 80, h);
        return k.getImageData(0, 0, 80, h).data;
      };
      const count = (d, f) => { let n = 0; for (let i = 0; i < d.length; i += 4) if (f(d[i], d[i + 1], d[i + 2])) n++; return n; };
      const blue = (r, gg, b) => b > r + 60 && b > gg + 60;
      const dark = (r, gg, b) => 0.3 * r + 0.59 * gg + 0.11 * b < 45;
      const ringBlue = count(grab(-20, 40), blue);
      const darkWith = count(grab(-60, 60), dark);
      g.outline.visible = false;
      const darkWithout = count(grab(-60, 60), dark);
      g.outline.visible = true;
      return { ring: CommonMaterials.ring.color.getHexString(), rim: g.playerRing.children[0].material.color.getHexString(), frog: CommonMaterials.frog.color.getHexString(), ringBlue, darkWith, darkWithout };
    });
    expect(r.frog).toBe('b8e62e'); // frog body color unchanged
    expect(r.ring).toBe('3742fa');
    expect(r.rim).toBe('2f3542');
    expect(r.ringBlue).toBeGreaterThanOrEqual(40);
    expect(r.darkWith).toBeGreaterThan(r.darkWithout + 40);
  });

  test('other themes keep the default yellow ring and dark rim', async ({ page }) => {
    await open(page);
    const r = await page.evaluate(() => ['classic', 'snow', 'cyber', 'desert', 'classic'].map(t => {
      window.gameInstance.setTheme(t, false, false);
      return t + ':' + CommonMaterials.ring.color.getHexString() + '/' + window.gameInstance.playerRing.children[0].material.color.getHexString();
    }));
    expect(r).toEqual(['classic:ffe066/2f3542', 'snow:ffe066/2f3542', 'cyber:ffe066/2f3542', 'desert:3742fa/2f3542', 'classic:ffe066/2f3542']);
  });
});

test.describe('touch 390x844', () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

  test('hint shows touch controls on a phone', async ({ page }) => {
    await open(page);
    await expect(page.locator('#intro .t')).toBeVisible();
    await expect(page.locator('#intro .k')).toBeHidden();
  });
});
