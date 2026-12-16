import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

export const SDK_URL = 'https://www.youtube.com/game_api/v1';

export const CSP = "default-src 'none'; script-src 'report-sample' 'self' 'unsafe-eval' 'unsafe-inline' blob: https://www.youtube.com/game_api/v0 https://www.youtube.com/game_api/v0/ https://www.youtube.com/game_api/v1 https://www.youtube.com/game_api/v1/; object-src 'none'; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; img-src 'self' blob: data:; media-src 'self' blob:; font-src 'self' data: https://fonts.googleapis.com https://fonts.gstatic.com; connect-src 'self' blob: data:; sandbox allow-pointer-lock allow-same-origin allow-scripts; base-uri 'self'; manifest-src 'self'; worker-src 'self' blob:";

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.glb': 'model/gltf-binary', '.woff2': 'font/woff2', '.md': 'text/markdown', '.txt': 'text/plain' };
const GZIP = new Set(['.html', '.js', '.css', '.json', '.md', '.txt', '.glb']);

export function serveBundle(game, { csp = true } = {}) {
  const root = path.resolve('playables/out', game);
  const log = [];
  const cache = new Map();
  const server = http.createServer((req, res) => {
    let p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    if (p.endsWith('/')) p += 'index.html';
    const f = path.join(root, p);
    if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { res.writeHead(404); return res.end('not found'); }
    const ext = path.extname(f);
    const raw = fs.readFileSync(f);
    let body = raw, enc = null;
    if (GZIP.has(ext)) {
      if (!cache.has(f)) cache.set(f, zlib.gzipSync(raw, { level: 9 }));
      body = cache.get(f); enc = 'gzip';
    }
    const headers = { 'content-type': MIME[ext] || 'application/octet-stream', 'content-length': body.length };
    if (enc) headers['content-encoding'] = enc;
    if (csp && ext === '.html') headers['content-security-policy'] = CSP;
    res.writeHead(200, headers);
    res.end(body, () => log.push({ url: p, raw: raw.length, sent: body.length, t: Date.now() }));
  });
  return new Promise(resolve => server.listen(0, '127.0.0.1', () => {
    resolve({ origin: `http://127.0.0.1:${server.address().port}`, log, close: () => new Promise(r => server.close(r)) });
  }));
}

const MOCK_SDK = `
(function () {
  var cfg = window.__ytCfg || {};
  var audio = cfg.audio !== false;
  var h = { audio: [], pause: [], resume: [] };
  var yt = window.__yt = { calls: [], saves: [], ready: null };
  function log(n, extra) { yt.calls.push(Object.assign({ n: n, t: Date.now() }, extra || {})); }
  yt.setAudio = function (v) { audio = v; h.audio.forEach(function (f) { f(v); }); };
  yt.pause = function () { log('pause'); h.pause.forEach(function (f) { f(); }); };
  yt.resume = function () { log('resume'); h.resume.forEach(function (f) { f(); }); };
  window.ytgame = {
    IN_PLAYABLES_ENV: true,
    game: {
      firstFrameReady: function () { log('firstFrameReady'); },
      gameReady: function () {
        var l = document.getElementById('load');
        log('gameReady', { overlay: !!document.getElementById('yt-load'), lpLoad: l ? getComputedStyle(l).display : null });
      },
      loadData: function () {
        log('loadData');
        return new Promise(function (res, rej) {
          setTimeout(function () { if (cfg.loadFail) { log('loadData:failed'); rej(new Error('x')); } else { log('loadData:done'); res(cfg.data == null ? '' : cfg.data); } }, cfg.loadDelay || 0);
        });
      },
      saveData: function (s) { log('saveData'); yt.saves.push(s); return Promise.resolve(); }
    },
    system: {
      isAudioEnabled: function () { return audio; },
      onAudioEnabledChange: function (f) { h.audio.push(f); return function () {}; },
      onPause: function (f) { h.pause.push(f); return function () {}; },
      onResume: function (f) { h.resume.push(f); return function () {}; }
    }
  };
})();
`;

const PROBES = `
(function () {
  window.__ctxs = [];
  var A = window.AudioContext || window.webkitAudioContext;
  if (A) {
    var W = function () { var c = new A(arguments[0]); window.__ctxs.push(c); return c; };
    W.prototype = A.prototype;
    window.AudioContext = W;
  }
  window.__raf = 0;
  var raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = function (cb) { return raf(function (t) { window.__raf++; cb(t); }); };
  window.__csp = [];
  document.addEventListener('securitypolicyviolation', function (e) { window.__csp.push(e.violatedDirective + ' ' + e.blockedURI); });
})();
`;

export async function openBundle(page, game, cfg = {}, opts = {}) {
  const srv = await serveBundle(game, opts);
  const net = { external: [], local: [] };
  const errors = [];
  await page.route(SDK_URL, r => r.fulfill({ status: 200, contentType: 'text/javascript', body: MOCK_SDK }));
  await page.addInitScript(c => { window.__ytCfg = c; }, cfg);
  await page.addInitScript(PROBES);
  page.on('request', r => {
    const u = r.url();
    if (u.startsWith('data:') || u.startsWith('blob:')) return;
    (u.startsWith(srv.origin) ? net.local : net.external).push(u);
  });
  page.on('pageerror', e => errors.push(String(e)));
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto(srv.origin + '/');
  return { srv, net, errors };
}

export const calls = page => page.evaluate(() => window.__yt.calls);
export const names = async page => (await calls(page)).map(c => c.n);
