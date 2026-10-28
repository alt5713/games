import { defineConfig, type Plugin } from 'vitest/config';
import { resolve } from 'node:path';
import { stampServiceWorker } from './scripts/sw-version';

/** 빌드 후 sw.js 에 내용 해시 기반 캐시 버전과 미리 캐시할 파일 목록을 넣는다 */
function swVersion(): Plugin {
  let outDir = 'dist';
  return {
    name: 'starroad-sw-version',
    apply: 'build',
    configResolved(c) {
      outDir = resolve(c.root, c.build.outDir);
    },
    closeBundle() {
      const id = stampServiceWorker(outDir);
      console.info(`[sw] build id ${id}`);
    },
  };
}

export default defineConfig({
  // 상대 경로 빌드: dist/ 를 어떤 하위 경로에 올려도 동작하도록
  base: './',
  plugins: [swVersion()],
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
