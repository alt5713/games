import { defineConfig } from '@playwright/test';

/**
 * Two targets:
 * - dev:  the Vite dev server, where `?debug` exposes the app for setting up board states.
 * - prod: the built dist/ via `vite preview`, which must work without any hooks.
 * Run `npm run build` first so dist/ is current.
 */
export default defineConfig({
  testDir: 'e2e',
  timeout: 60_000,
  retries: 0,
  workers: 1,
  use: { headless: true, viewport: { width: 405, height: 720 }, locale: 'ko-KR' },
  projects: [
    { name: 'dev', testMatch: /(smoke|edge|mobile|a11y|flow)\.spec\.ts/, use: { baseURL: 'http://localhost:5173' } },
    { name: 'prod', testMatch: /prod\.spec\.ts/, use: { baseURL: 'http://localhost:4173' } },
  ],
  webServer: [
    { command: 'npx vite --port 5173 --strictPort', url: 'http://localhost:5173', reuseExistingServer: true, timeout: 60_000 },
    { command: 'npm run preview', url: 'http://localhost:4173', reuseExistingServer: true, timeout: 60_000 },
  ],
});
