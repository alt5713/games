// PWA sanity check on the production build: manifest fields, icons present with the
// declared sizes, and a service worker that precaches every built file (offline play).
// Usage: node scripts/check-pwa.mjs [distDir]
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';

const dir = process.argv[2] ?? 'dist';
const problems = [];
const manifest = JSON.parse(readFileSync(join(dir, 'manifest.webmanifest'), 'utf8'));
for (const k of ['id', 'name', 'short_name', 'start_url', 'scope', 'display', 'background_color', 'theme_color', 'lang', 'icons']) {
  if (!manifest[k]) problems.push(`manifest: missing ${k}`);
}
if (manifest.display !== 'standalone') problems.push('manifest: display should be standalone');
const sizes = new Set();
for (const icon of manifest.icons ?? []) {
  const p = join(dir, icon.src);
  if (!existsSync(p)) problems.push(`manifest icon missing: ${icon.src}`);
  else if (icon.type === 'image/png') {
    const b = readFileSync(p);
    const w = b.readUInt32BE(16);
    const h = b.readUInt32BE(20);
    if (icon.sizes !== `${w}x${h}`) problems.push(`icon ${icon.src}: declared ${icon.sizes}, actual ${w}x${h}`);
    sizes.add(icon.sizes);
  }
}
for (const need of ['192x192', '512x512']) if (!sizes.has(need)) problems.push(`manifest: needs a ${need} PNG icon`);
if (!(manifest.icons ?? []).some((i) => (i.purpose ?? '').includes('maskable'))) problems.push('manifest: needs a maskable icon');

const swPath = join(dir, 'sw.js');
if (!existsSync(swPath)) problems.push('sw.js missing');
else {
  const sw = readFileSync(swPath, 'utf8');
  if (sw.includes('__PRECACHE__') || sw.includes('__CACHE_VERSION__')) problems.push('sw.js: placeholders not replaced');
  const m = /const PRECACHE = (\[.*?\]);/s.exec(sw);
  const list = m ? JSON.parse(m[1]) : [];
  const files = [];
  (function walk(p) {
    if (statSync(p).isDirectory()) for (const f of readdirSync(p)) walk(join(p, f));
    else files.push(relative(dir, p).split('\\').join('/'));
  })(dir);
  for (const f of files) if (f !== 'sw.js' && !list.includes(`./${f}`)) problems.push(`sw.js: ${f} is not precached`);
  if (!list.includes('./')) problems.push('sw.js: start URL ./ is not precached');
  for (const ev of ['install', 'activate', 'fetch']) if (!sw.includes(`'${ev}'`)) problems.push(`sw.js: no ${ev} handler`);
}
const html = readFileSync(join(dir, 'index.html'), 'utf8');
if (!html.includes('rel="manifest"')) problems.push('index.html: no manifest link');
if (!html.includes('name="viewport"')) problems.push('index.html: no viewport meta');

if (problems.length) {
  console.error('PWA check failed:\n' + problems.join('\n'));
  process.exit(1);
}
console.info(`pwa check ok (${manifest.icons.length} icons, sw precaches all files)`);
