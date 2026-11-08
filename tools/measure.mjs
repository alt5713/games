// Headless measurement for Tiny Dash (used for both BEFORE and AFTER).
// Usage: node tools/measure.mjs <label> [gameDir]
// - Serves gameDir statically, routes the three.js CDN URL to node_modules/three (same r128 build),
//   seeds Math.random so runs are comparable, plays 30s of scripted input, runs bug repros.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { chromium } from 'playwright';

const label = process.argv[2] || 'run';
const gameDir = path.resolve(process.argv[3] || 'public/tiny-dash');
const shotsDir = path.resolve('docs/ccgs-demo/shots');
const outJson = path.resolve(`docs/ccgs-demo/measure-${label}.json`);
const THREE_LOCAL = path.resolve('node_modules/three/build/three.min.js');
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.svg': 'image/svg+xml', '.png': 'image/png', '.ico': 'image/x-icon', '.webmanifest': 'application/manifest+json' };

const server = http.createServer((req, res) => {
  let p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (p.endsWith('/')) p += 'index.html';
  const f = path.join(gameDir, p);
  if (!f.startsWith(gameDir) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); return res.end('not found'); }
  res.writeHead(200, { 'content-type': MIME[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
});
await new Promise(r => server.listen(0, r));
const URL0 = `http://127.0.0.1:${server.address().port}/`;

const SEED_SCRIPT = `(() => { let s = 12345; Math.random = () => { s |= 0; s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; })();`;

const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const result = { label, date: new Date().toISOString(), url: 'local static server', notes: [] };

async function newPage(opts = {}) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, ...opts });
  await ctx.addInitScript(SEED_SCRIPT);
  const page = await ctx.newPage();
  const log = { console: [], pageErrors: [], failed: [], bytes: { local: 0, external: 0, three: 0 }, files: [] };
  await page.route('**/three.min.js', route => {
    if (route.request().url().startsWith(URL0)) return route.continue();
    route.fulfill({ body: fs.readFileSync(THREE_LOCAL), contentType: 'text/javascript' });
  });
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') log.console.push(`[${m.type()}] ${m.text()}`); });
  page.on('pageerror', e => log.pageErrors.push(String(e)));
  page.on('requestfailed', r => log.failed.push(`${r.url()} ${r.failure()?.errorText}`));
  page.on('response', async r => {
    try {
      const b = await r.body();
      const u = r.url();
      if (u.includes('three.min.js')) log.bytes.three += b.length;
      else if (u.startsWith(URL0)) log.bytes.local += b.length;
      else log.bytes.external += b.length;
      log.files.push(`${r.status()} ${b.length} ${u.replace(URL0, '/')}`);
    } catch { /* redirects have no body */ }
  });
  return { ctx, page, log };
}
const wait = ms => new Promise(r => setTimeout(r, ms));
const st = page => page.evaluate(() => {
  const g = window.gameInstance;
  return { score: g.score, bonus: g.bonusScore, over: g.isGameOver, z: g.playerGrid.z, x: g.playerGrid.x,
    laneHere: g.lanes.has(Math.round(g.playerGrid.z)), geos: g.renderer.info.memory.geometries,
    modal: getComputedStyle(document.getElementById('modal-overlay')).display,
    reason: document.getElementById('death-reason').textContent };
});

// ---- 1) Load time (3 cold loads, median) + bytes + console ----
const loads = [];
let first;
for (let i = 0; i < 5; i++) {
  const s = await newPage();
  const t0 = Date.now();
  await s.page.goto(URL0, { waitUntil: 'load' });
  await s.page.waitForFunction(() => window.gameInstance && document.querySelector('canvas'));
  const nav = await s.page.evaluate(() => { const n = performance.getEntriesByType('navigation')[0]; return { dcl: Math.round(n.domContentLoadedEventEnd), load: Math.round(n.loadEventEnd) }; });
  loads.push({ ...nav, readyWall: Date.now() - t0 });
  if (i === 0) first = s; else await s.ctx.close();
}
const med = k => loads.map(l => l[k]).sort((a, b) => a - b)[2];
result.load = { coldLoads: 5, runs: loads, medianLoadEventMs: med('load'), medianDclMs: med('dcl'), medianGameReadyWallMs: med('readyWall') };

// ---- 2) 30s scripted play (desktop) ----
const { page, log } = first;
await wait(500);
await page.screenshot({ path: `${shotsDir}/${label}-1-start.png` });
const pattern = ['ArrowUp', 'ArrowUp', 'ArrowUp', 'ArrowLeft', 'ArrowUp', 'ArrowUp', 'ArrowRight', 'ArrowUp', 'ArrowUp', 'ArrowRight', 'ArrowUp', 'ArrowLeft'];
const deaths = [];
let maxScore = 0, step = 0, midShot = false, overShot = false;
const tPlay = Date.now();
while (Date.now() - tPlay < 30000) {
  const s = await st(page);
  maxScore = Math.max(maxScore, s.score + s.bonus);
  if (s.over) {
    await wait(900);
    const s2 = await st(page);
    deaths.push({ atMs: Date.now() - tPlay, score: s2.score + s2.bonus, reason: s2.reason });
    if (!overShot) { await page.screenshot({ path: `${shotsDir}/${label}-3-gameover.png` }); overShot = true; }
    await page.keyboard.press('Enter');
    await wait(300);
    continue;
  }
  if (!midShot && Date.now() - tPlay > 6000) { await page.screenshot({ path: `${shotsDir}/${label}-2-play.png` }); midShot = true; }
  await page.keyboard.press(pattern[step++ % pattern.length]);
  await wait(260);
}
const endState = await st(page);
result.play30s = { keyPresses: step, deaths: deaths.length, deathLog: deaths, maxScore, geometriesAtEnd: endState.geos };

// ---- 3) Bug repros ----
const bugs = {};
// A) restart pressed within 650ms of death -> stale GAME OVER modal over the new run
await page.evaluate(() => window.gameInstance.resetGame(false));
await wait(200);
await page.evaluate(() => window.gameInstance.triggerGameOver('repro', '💥'));
await wait(100);
await page.keyboard.press('Enter');
await wait(1000);
let s = await st(page);
bugs.staleGameOverModal = { modalShownWhileAlive: s.modal !== 'none' && !s.over };
// B) walking backwards past generated lanes
await page.evaluate(() => { const g = window.gameInstance; g.resetGame(false); for (const l of g.lanes.values()) if (l.index <= 0) l.trees = []; });
await wait(200);
for (let i = 0; i < 8; i++) { await page.keyboard.press('ArrowDown'); await wait(230); }
s = await st(page);
bugs.walkIntoVoid = { z: s.z, laneExistsUnderPlayer: s.laneHere, alive: !s.over };
// C) theme change mid-run (T) with score 20 -> run reset, best not saved
await page.evaluate(() => { localStorage.setItem('tinydash_highscore', '0'); const g = window.gameInstance; g.resetGame(false); g.highScore = 0; g.score = 20; });
await page.keyboard.press('t');
await wait(300);
const c = await page.evaluate(() => ({ score: window.gameInstance.score, best: localStorage.getItem('tinydash_highscore') }));
bugs.themeKeyWipesRun = { scoreAfterT: c.score, bestSaved: c.best, lostRun: c.score === 0 && c.best === '0' };
// D) GPU geometry leak: 20 restarts
await page.evaluate(() => window.gameInstance.resetGame(false));
await wait(200);
const g0 = (await st(page)).geos;
for (let i = 0; i < 20; i++) { await page.evaluate(() => window.gameInstance.resetGame(false)); await wait(50); }
await wait(200);
const g1 = (await st(page)).geos;
bugs.geometryLeak = { geometriesBefore: g0, geometriesAfter20Restarts: g1, leaked: g1 > g0 * 1.5 };
result.bugs = bugs;

// E) headless GPU-side counts (SwiftShader; not real phone GPU timing)
await page.evaluate(() => window.gameInstance.resetGame(false));
await wait(300);
const gpuStat = () => page.evaluate(() => {
  const g = window.gameInstance, info = g.renderer.info;
  const frame = () => { g.renderer.render(g.scene, g.camera); return { calls: info.render.calls, triangles: info.render.triangles }; };
  const mats = new Set(); g.scene.traverse(o => { if (o.material) mats.add(o.material); });
  const base = frame();
  const out = { ...base, geometries: info.memory.geometries, textures: info.memory.textures, programs: (info.programs || []).length, materialsInScene: mats.size, sceneObjects: (() => { let n = 0; g.scene.traverse(() => n++); return n; })() };
  if (g.outline) {
    g.outline.visible = false; g.playerRing.visible = false;
    const off = frame();
    g.outline.visible = true; g.playerRing.visible = true;
    out.outlineAndRing = { calls: base.calls - off.calls, triangles: base.triangles - off.triangles };
  }
  if (g.burst && g.particles) {
    g.particles.forEach(p => { p.dead = true; p.mesh.visible = false; });
    g.reducedMotion = false;
    g.burst(g.player.position, 'orange', 48);
    const on = frame();
    out.particles48 = { calls: on.calls - base.calls, triangles: on.triangles - base.triangles };
    g.particles.forEach(p => { p.dead = true; p.mesh.visible = false; });
  }
  return out;
});
const gpu0 = await gpuStat();
for (let i = 0; i < 20; i++) { await page.evaluate(() => window.gameInstance.resetGame(false)); await wait(40); }
await wait(300);
const gpu1 = await gpuStat();
result.gpu = { atStart: gpu0, after20Restarts: gpu1 };
result.console = log.console; result.pageErrors = log.pageErrors; result.failedRequests = log.failed;
result.bytes = log.bytes; result.files = log.files.slice(0, 40);
await first.ctx.close();

// ---- 4) Mobile: 390x844 touch ----
const m = await newPage({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
await m.page.goto(URL0, { waitUntil: 'load' });
await m.page.waitForFunction(() => window.gameInstance);
await wait(600);
await m.page.screenshot({ path: `${shotsDir}/${label}-4-mobile.png` });
const dpadVisible = await m.page.evaluate(() => { const e = document.getElementById('mobile-controls'); return !!e && getComputedStyle(e).display !== 'none'; });
// count move() calls so a tree blocking lane 1 does not hide whether a tap is handled
await m.page.evaluate(() => { const g = window.gameInstance; g.__moves = 0; const orig = g.move.bind(g); g.move = (...a) => { g.__moves++; return orig(...a); }; });
await m.page.touchscreen.tap(195, 380); // tap on the playfield
await wait(400);
const tapMoves = await m.page.evaluate(() => window.gameInstance.__moves);
const overlaps = vp => m.page.evaluate(() => {
  const sel = ['.score-badge', '#theme-badge', '.stage-badge', '.highscore-badge', '.char-dock', '#mobile-controls'];
  const R = sel.map(s => { const e = document.querySelector(s); const r = e.getBoundingClientRect(); return { s, x: r.left, y: r.top, r: r.right, b: r.bottom }; });
  const out = [];
  for (let i = 0; i < R.length; i++) for (let j = i + 1; j < R.length; j++) { const a = R[i], b = R[j]; if (a.x < b.r && b.x < a.r && a.y < b.b && b.y < a.b) out.push(a.s + ' x ' + b.s); }
  const off = R.filter(a => a.x < 0 || a.y < 0 || a.r > innerWidth + 0.5 || a.b > innerHeight + 0.5).map(a => a.s);
  return { overlappingPairs: out, offScreen: off };
});
result.mobile = { viewport: '390x844', dpadVisible, tapCallsMove: tapMoves > 0, layout: await overlaps(), mobileConsole: m.log.console, mobilePageErrors: m.log.pageErrors };
await m.ctx.close();

await browser.close();
server.close();
fs.writeFileSync(outJson, JSON.stringify(result, null, 2));
console.log(JSON.stringify(result, null, 2));
