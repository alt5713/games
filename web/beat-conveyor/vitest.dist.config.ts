import { defineConfig } from 'vitest/config';

/** 빌드 결과물(dist/) 검사 전용 설정: npm run test:dist (npm run build 가 자동 실행) */
export default defineConfig({
  test: {
    include: ['tests/dist/**/*.test.ts'],
    environment: 'node',
  },
});
