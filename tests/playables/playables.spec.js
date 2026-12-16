import { test, expect } from '@playwright/test';
import fs from 'node:fs';
import { openBundle, calls, names, SDK_URL } from './helpers.js';

const wait = ms => new Promise(r => setTimeout(r, ms));
const readyTd = page => page.waitForFunction(() => window.__yt.calls.some(c => c.n === 'gameReady') && window.gameInstance, null, { timeout: 60000 });
const readyLp = page => page.waitForFunction(() => window.__yt.calls.some(c => c.n === 'gameReady'), null, { timeout: 150000 });
const save = obj => JSON.stringify({ v: 1, items: obj });

test.describe('bundle files', () => {
  for (const game of ['tiny-dash', 'lantern-pass']) {
    test(`${game}: SDK tag precedes every other script, no banned words`, () => {
      const html = fs.readFileSync(`playables/out/${game}/index.html`, 'utf8');
      const sdk = html.indexOf(`<script src="${SDK_URL}"></script>`);
      expect(sdk).toBeGreaterThan(-1);
      expect(html.indexOf('<script')).toBe(sdk);
      expect(html).not.toMatch(/<a\b/i);
      expect(html).not.toMatch(/crossy|길건너|grok|그록|official|collab|공식/i);
    });
  }
  test('tiny-dash bundle has no Page Visibility use and no direct localStorage', () => {
    const js = ['js/game.js', 'yt-core.js', 'yt-bridge.js'].map(f => fs.readFileSync(`playables/out/tiny-dash/${f}`, 'utf8')).join('\n');
    expect(js).not.toMatch(/visibilitychange|document\.hidden|visibilityState/);
    expect(js).not.toMatch(/localStorage|sessionStorage|indexedDB/);
  });
  test('lantern-pass bundle keeps the Polyfork CC BY 4.0 credit', () => {
    const html = fs.readFileSync('playables/out/lantern-pass/index.html', 'utf8');
    expect(html).toContain('3D models: <span>Polyfork</span> (CC BY 4.0)');
    const credits = fs.readFileSync('playables/out/lantern-pass/CREDITS.md', 'utf8');
    expect(credits.split('\n').filter(l => /by Polyfork \(https:\/\/polyfork\.dev\/asset\/.*CC BY 4\.0/.test(l)).length).toBe(58);
    expect(credits).toContain('3D models by Polyfork (https://polyfork.dev), used under CC BY 4.0.');
  });
});

test.describe('Tiny Dash bundle (mock SDK, YouTube CSP)', () => {
  test('lifecycle order, no early save, restore, CSP and network clean', async ({ page }) => {
    const data = save({ tinydash_save_v1: JSON.stringify({ v: 1, best: 42, lifetimeLanes: 9, runs: 3, goalsDone: 0, unlocked: [], daily: null }), tinydash_character: 'penguin', tinydash_muted: '1' });
    const { srv, net, errors } = await openBundle(page, 'tiny-dash', { loadDelay: 400, data });
    await readyTd(page);
    const c = await calls(page);
    const n = c.map(x => x.n);
    expect(n.filter(x => x === 'firstFrameReady').length).toBe(1);
    expect(n.filter(x => x === 'gameReady').length).toBe(1);
    expect(n.indexOf('firstFrameReady')).toBeLessThan(n.indexOf('loadData:done'));
    expect(n.indexOf('loadData:done')).toBeLessThan(n.indexOf('gameReady'));
    expect(c.find(x => x.n === 'gameReady').overlay).toBe(false);
    expect(n.indexOf('saveData') < 0 || n.indexOf('saveData') > n.indexOf('loadData:done')).toBe(true);
    expect(await page.textContent('#highscore-display')).toBe('42');
    expect(await page.evaluate(() => window.gameInstance.selectedCharacter)).toBe('penguin');

    await page.click('#theme-badge');
    await wait(100);
    const after = await page.evaluate(() => ({ calls: window.__yt.calls.map(x => x.n), saves: window.__yt.saves }));
    expect(after.calls.indexOf('saveData')).toBeGreaterThan(after.calls.indexOf('loadData:done'));
    const saved = JSON.parse(after.saves.at(-1));
    expect(saved.items.tinydash_theme).toBeTruthy();
    expect(saved.items.tinydash_muted).toBeUndefined();
    expect(JSON.parse(saved.items.tinydash_save_v1).best).toBe(42);

    expect(await page.evaluate(() => [localStorage.length, sessionStorage.length])).toEqual([0, 0]);
    expect(await page.evaluate(() => window.__csp)).toEqual([]);
    expect(net.external).toEqual([SDK_URL]);
    expect(errors).toEqual([]);
    await srv.close();
  });

  test('corrupt or failed load falls back to defaults and never saves over it', async ({ page }) => {
    const { srv, errors } = await openBundle(page, 'tiny-dash', { data: '{{{ not json' });
    await readyTd(page);
    expect(await page.textContent('#highscore-display')).toBe('0');
    await page.close();
    const p2 = await page.context().newPage();
    const o2 = await openBundle(p2, 'tiny-dash', { loadFail: true });
    await readyTd(p2);
    await p2.click('#theme-badge');
    await wait(100);
    expect(await names(p2)).not.toContain('saveData');
    await p2.evaluate(() => window.__yt.pause());
    expect(await names(p2)).not.toContain('saveData');
    expect(errors).toEqual([]);
    expect(o2.errors).toEqual([]);
    await srv.close(); await o2.srv.close();
  });

  test('audio follows YouTube: muted start, no unmute from keys or taps', async ({ page }) => {
    const { srv } = await openBundle(page, 'tiny-dash', { audio: false });
    await readyTd(page);
    await page.keyboard.press('ArrowUp');
    await page.keyboard.press('m');
    await page.mouse.click(200, 300);
    await wait(200);
    expect(await page.evaluate(() => window.__ctxs.length)).toBe(0);
    expect(await page.isVisible('#mute-btn')).toBe(false);
    await page.evaluate(() => window.__yt.setAudio(true));
    await page.keyboard.press('ArrowUp');
    await wait(200);
    expect(await page.evaluate(() => window.__ctxs.length)).toBe(1);
    await page.evaluate(() => window.__yt.setAudio(false));
    await wait(200);
    expect(await page.evaluate(() => window.__ctxs[0].state)).toBe('suspended');
    expect(await page.evaluate(() => sound.isMuted)).toBe(true);
    await page.keyboard.press('m');
    await page.keyboard.press('ArrowUp');
    await wait(200);
    expect(await page.evaluate(() => window.__ctxs[0].state)).toBe('suspended');
    await srv.close();
  });

  test('onPause stops loop, input and sound; onResume restarts without a time jump', async ({ page }) => {
    const { srv } = await openBundle(page, 'tiny-dash', { data: '' });
    await readyTd(page);
    await page.keyboard.press('ArrowUp');
    await wait(300);
    expect(await page.evaluate(() => window.__ctxs[0] && window.__ctxs[0].state)).toBe('running');
    await page.evaluate(() => window.__yt.pause());
    await wait(200);
    const a = await page.evaluate(() => ({ raf: window.__raf, idle: window.gameInstance.idleTime, z: window.gameInstance.playerGrid.z, ctx: window.__ctxs[0].state }));
    expect(a.ctx).toBe('suspended');
    await page.keyboard.press('ArrowUp');
    await page.keyboard.press(' ');
    await wait(1500);
    const b = await page.evaluate(() => ({ raf: window.__raf, idle: window.gameInstance.idleTime, z: window.gameInstance.playerGrid.z, over: window.gameInstance.isGameOver }));
    expect(b.raf).toBe(a.raf);
    expect(b.idle).toBe(a.idle);
    expect(b.z).toBe(a.z);
    await page.evaluate(() => window.__yt.resume());
    await wait(600);
    const r = await page.evaluate(() => ({ raf: window.__raf, idle: window.gameInstance.idleTime, ctx: window.__ctxs[0].state }));
    expect(r.raf).toBeGreaterThan(b.raf + 5);
    expect(r.idle).toBeGreaterThan(b.idle);
    expect(r.idle - b.idle).toBeLessThan(1.5);
    expect(r.ctx).toBe('running');
    await srv.close();
  });

  test('pause flushes a pending save', async ({ page }) => {
    const { srv } = await openBundle(page, 'tiny-dash', {});
    await readyTd(page);
    await wait(200);
    const before = await page.evaluate(() => window.__yt.saves.length);
    await page.evaluate(() => { window.ytStore.setItem('tinydash_skin', 'none'); window.__yt.pause(); });
    expect(await page.evaluate(() => window.__yt.saves.length)).toBe(before + 1);
    await srv.close();
  });
});

test.describe('Lantern Pass bundle (mock SDK, YouTube CSP)', () => {
  test('lifecycle, no save, muted audio, pause/resume, no external requests, size', async ({ page }) => {
    const { srv, net, errors } = await openBundle(page, 'lantern-pass', { audio: false });
    await readyLp(page);
    const c = await calls(page);
    const n = c.map(x => x.n);
    expect(n.filter(x => x === 'firstFrameReady').length).toBe(1);
    expect(n.filter(x => x === 'gameReady').length).toBe(1);
    expect(n.indexOf('firstFrameReady')).toBeLessThan(n.indexOf('gameReady'));
    expect(n.filter(x => x === 'loadData').length).toBe(1);
    expect(n).not.toContain('saveData');
    const ready = c.find(x => x.n === 'gameReady');
    expect(ready.lpLoad).toBe('none');
    const fetched = srv.log.filter(e => e.t <= ready.t);
    const sizes = {
      files: fetched.length,
      rawBytes: fetched.reduce((s, e) => s + e.raw, 0),
      gzipBytes: fetched.reduce((s, e) => s + e.sent, 0),
    };
    fs.mkdirSync('playables/reports', { recursive: true });
    fs.writeFileSync('playables/reports/lantern-pass-first-load.json', JSON.stringify(sizes, null, 2) + '\n');
    expect(sizes.rawBytes).toBeLessThan(30 * 1024 * 1024);

    await page.mouse.click(300, 300);
    await page.keyboard.press('q');
    await wait(300);
    expect(await page.evaluate(() => window.__ctxs.length)).toBe(0);
    await page.evaluate(() => window.__yt.setAudio(true));
    await page.mouse.click(300, 300);
    await wait(300);
    expect(await page.evaluate(() => window.__ctxs.length)).toBe(1);
    await page.evaluate(() => window.__yt.setAudio(false));
    await wait(200);
    expect(await page.evaluate(() => window.__ctxs[0].state)).toBe('suspended');
    await page.mouse.click(300, 300);
    await wait(200);
    expect(await page.evaluate(() => window.__ctxs[0].state)).toBe('suspended');

    await wait(1500);
    expect(errors).toEqual([]);
    const rafBefore = await page.evaluate(() => window.__raf);
    await wait(600);
    expect(await page.evaluate(() => window.__raf)).toBeGreaterThan(rafBefore);
    const s0 = await page.evaluate(() => ({ t: window.__lp.S.t, hud: document.getElementById('bp').innerHTML }));
    await page.evaluate(() => window.__yt.pause());
    await wait(300);
    const a = await page.evaluate(() => ({ raf: window.__raf, t: window.__lp.S.t }));
    await page.keyboard.press('p');
    await page.keyboard.press('Tab');
    await wait(1500);
    const b = await page.evaluate(() => ({ raf: window.__raf, t: window.__lp.S.t, hud: document.getElementById('bp').innerHTML, speed: document.getElementById('bs').textContent }));
    expect(b.raf).toBe(a.raf);
    expect(b.t).toBe(a.t);
    expect(b.hud).toBe(s0.hud);
    expect(b.speed).toBe('1x');
    await page.evaluate(() => window.__yt.resume());
    await wait(2000);
    const r = await page.evaluate(() => ({ raf: window.__raf, t: window.__lp.S.t }));
    expect(r.raf).toBeGreaterThan(b.raf);
    expect(r.t).toBeGreaterThan(b.t);
    expect(r.t - b.t).toBeLessThan(2.1);

    expect(await page.evaluate(() => [localStorage.length, sessionStorage.length])).toEqual([0, 0]);
    expect(await page.evaluate(() => window.__csp)).toEqual([]);
    expect(net.external).toEqual([SDK_URL]);
    expect(errors).toEqual([]);
    await srv.close();
  });
});
