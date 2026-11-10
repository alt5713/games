// Offline check: serves the game folder and BLOCKS every non-local request (simulates no network).
// Usage: node tools/offline-check.mjs public/tiny-dash
import { chromium } from 'playwright';
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path';
const dir = path.resolve(process.argv[2] || 'public/tiny-dash');
const s = http.createServer((q, r) => { let p = q.url.split('?')[0]; if (p.endsWith('/')) p += 'index.html'; const f = path.join(dir, p); if (!f.startsWith(dir) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.writeHead(404); return r.end(); } r.end(fs.readFileSync(f)); }).listen(0);
const local = `http://127.0.0.1:${s.address().port}/`;
const b = await chromium.launch(); const pg = await b.newPage(); const errs = [];
await pg.route('**/*', r => r.request().url().startsWith(local) ? r.continue() : r.abort());
pg.on('pageerror', e => errs.push(String(e))); pg.on('console', m => m.type() === 'error' && errs.push(m.text()));
await pg.goto(local, { waitUntil: 'load' }).catch(e => errs.push('goto ' + e.message));
await new Promise(r => setTimeout(r, 2000));
const game = await pg.evaluate(() => !!window.gameInstance && !!document.querySelector('canvas'));
console.log(JSON.stringify({ playableOffline: game, errors: errs }));
await b.close(); s.close();
