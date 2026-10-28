import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import type { Plugin } from 'vite';
import { defineConfig } from 'vitest/config';
import { stampServiceWorker } from './scripts/sw-build';

const pkg = JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')) as { version: string };

/** 빌드가 끝나면 dist/sw.js 의 캐시 버전을 결과물 해시로 갱신 */
function serviceWorkerVersion(): Plugin {
  let outDir = 'dist';
  return {
    name: 'starroad-sw-version',
    apply: 'build',
    configResolved(c) {
      outDir = resolve(c.root, c.build.outDir);
    },
    closeBundle() {
      const id = stampServiceWorker(outDir, pkg.version);
      console.info(`[sw] cache version ${id}`);
    },
  };
}

export default defineConfig({
  // 상대 경로 빌드: dist/ 를 어떤 하위 경로에 올려도 동작하도록
  base: './',
  define: {
    __APP_VERSION__: JSON.stringify(pkg.version),
  },
  plugins: [serviceWorkerVersion()],
  build: {
    outDir: 'dist',
    target: 'es2020',
    sourcemap: false,
    chunkSizeWarningLimit: 1600,
    rollupOptions: {
      output: {
        manualChunks: {
          phaser: ['phaser'],
        },
      },
    },
  },
  test: {
    include: ['tests/unit/**/*.test.ts'],
    environment: 'node',
  },
});
