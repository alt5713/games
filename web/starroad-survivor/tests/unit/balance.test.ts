import { describe, expect, it } from 'vitest';
import { BUILDS, median, saveWithBudget, simulateRun } from '../balance/sim';
import { hpScale } from '../../src/data/waves';
import { xpToNext } from '../../src/core/stats';
import { MAX_ENEMIES } from '../../src/core/world';

/**
 * 밸런스 회귀 방지 (폴리싱 P4 에서 정한 목표 구간). 전체 표는 `npm run balance` → balance-report.md.
 * 표본이 작아(시드 3) 구간을 넉넉히 잡는다.
 */
describe('밸런스 목표 구간', () => {
  const seeds = [1000, 8919, 16838];

  it('첫 런(메타 없음, 별빛 탄): 1분 안에 죽지 않고, 첫 보스(2:30) 전후~완주 사이에서 끝난다', () => {
    const rs = seeds.map((s) => simulateRun(BUILDS[0], 'casual', s).stats);
    for (const r of rs) expect(r.time, '1분 이내 사망 = 너무 어려움').toBeGreaterThan(60);
    const med = median(rs.map((r) => r.time));
    expect(med).toBeGreaterThan(150);
    expect(med).toBeLessThanOrEqual(300);
    // 첫 1분 동안 피해를 조금은 받는다 (너무 쉬운 구간 방지: 2분 시점 체력이 모두 100% 는 아님)
    expect(rs.some((r) => (r.curve.find((c) => c[0] === 120)?.[3] ?? 100) < 100)).toBe(true);
  }, 120_000);

  it('강화가 쌓이면 더 오래 버틴다 (별조각 3000 어치 강화 > 강화 없음)', () => {
    const base = median(seeds.map((s) => simulateRun(BUILDS[3], 'skilled', s).stats.time));
    const save = saveWithBudget(3000);
    const meta = median(seeds.map((s) => simulateRun(BUILDS[3], 'skilled', s, save).stats.time));
    expect(meta).toBeGreaterThanOrEqual(base);
  }, 180_000);

  it('적 밀도: 4분대에 200마리 이상 (서바이버 손맛), 스폰 상한 300 + 무리 이벤트 여유(풀 400) 이내', () => {
    const r = simulateRun(BUILDS[1], 'skilled', 42, saveWithBudget(3000)).stats;
    const at240 = r.curve.find((c) => c[0] === 240);
    expect(at240?.[1]).toBeGreaterThan(200);
    for (const c of r.curve) expect(c[1]).toBeLessThanOrEqual(MAX_ENEMIES);
  }, 120_000);

  it('스테이지 2 는 같은 강화에서 스테이지 1 보다 어렵다 (생존 중앙값)', () => {
    const save = saveWithBudget(1500);
    const t1 = median(seeds.map((s) => simulateRun(BUILDS[4], 'casual', s, save, 'street').stats.time));
    const t2 = median(seeds.map((s) => simulateRun(BUILDS[4], 'casual', s, save, 'rooftop').stats.time));
    expect(t2).toBeLessThanOrEqual(t1);
    expect(t2).toBeGreaterThan(90); // 그래도 1분 반은 버틴다
  }, 180_000);

  it('곡선 수치 (조정값 고정)', () => {
    expect(xpToNext(1)).toBe(5);
    expect(xpToNext(10)).toBe(57);
    expect(hpScale(270)).toBeCloseTo(3.07, 1);
  });
});
