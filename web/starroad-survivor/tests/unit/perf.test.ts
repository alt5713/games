import { describe, expect, it } from 'vitest';
import { World } from '../../src/core/world';

/**
 * 로직 프레임 비용 측정: 적 300 마리가 플레이어를 둘러싼 상태에서 step 1회 평균 시간.
 * 저사양 모바일은 데스크톱 노드보다 4~6배 느리다고 보고 예산을 2ms 로 잡는다 (60fps 프레임 16.7ms).
 */
describe('성능', () => {
  it('적 300 + 이동·밀어내기·접촉 처리 1 스텝 평균 < 2ms', () => {
    const w = new World({ seed: 11 });
    w.god = true;
    w.spawningEnabled = false;
    for (let i = 0; i < 300; i++) {
      const a = (i / 300) * Math.PI * 2;
      const r = 120 + (i % 10) * 40;
      w.spawnEnemy(i % 5 === 0 ? 'hulk' : 'drop', Math.cos(a) * r, Math.sin(a) * r);
    }
    w.input = { x: 0.7, y: 0.3 };
    for (let i = 0; i < 60; i++) w.step(1 / 60); // 워밍업
    const N = 600;
    const t0 = performance.now();
    for (let i = 0; i < N; i++) w.step(1 / 60);
    const avg = (performance.now() - t0) / N;
    console.info(`[perf] 300 enemies: ${avg.toFixed(3)} ms/step`);
    expect(w.enemies.count).toBe(300);
    expect(avg).toBeLessThan(2);
  });
});
