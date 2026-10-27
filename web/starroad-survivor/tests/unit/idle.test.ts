import { describe, expect, it } from 'vitest';
import {
  accrueOffline, accrueOnline, baseRate, capAmount, capHours, claim, newIdleState, ratePerHour, upgrade, upgradeCost,
  CLOCK_TOLERANCE_MS, IDLE_MAX_LEVEL,
} from '../../src/core/idle';

const H = 3600_000;
const T0 = Date.UTC(2026, 9, 1);

describe('연습실 수치', () => {
  it('레벨이 오를수록 속도·한도·비용이 증가', () => {
    for (let l = 2; l <= IDLE_MAX_LEVEL; l++) {
      expect(baseRate(l)).toBeGreaterThan(baseRate(l - 1));
      expect(capHours(l)).toBeGreaterThanOrEqual(capHours(l - 1));
      if (l < IDLE_MAX_LEVEL) expect(upgradeCost(l)!).toBeGreaterThan(upgradeCost(l - 1)!);
    }
    expect(upgradeCost(IDLE_MAX_LEVEL)).toBeNull();
    expect(capHours(1)).toBe(4);
    expect(capHours(99)).toBe(12);
  });
  it('최고 생존 시간 보너스는 최대 +50%', () => {
    expect(ratePerHour(1, 0)).toBe(20);
    expect(ratePerHour(1, 300)).toBe(30);
    expect(ratePerHour(1, 9999)).toBe(30);
  });
});

describe('오프라인 적립', () => {
  it('경과 시간 × 시간당 적립, 한도에서 멈춤', () => {
    const s = newIdleState(T0);
    const r = accrueOffline(s, T0 + 2 * H, 0);
    expect(r.clock).toBe('ok');
    expect(r.gained).toBeCloseTo(40);
    const r2 = accrueOffline(s, T0 + 100 * H, 0);
    expect(s.stored).toBe(capAmount(1, 0));
    expect(r2.gained).toBeCloseTo(capAmount(1, 0) - 40);
  });

  it('같은 시각에 다시 계산해도 두 번 주지 않는다', () => {
    const s = newIdleState(T0);
    accrueOffline(s, T0 + H, 0);
    expect(accrueOffline(s, T0 + H, 0).gained).toBe(0);
  });

  it('시계를 되돌리면 보상 없음 + 실제 시간이 따라잡을 때까지 적립 정지', () => {
    const s = newIdleState(T0);
    // 시계를 10시간 앞으로 → 한도(4시간)만큼만 받는다
    const cheat = accrueOffline(s, T0 + 10 * H, 0);
    expect(cheat.gained).toBeCloseTo(80);
    claim(s);
    // 원래 시각으로 되돌림 → 탐지, 보상 없음
    const back = accrueOffline(s, T0 + 1 * H, 0);
    expect(back.clock).toBe('backward');
    expect(back.gained).toBe(0);
    // 실제 시간 9시간 후(여전히 조작 시각 이전) → 여전히 없음
    expect(accrueOffline(s, T0 + 9.5 * H, 0).gained).toBe(0);
    // 조작 시각을 지나면 그 이후분만 적립
    expect(accrueOffline(s, T0 + 11 * H, 0).gained).toBeCloseTo(20);
  });

  it('허용 오차 안의 작은 역행은 정상 처리', () => {
    const s = newIdleState(T0);
    accrueOffline(s, T0 + H, 0);
    const r = accrueOffline(s, T0 + H - CLOCK_TOLERANCE_MS / 2, 0);
    expect(r.clock).toBe('ok');
    expect(r.gained).toBe(0);
  });

  it('NaN 시각은 무시', () => {
    const s = newIdleState(T0);
    expect(accrueOffline(s, NaN, 0).gained).toBe(0);
    expect(s.lastTickAt).toBe(T0);
  });
});

describe('온라인 적립', () => {
  it('단조 시계 경과만큼 적립, 벽시계를 앞으로 돌려도 추가 이득 없음', () => {
    const s = newIdleState(T0);
    const g = accrueOnline(s, 30 * 60 * 1000, T0 + 50 * H, 0); // 30분 지났는데 벽시계는 50시간 점프
    expect(g).toBeCloseTo(10);
    // 이후 오프라인 계산은 점프한 시각 기준이라 추가 적립 없음
    expect(accrueOffline(s, T0 + 50 * H, 0).gained).toBe(0);
  });
  it('켜 둔 채 시계를 되돌리면 다음 오프라인 계산에서 걸린다', () => {
    const s = newIdleState(T0 + 5 * H);
    accrueOnline(s, 1000, T0, 0);
    expect(accrueOffline(s, T0 + H, 0).clock).toBe('backward');
  });
});

describe('받기·확장', () => {
  it('정수만 꺼내고 소수는 남긴다, 2배', () => {
    const s = newIdleState(T0);
    s.stored = 12.75;
    expect(claim(s, 2)).toBe(24);
    expect(s.stored).toBeCloseTo(0.75);
    s.stored = 5;
    expect(claim(s, 7)).toBe(10); // 배율은 최대 2
  });
  it('비용이 모자라면 확장 불가', () => {
    const s = newIdleState(T0);
    expect(upgrade(s, 10)).toBeNull();
    expect(upgrade(s, 1000)).toBe(80);
    expect(s.level).toBe(2);
  });
});
