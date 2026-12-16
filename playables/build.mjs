import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SRC = path.join(ROOT, 'playables/src');
const OUT = path.join(ROOT, 'playables/out');
const ZIPS = path.join(ROOT, 'playables-bundles');
const SDK_TAG = '<script src="https://www.youtube.com/game_api/v1"></script>';
const SDK_URL = 'https://www.youtube.com/game_api/v1';
const args = new Set(process.argv.slice(2));
if (args.has('--help')) { console.log('node playables/build.mjs [--dry-run] [--json]\n  --dry-run  build and audit only, write no ZIP\n  --json     print the report as JSON'); process.exit(0); }

const read = (...p) => fs.readFileSync(path.join(...p), 'utf8');
const write = (f, s) => fs.writeFileSync(f, s);

function patch(file, from, to) {
  const s = fs.readFileSync(file, 'utf8');
  const n = s.split(from).length - 1;
  if (n !== 1) throw new Error(`patch target must occur exactly once (${n}x) in ${path.relative(ROOT, file)}: ${from.slice(0, 70)}`);
  fs.writeFileSync(file, s.replace(from, () => to));
}

function copyTree(from, to, skip) {
  fs.mkdirSync(to, { recursive: true });
  for (const e of fs.readdirSync(from, { withFileTypes: true })) {
    if (skip(e.name)) continue;
    const a = path.join(from, e.name), b = path.join(to, e.name);
    if (e.isDirectory()) copyTree(a, b, skip); else fs.copyFileSync(a, b);
  }
}

function listFiles(dir) {
  const out = [];
  (function walk(d) {
    for (const e of fs.readdirSync(d, { withFileTypes: true })) {
      const p = path.join(d, e.name);
      if (e.isDirectory()) walk(p); else out.push(p);
    }
  })(dir);
  return out.sort();
}

function buildTinyDash(dir) {
  const html = path.join(dir, 'index.html'), game = path.join(dir, 'js/game.js');
  fs.copyFileSync(path.join(SRC, 'yt-core.js'), path.join(dir, 'yt-core.js'));
  fs.copyFileSync(path.join(SRC, 'yt-bridge-tiny-dash.js'), path.join(dir, 'yt-bridge.js'));
  fs.rmSync(path.join(dir, 'js/main.js'));
  patch(html, '<meta charset="UTF-8">', `<meta charset="UTF-8">\n  ${SDK_TAG}\n  <script src="yt-core.js"></script>`);
  patch(html, '  <meta property="og:url" content="https://game.alt5713.com/tiny-dash">\n', '');
  patch(html, '<body>', '<body>\n  <div id="yt-load">Tiny Dash<small>불러오는 중…</small></div>');
  patch(html, '방향키 또는 W, A, S, D로 점프 · M 소리', '방향키 또는 W, A, S, D로 점프');
  patch(html, '<script src="js/main.js"></script>', '<script src="yt-bridge.js"></script>');
  patch(game, 'try { this.storage = window.localStorage; } catch (e) { this.storage = null; }', 'this.storage = window.ytStore;');
  patch(game, "    document.addEventListener('visibilitychange', () => { this.lastTime = performance.now(); this.accumulator = 0; });\n", '');
  fs.appendFileSync(path.join(dir, 'css/style.css'),
    '\n#yt-load{position:fixed;inset:0;z-index:9999;display:flex;flex-direction:column;align-items:center;justify-content:center;background:#2b3a4a;color:#fff;font:700 32px "Fredoka One",system-ui,sans-serif}\n#yt-load small{font-size:15px;font-weight:400;margin-top:8px;opacity:.8}\n#mute-btn{display:none!important}\n');
}

function buildLanternPass(dir) {
  const html = path.join(dir, 'index.html'), game = path.join(dir, 'game.js');
  fs.copyFileSync(path.join(SRC, 'yt-core.js'), path.join(dir, 'yt-core.js'));
  fs.copyFileSync(path.join(SRC, 'yt-bridge-lantern-pass.js'), path.join(dir, 'yt-bridge.js'));
  patch(html, '<meta charset="utf-8">', `<meta charset="utf-8">\n${SDK_TAG}\n<script src="yt-core.js"></script>\n<script src="yt-bridge.js"></script>`);
  patch(html, '<a href="https://polyfork.dev" target="_blank" rel="noopener">Polyfork</a>', '<span>Polyfork</span>');
  patch(html, '<a href="CREDITS.md" target="_blank">credits</a>', '<span>credits</span>');
  patch(html, '#cr a{color:#8a8070}', '#cr span{color:#8a8070}#bm{display:none}');
  patch(game,
    `$('bm').onclick=()=>{AU.on=!AU.on;if(AU.on){auInit();AU.ctx&&AU.ctx.resume()}else if(AU.ctx)AU.ctx.suspend();$('bm').innerHTML=AU.on?'&#128266;':'&#128263;';sfx('click')};\n` +
    `addEventListener('pointerdown',()=>{if(AU.ctx)return;AU.on=true;auInit();$('bm').innerHTML='&#128266;'},{once:true});`,
    `addEventListener('pointerdown',()=>{if(AU.ctx||!YTB.audio)return;AU.on=true;auInit()});\n` +
    `YTB.onAudio(on=>{if(!AU.ctx)return;AU.on=on;if(on)AU.ctx.resume();else AU.ctx.suspend()});\n` +
    `YTB.onPause(()=>{if(AU.ctx)AU.ctx.suspend()});\n` +
    `YTB.onResume(()=>{if(AU.ctx&&AU.on)AU.ctx.resume()});`);
  patch(game, '(function loop(n) { const dt', 'let ytStopped = false, ytFirst = true;\nfunction loop(n) { if (YTB.paused) { ytStopped = true; return; } const dt');
  patch(game, 'composer.render(); requestAnimationFrame(loop); })(last);',
    'composer.render(); requestAnimationFrame(loop); if (ytFirst) { ytFirst = false; YTB.afterPaint(() => YTB.gameReady()); } }\n' +
    'YTB.onResume(() => { last = performance.now(); if (ytStopped) { ytStopped = false; requestAnimationFrame(loop); } });\nloop(last);');
}

const GAMES = {
  'tiny-dash': buildTinyDash,
  'lantern-pass': buildLanternPass,
};

const SKIP = n => n === '.gitignore' || n === '.DS_Store';
const TEXT = /\.(html|js|css)$/;

function audit(name, dir) {
  const problems = [];
  const files = listFiles(dir);
  const rel = f => path.relative(dir, f).split(path.sep).join('/');
  if (!fs.existsSync(path.join(dir, 'index.html'))) problems.push('index.html missing at bundle root');
  const html = read(dir, 'index.html');
  const sdkAt = html.indexOf(SDK_TAG);
  const firstScript = html.search(/<script\b(?![^>]*game_api)/);
  if (sdkAt < 0) problems.push('SDK script tag missing');
  else if (firstScript >= 0 && firstScript < sdkAt) problems.push('a script comes before the SDK tag');
  const own = [], vendorUrls = {};
  let raw = 0, gz = 0;
  const big = [];
  for (const f of files) {
    const r = rel(f), size = fs.statSync(f).size, buf = fs.readFileSync(f);
    raw += size; gz += zlib.gzipSync(buf, { level: 9 }).length;
    if (size > 512 * 1024) big.push({ file: r, bytes: size });
    if (size >= 30 * 1024 * 1024) problems.push(`file over 30 MiB: ${r}`);
    if (!/^[A-Za-z0-9_.\-\/]+$/.test(r)) problems.push(`bad file name: ${r}`);
    if (!TEXT.test(r)) continue;
    const s = buf.toString('utf8');
    const urls = s.match(/https?:\/\/[^\s"'`)<>\\]+/g) || [];
    if (r.startsWith('vendor/')) { if (urls.length) vendorUrls[r] = urls.length; }
    else {
      own.push(r);
      for (const u of urls) if (u !== SDK_URL) problems.push(`external URL in ${r}: ${u}`);
      {
        if (/(src|href)=["']\//.test(s) || /url\(\s*["']?\//.test(s) || /fetch\(\s*["']\//.test(s)) problems.push(`absolute path in ${r}`);
        if (/<a\b[^>]*href=/i.test(s)) problems.push(`clickable link in ${r}`);
        if (/crossy|길건너|grok|그록|official|collab|공식|크로시/i.test(s)) problems.push(`banned word in ${r}`);
      }
    }
  }
  if (files.length > 8000) problems.push(`too many files: ${files.length}`);
  if (raw > 250 * 1024 * 1024) problems.push('bundle over 250 MiB');
  return { files: files.length, rawBytes: raw, gzipBytes: gz, over512KiB: big, vendorUrlCounts: vendorUrls, problems };
}

function zipDir(dir, outFile) {
  const files = listFiles(dir);
  const chunks = [], central = [];
  let offset = 0;
  for (const f of files) {
    const name = Buffer.from(path.relative(dir, f).split(path.sep).join('/'));
    const data = fs.readFileSync(f);
    const comp = zlib.deflateRawSync(data, { level: 9 });
    const crc = zlib.crc32(data);
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0); local.writeUInt16LE(20, 4); local.writeUInt16LE(0x0800, 6); local.writeUInt16LE(8, 8);
    local.writeUInt16LE(0, 10); local.writeUInt16LE(0x21, 12); local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(comp.length, 18); local.writeUInt32LE(data.length, 22); local.writeUInt16LE(name.length, 26);
    chunks.push(local, name, comp);
    const c = Buffer.alloc(46);
    c.writeUInt32LE(0x02014b50, 0); c.writeUInt16LE(20, 4); c.writeUInt16LE(20, 6); c.writeUInt16LE(0x0800, 8); c.writeUInt16LE(8, 10);
    c.writeUInt16LE(0, 12); c.writeUInt16LE(0x21, 14); c.writeUInt32LE(crc, 16);
    c.writeUInt32LE(comp.length, 20); c.writeUInt32LE(data.length, 24); c.writeUInt16LE(name.length, 28); c.writeUInt32LE(offset, 42);
    central.push(c, name);
    offset += local.length + name.length + comp.length;
  }
  const cd = Buffer.concat(central);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0); end.writeUInt16LE(files.length, 8); end.writeUInt16LE(files.length, 10);
  end.writeUInt32LE(cd.length, 12); end.writeUInt32LE(offset, 16);
  fs.mkdirSync(path.dirname(outFile), { recursive: true });
  fs.writeFileSync(outFile, Buffer.concat([...chunks, cd, end]));
  return fs.statSync(outFile).size;
}

fs.rmSync(OUT, { recursive: true, force: true });
const report = {};
let failed = false;
for (const [name, build] of Object.entries(GAMES)) {
  const dir = path.join(OUT, name);
  copyTree(path.join(ROOT, 'public', name), dir, SKIP);
  build(dir);
  const r = audit(name, dir);
  if (!args.has('--dry-run')) r.zipBytes = zipDir(dir, path.join(ZIPS, `${name}.zip`));
  report[name] = r;
  if (r.problems.length) failed = true;
}
write(path.join(OUT, 'report.json'), JSON.stringify(report, null, 2) + '\n');

if (args.has('--json')) console.log(JSON.stringify(report, null, 2));
else for (const [n, r] of Object.entries(report)) {
  const mib = b => (b / 1048576).toFixed(2) + ' MiB';
  console.log(`${n}: ${r.files} files, raw ${mib(r.rawBytes)}, gzip-sum ${mib(r.gzipBytes)}${r.zipBytes ? ', zip ' + mib(r.zipBytes) : ''}`);
  for (const p of r.problems) console.log(`  PROBLEM: ${p}`);
}
if (failed) process.exit(1);
