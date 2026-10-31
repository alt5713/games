// 첫 로드 크기 측정: index.html과 거기서 바로 불러오는 파일(JS·CSS·manifest·SVG 아이콘) + sw.js.
// 지연 로드 JS(처음 열 때 받는 화면)와 PNG 아이콘은 따로 표시한다.
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, normalize } from 'node:path';
import { gzipSync } from 'node:zlib';

const dist = 'dist';
const files = [];
const walk = (p) => { for (const f of readdirSync(p)) { const q = join(p, f); if (statSync(q).isDirectory()) walk(q); else files.push(q); } };
walk(dist);
const html = readFileSync(join(dist, 'index.html'), 'utf8');
const refs = [...html.matchAll(/(?:src|href)="\.?\/?([^"]+)"/g)].map((m) => normalize(join(dist, m[1])));
const first = [...new Set([join(dist, 'index.html'), join(dist, 'sw.js'), ...refs.filter((r) => files.includes(r) && !r.endsWith('.png'))])];
const size = (list) => list.reduce((a, f) => { const b = readFileSync(f); return { raw: a.raw + b.length, gz: a.gz + gzipSync(b, { level: 9 }).length }; }, { raw: 0, gz: 0 });
const lazy = files.filter((f) => f.endsWith('.js') && !first.includes(f) && !f.endsWith('sw.js'));
const a = size(first), l = size(lazy);
const all = files.reduce((s, f) => s + statSync(f).size, 0);
const kb = (n) => (n / 1024).toFixed(1) + 'KB';
console.log(`first load: ${kb(a.raw)} (gzip ${kb(a.gz)}) · ${first.length} files`);
console.log(`lazy JS: ${kb(l.raw)} (gzip ${kb(l.gz)}) · dist total ${kb(all)}`);
if (a.raw > 1024 * 1024) { console.error('첫 로드가 1MB를 넘었어요'); process.exit(1); }
