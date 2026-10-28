import { defineConfig } from 'vitest/config';

/** npm run balance: 밸런스 리포트만 실행 (느림, 기본 테스트에서 제외) */
export default defineConfig({
  test: { include: ['tests/balance/report.ts'], environment: 'node', testTimeout: 1_800_000 },
});
