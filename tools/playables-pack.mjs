#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SDK_TAG = '<script src="https://www.youtube.com/game_api/v1"></script>';
const SHIM_NAME = 'yt-shim.js';
const MiB = 1024 * 1024;
const KiB = 1024;

const GAMES = {
  'tiny-dash': {
    hideCss: '#mute-btn{display:none!important}',
    patches: [
      {
        file: 'js/game.js',
        from: "document.addEventListener('visibilitychange', () => { this.lastTime = performance.now(); this.accumulator = 0; });",
        to: "window.addEventListener('yt-resume', () => { this.lastTime = performance.now(); this.accumulator = 0; });",
      },
      {
        file: 'js/main.js',
        from: "window.gameInstance = new TinyDashGame();",
        to: "__yt.ready.then(() => { window.gameInstance = new TinyDashGame(); __yt.gameReady(); });",
      },
    ],
  },
  'lantern-pass': {
    hideCss: '#bm{display:none!important}',
    patches: [
      {
        file: 'game.js',
        from: "$('load').style.display = 'none';",
        to: "$('load').style.display = 'none'; window.__yt.gameReady();",
      },
      {
        file: 'index.html',
        from: '<a href="https://polyfork.dev" target="_blank" rel="noopener">Polyfork</a> (CC BY 4.0) &middot; <a href="CREDITS.md" target="_blank">credits</a>',
        to: 'Polyfork (CC BY 4.0)',
      },
    ],
  },
};

const HELP = `Usage:
  node tools/playables-pack.mjs pack <game|all> [--out dist/playables] [--dry-run] [--json]
  node tools/playables-pack.mjs check <dir> [--json]

Games: ${Object.keys(GAMES).join(', ')}
pack  copies public/<game> to <out>/<game>, injects the YouTube Playables SDK tag and a shim, applies patches.
check validates a bundle against the Playables size, file name and path rules. Exits 1 on errors.`;

function parseArgs(argv) {
  const a = { _: [], out: 'dist/playables', dryRun: false, json: false };
  for (let i = 0; i < argv.length; i++) {
    const v = argv[i];
    if (v === '--out') a.out = argv[++i];
    else if (v === '--dry-run') a.dryRun = true;
    else if (v === '--json') a.json = true;
    else if (v === '--help' || v === '-h') a.help = true;
    else a._.push(v);
  }
  return a;
}

function walk(dir, base = dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    return e.isDirectory() ? walk(p, base) : [{ rel: path.relative(base, p).split(path.sep).join('/'), size: fs.statSync(p).size }];
  });
}

function replaceOnce(text, from, to, label) {
  const n = text.split(from).length - 1;
  if (n !== 1) throw new Error(`patch target found ${n} times (need 1): ${label}`);
  return text.replace(from, () => to);
}

function pack(game, outRoot, dryRun) {
  const cfg = GAMES[game];
  if (!cfg) throw new Error(`unknown game: ${game}`);
  const src = path.join(ROOT, 'public', game);
  const dest = path.join(ROOT, outRoot, game);
  const files = walk(src);
  const result = { game, dest: path.relative(ROOT, dest), files: files.length, bytes: files.reduce((s, f) => s + f.size, 0), patches: cfg.patches.map((p) => `${p.file}`), dryRun };

  const patched = new Map();
  for (const p of cfg.patches) {
    const text = patched.get(p.file) ?? fs.readFileSync(path.join(src, p.file), 'utf8');
    patched.set(p.file, replaceOnce(text, p.from, p.to, `${game}/${p.file}`));
  }
  let html = patched.get('index.html') ?? fs.readFileSync(path.join(src, 'index.html'), 'utf8');
  const head = `${SDK_TAG}\n<script src="${SHIM_NAME}"></script>\n<style>${cfg.hideCss}</style>\n`;
  html = replaceOnce(html, '<head>', `<head>\n${head}`, `${game}/index.html <head>`);
  patched.set('index.html', html);

  if (!dryRun) {
    fs.rmSync(dest, { recursive: true, force: true });
    fs.cpSync(src, dest, { recursive: true });
    for (const [rel, text] of patched) fs.writeFileSync(path.join(dest, rel), text);
    fs.copyFileSync(path.join(ROOT, 'tools/playables/shim.js'), path.join(dest, SHIM_NAME));
  }
  return result;
}

function check(dir) {
  const root = path.resolve(dir);
  const files = walk(root);
  const errors = [];
  const warnings = [];
  const total = files.reduce((s, f) => s + f.size, 0);
  if (!files.some((f) => f.rel === 'index.html')) errors.push('index.html missing at root');
  if (files.length > 8000) errors.push(`file count ${files.length} > 8000`);
  if (total >= 250 * MiB) errors.push(`total ${total} B >= 250 MiB`);
  if (total >= 30 * MiB) errors.push(`initial bundle (assumed = total) ${total} B >= 30 MiB`);
  else if (total >= 15 * MiB) warnings.push(`initial bundle (assumed = total) ${(total / MiB).toFixed(2)} MiB >= 15 MiB`);
  for (const f of files) {
    if (!/^[A-Za-z0-9_\-./]+$/.test(f.rel)) errors.push(`bad file name: ${f.rel}`);
    if (f.size >= 30 * MiB) errors.push(`file >= 30 MiB: ${f.rel}`);
    else if (f.size >= 512 * KiB) warnings.push(`file >= 512 KiB: ${f.rel} (${f.size} B)`);
  }
  const indexPath = path.join(root, 'index.html');
  if (fs.existsSync(indexPath)) {
    const html = fs.readFileSync(indexPath, 'utf8');
    const first = html.search(/<script/i);
    const sdk = html.indexOf(SDK_TAG);
    if (sdk < 0) errors.push('SDK script tag missing');
    else if (first !== sdk) errors.push('SDK script tag is not the first script');
    for (const m of html.matchAll(/(?:src|href)="(\/[^"]*)"/g)) errors.push(`absolute path in index.html: ${m[1]}`);
    for (const m of html.matchAll(/<a\s[^>]*href="(https?:[^"]*)"/g)) errors.push(`external link in index.html: ${m[1]}`);
  }
  const sources = files.filter((f) => /\.(js|html|css)$/.test(f.rel) && !f.rel.startsWith('vendor/'));
  for (const f of sources) {
    const text = fs.readFileSync(path.join(root, f.rel), 'utf8');
    if (/visibilitychange/.test(text)) errors.push(`Page Visibility API used: ${f.rel}`);
  }
  return { dir: root, files: files.length, bytes: total, errors, warnings };
}

const args = parseArgs(process.argv.slice(2));
const [cmd, target] = args._;
if (args.help || !cmd) {
  console.log(HELP);
  process.exit(args.help ? 0 : 1);
}

let out;
let failed = false;
if (cmd === 'pack') {
  const games = target === 'all' ? Object.keys(GAMES) : [target];
  out = games.map((g) => pack(g, args.out, args.dryRun));
} else if (cmd === 'check') {
  out = check(target);
  failed = out.errors.length > 0;
} else {
  console.log(HELP);
  process.exit(1);
}

if (args.json) console.log(JSON.stringify(out, null, 2));
else if (cmd === 'pack') for (const r of out) console.log(`${r.dryRun ? '[dry-run] ' : ''}${r.game} -> ${r.dest}: ${r.files} files, ${r.bytes} B, patched ${r.patches.join(', ')}`);
else {
  console.log(`${out.dir}: ${out.files} files, ${out.bytes} B`);
  for (const w of out.warnings) console.log(`WARN  ${w}`);
  for (const e of out.errors) console.log(`ERROR ${e}`);
  if (!out.errors.length) console.log('OK');
}
process.exit(failed ? 1 : 0);
