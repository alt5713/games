// 첫 로드 크기 측정: dist/의 HTML + JS + CSS + manifest + icon.svg + sw.js (PNG 아이콘 제외)
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';

const dist = 'dist';
const files = [];
const walk = (p) => { for (const f of readdirSync(p)) { const q = join(p, f); if (statSync(q).isDirectory()) walk(q); else files.push(q); } };
walk(dist);
const first = files.filter((f) => /\.(html|js|css|webmanifest|svg)$/.test(f));
let raw = 0, gz = 0;
for (const f of first) { const b = readFileSync(f); raw += b.length; gz += gzipSync(b, { level: 9 }).length; }
const all = files.reduce((a, f) => a + statSync(f).size, 0);
const kb = (n) => (n / 1024).toFixed(1) + 'KB';
console.log(`first load: ${kb(raw)} (gzip ${kb(gz)}) · files ${first.length} · dist total ${kb(all)}`);
if (raw > 1024 * 1024) { console.error('첫 로드가 1MB를 넘었어요'); process.exit(1); }
