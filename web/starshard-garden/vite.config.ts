import { defineConfig, type Plugin } from 'vitest/config';
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';

/**
 * Writes dist/sw.js after the bundle is emitted: an offline-first service worker
 * that precaches every built file. The cache name is a hash of the file list +
 * contents, so a new build replaces the old cache.
 */
function serviceWorker(): Plugin {
  return {
    name: 'starshard-sw',
    apply: 'build',
    closeBundle() {
      const dist = 'dist';
      const files: string[] = [];
      (function walk(p: string) {
        for (const f of readdirSync(p)) {
          const full = join(p, f);
          if (statSync(full).isDirectory()) walk(full);
          else files.push(relative(dist, full).split('\\').join('/'));
        }
      })(dist);
      const list = files.filter((f) => f !== 'sw.js').sort();
      const hash = createHash('sha256');
      for (const f of list) hash.update(f).update(readFileSync(join(dist, f)));
      const version = hash.digest('hex').slice(0, 12);
      const template = readFileSync('src/sw-template.js', 'utf8');
      const out = template
        .replace('__CACHE_VERSION__', version)
        .replace('__PRECACHE__', JSON.stringify(['./', ...list.map((f) => `./${f}`)]));
      writeFileSync(join(dist, 'sw.js'), out);
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [serviceWorker()],
  build: {
    outDir: 'dist',
    target: 'es2020',
    sourcemap: false,
  },
  test: {
    include: ['tests/**/*.test.ts'],
    environment: 'node',
  },
});
