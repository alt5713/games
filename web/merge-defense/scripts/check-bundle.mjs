// Fails the build if dist/ exceeds the 3MB budget.
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const LIMIT = 3 * 1024 * 1024;
function size(p) {
  const st = statSync(p);
  if (!st.isDirectory()) return st.size;
  return readdirSync(p).reduce((s, f) => s + size(join(p, f)), 0);
}
const total = size('dist');
console.info(`dist size: ${(total / 1024).toFixed(1)} KB (limit ${LIMIT / 1024} KB)`);
if (total > LIMIT) {
  console.error('Bundle budget exceeded');
  process.exit(1);
}
