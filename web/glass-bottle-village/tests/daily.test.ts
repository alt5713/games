import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { openBottle, touch, MIST_AFTER } from '../src/core/daily';
import { plantSeed } from '../src/core/garden';
import { HOUR } from '../src/core/time';

const T0 = new Date('2026-10-31T09:00:00').getTime();

describe('접속 시 오프라인 경과', () => {
  it('떠나 있던 시간과 그동안 다 자란 식물 수를 알려 준다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    plantSeed(s, 'soil', 0, 'dewbell', T0); // 3h
    s.seeds.tinyberry = 1;
    plantSeed(s, 'soil', 1, 'tinyberry', T0); // 8h
    touch(s, T0);
    const sum = openBottle(s, T0 + 5 * HOUR);
    expect(sum.awayMs).toBe(5 * HOUR);
    expect(sum.ripened).toBe(1);
    expect(sum.misty).toBe(true);
    expect(s.lastSeen).toBe(T0 + 5 * HOUR);
  });
  it('짧게 떠나면 김이 서리지 않는다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    expect(openBottle(s, T0 + MIST_AFTER - 1).misty).toBe(false);
  });
  it('시계를 되돌리면 경과 0, 새 날도 다시 오지 않는다(저장된 시각은 같이 앞당김)', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    openBottle(s, T0 + 2 * HOUR);
    const sum = openBottle(s, T0 - 30 * HOUR);
    expect(sum.awayMs).toBe(0);
    expect(sum.newDay).toBe(false);
    expect(s.lastSeen).toBe(T0 - 30 * HOUR);
    expect(s.lastDay).toBe('2026-10-31');
  });
  it('날짜가 바뀌면 물뿌리개가 차고 오늘의 씨앗을 준다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    s.waterCharges = 0;
    const seedsBefore = Object.values(s.seeds).reduce((a, b) => a + b, 0);
    const sum = openBottle(s, T0 + 24 * HOUR);
    expect(sum.newDay).toBe(true);
    expect(s.waterCharges).toBe(5);
    expect(sum.dailySeed).toBeTruthy();
    expect(Object.values(s.seeds).reduce((a, b) => a + b, 0)).toBe(seedsBefore + 1);
    expect(openBottle(s, T0 + 25 * HOUR).newDay).toBe(false);
  });
});
