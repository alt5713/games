import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: 'tests/smoke',
  timeout: 60_000,
  retries: 0,
  reporter: [['list']],
  use: {
    baseURL: 'http://127.0.0.1:4173/tiny-dash/',
    locale: 'ko-KR',
    launchOptions: { args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] },
  },
  webServer: {
    command: 'node tools/serve.mjs public 4173',
    url: 'http://127.0.0.1:4173/tiny-dash/',
    reuseExistingServer: true,
  },
});
