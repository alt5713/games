// dist/ 전체 용량이 예산(3MB) 미만인지 확인한다.
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const BUDGET = 3 * 1024 * 1024;
const root = new URL('../dist/', import.meta.url).pathname;

function walk(dir) {
  return readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    return statSync(p).isDirectory() ? walk(p) : [{ path: p.slice(root.length), size: statSync(p).size }];
  });
}

const files = walk(root).sort((a, b) => b.size - a.size);
const total = files.reduce((s, f) => s + f.size, 0);
for (const f of files.slice(0, 8)) console.log(`${(f.size / 1024).toFixed(1).padStart(9)} KB  ${f.path}`);
console.log(`total: ${(total / 1024).toFixed(1)} KB / budget ${(BUDGET / 1024).toFixed(0)} KB`);
if (total >= BUDGET) {
  console.error('bundle budget exceeded');
  process.exit(1);
}
