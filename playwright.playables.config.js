import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: 'tests/playables',
  timeout: 180_000,
  retries: 0,
  workers: 1,
  reporter: [['list']],
  globalSetup: './tests/playables/setup.mjs',
  use: {
    locale: 'ko-KR',
    launchOptions: { args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] },
  },
});
