// Fails if a production build still contains dev/test hooks or source maps.
// Usage: node scripts/check-dist.mjs [distDir]
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { extname, join } from 'node:path';

export const DEBUG_MARKERS = ['__md', '__game', '__srDebug', '__frameStats', 'installDebugHooks', 'exposeGameScene', 'debugParamOn', 'has("debug")', "has('debug')", 'debug=1'];

const dir = process.argv[2] ?? 'dist';
const files = [];
(function walk(p) {
  if (statSync(p).isDirectory()) for (const f of readdirSync(p)) walk(join(p, f));
  else files.push(p);
})(dir);

const problems = [];
for (const f of files) {
  if (extname(f) === '.map') problems.push(`${f}: source map shipped`);
  if (!['.js', '.html', '.css', '.json', '.webmanifest'].includes(extname(f))) continue;
  const text = readFileSync(f, 'utf8');
  for (const m of DEBUG_MARKERS) if (text.includes(m)) problems.push(`${f}: contains ${m}`);
  if (/VITE_[A-Z_]+=/.test(text)) problems.push(`${f}: raw env assignment`);
}
if (problems.length) {
  console.error('Production build check failed:\n' + problems.join('\n'));
  process.exit(1);
}
console.info(`dist debug check ok (${files.length} files, ${DEBUG_MARKERS.length} markers)`);
