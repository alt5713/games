import { defineConfig } from 'vitest/config';

export default defineConfig({
  // 상대 경로 빌드: dist/ 를 어떤 하위 경로에 올려도 동작하도록
  base: './',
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
