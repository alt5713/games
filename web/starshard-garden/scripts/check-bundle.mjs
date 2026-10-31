// Fails the build if the first-load payload (everything in dist/ except icons) exceeds 1MB.
import { readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const LIMIT = 1024 * 1024;
function size(p) {
  const st = statSync(p);
  if (!st.isDirectory()) return st.size;
  return readdirSync(p).reduce((s, f) => s + size(join(p, f)), 0);
}
const total = size('dist');
const icons = size('dist/icons');
const firstLoad = total - icons;
console.info(`dist: ${(total / 1024).toFixed(1)} KB total, first load ≈ ${(firstLoad / 1024).toFixed(1)} KB (limit ${LIMIT / 1024} KB)`);
if (firstLoad > LIMIT) {
  console.error('First-load budget exceeded');
  process.exit(1);
}
