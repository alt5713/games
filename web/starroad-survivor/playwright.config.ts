import { defineConfig, devices } from '@playwright/test';

/** E2E 용 개발 모드 빌드(dist-e2e, window.__app 등 테스트 훅 포함) */
const PORT = 4183;
/** 실제 배포 빌드(dist, 디버그 훅 없음) — tests/e2e/prod.spec.ts 가 사용 */
export const PROD_PORT = 4184;

export default defineConfig({
  testDir: 'tests/e2e',
  timeout: 120_000,
  retries: 0,
  reporter: [['list']],
  use: {
    baseURL: `http://127.0.0.1:${PORT}`,
    trace: 'off',
  },
  projects: [
    { name: 'mobile-portrait', use: { ...devices['Pixel 7'], browserName: 'chromium' } },
    { name: 'desktop', use: { browserName: 'chromium', viewport: { width: 1280, height: 800 } } },
  ],
  webServer: [
    {
      command: `npx vite preview --outDir dist-e2e --port ${PORT} --strictPort --host 127.0.0.1`,
      url: `http://127.0.0.1:${PORT}`,
      reuseExistingServer: true,
      timeout: 60_000,
    },
    {
      command: `npx vite preview --outDir dist --port ${PROD_PORT} --strictPort --host 127.0.0.1`,
      url: `http://127.0.0.1:${PROD_PORT}`,
      reuseExistingServer: true,
      timeout: 60_000,
    },
  ],
});
