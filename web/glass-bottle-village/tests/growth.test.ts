import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { HOUR, effectiveNow, elapsed, growthProgress, growthStage, isRipe, offlineElapsed, remainingMs } from '../src/core/time';
import { harvestPlant, nextHarvestAt, plantSeed, ripenedSince, waterPlant } from '../src/core/garden';
import { PLANTS } from '../src/data/plants';

const T0 = new Date('2026-10-31T09:00:00').getTime();

describe('성장 시간 계산', () => {
  it('3·8·24시간 식물이 섞여 있다', () => {
    const hours = new Set(PLANTS.map((p) => p.growHours));
    expect([...hours].sort((a, b) => a - b)).toEqual([3, 8, 24]);
    expect(PLANTS).toHaveLength(20);
  });
  it('심은 시각 기준으로 진행도·단계·남은 시간이 맞다', () => {
    const p = { id: 'tinyberry', plantedAt: T0, watered: false }; // 8시간
    expect(growthProgress(p, T0)).toBe(0);
    expect(growthStage(p, T0)).toBe(0);
    expect(growthProgress(p, T0 + 4 * HOUR)).toBeCloseTo(0.5);
    expect(growthStage(p, T0 + 2 * HOUR)).toBe(1);
    expect(growthStage(p, T0 + 5 * HOUR)).toBe(2);
    expect(remainingMs(p, T0 + 6 * HOUR)).toBe(2 * HOUR);
    expect(isRipe(p, T0 + 8 * HOUR - 1)).toBe(false);
    expect(isRipe(p, T0 + 8 * HOUR)).toBe(true);
  });
});

describe('오프라인 경과', () => {
  it('마지막 접속과 현재 차이로 계산', () => {
    expect(offlineElapsed({ lastSeen: T0 }, T0 + 5 * HOUR)).toBe(5 * HOUR);
  });
  it('시계를 되돌리면 음수 대신 0', () => {
    expect(elapsed(T0, T0 - HOUR)).toBe(0);
    expect(offlineElapsed({ lastSeen: T0 }, T0 - 10 * HOUR)).toBe(0);
  });
  it('시계를 되돌려도 식물이 덜 자란 상태로 돌아가지 않는다', () => {
    const s = createInitialState(T0);
    plantSeed(s, 'soil', 0, 'dewbell', T0);
    s.maxSeen = T0 + 3 * HOUR;
    const now = effectiveNow(s, T0 - 2 * HOUR);
    expect(now).toBe(T0 + 3 * HOUR);
    expect(isRipe(s.layers.soil.cells[0].plant!, now)).toBe(true);
  });
  it('지난 접속 이후 다 자란 식물 수', () => {
    const s = createInitialState(T0); // 클로버 하나는 이미 다 자람
    plantSeed(s, 'soil', 0, 'dewbell', T0);
    expect(ripenedSince(s, T0, T0 + 4 * HOUR)).toBe(1);
  });
});

describe('시들지 않음', () => {
  it('다 자란 뒤 1년이 지나도 다 자람 상태로 기다린다', () => {
    const p = { id: 'clover', plantedAt: T0, watered: false };
    const later = T0 + 365 * 24 * HOUR;
    expect(growthStage(p, later)).toBe(3);
    expect(growthProgress(p, later)).toBe(1);
    expect(isRipe(p, later)).toBe(true);
  });
  it('1년 뒤에도 거둘 수 있다', () => {
    const s = createInitialState(T0);
    const r = harvestPlant(s, 'soil', 5, T0 + 365 * 24 * HOUR);
    expect(r.ok).toBe(true);
  });
});

describe('심기·물·수확', () => {
  it('씨앗을 쓰고, 빈 칸에만 심는다', () => {
    const s = createInitialState(T0);
    expect(plantSeed(s, 'soil', 0, 'dewbell', T0).ok).toBe(true);
    expect(s.seeds.dewbell).toBe(1);
    expect(plantSeed(s, 'soil', 0, 'dewbell', T0)).toEqual({ ok: false, reason: 'occupied' });
    expect(plantSeed(s, 'soil', 1, 'starvine', T0)).toEqual({ ok: false, reason: 'noSeed' });
    expect(plantSeed(s, 'moss', 1, 'dewbell', T0)).toEqual({ ok: false, reason: 'layerLocked' });
  });
  it('덜 자라면 거둘 수 없고, 다 자라면 재료·작물·씨앗을 준다', () => {
    const s = createInitialState(T0);
    plantSeed(s, 'soil', 0, 'dewbell', T0);
    expect(harvestPlant(s, 'soil', 0, T0 + HOUR)).toEqual({ ok: false, reason: 'notRipe' });
    const r = harvestPlant(s, 'soil', 0, T0 + 3 * HOUR);
    expect(r.ok).toBe(true);
    if (!r.ok) return;
    expect(r.gain.materials.dew).toBe(2);
    expect(s.produce.dewbell).toBe(1);
    expect(r.gain.seeds.dewbell).toBeGreaterThanOrEqual(1);
    expect(s.layers.soil.cells[0].plant).toBeUndefined();
    expect(s.plantDex.dewbell.harvested).toBe(1);
    expect(s.stats.harvests).toBe(1);
  });
  it('물 준 식물은 성장 시간은 같고 이슬 +1', () => {
    const s = createInitialState(T0);
    plantSeed(s, 'soil', 0, 'mossball', T0);
    expect(waterPlant(s, 'soil', 0, T0).ok).toBe(true);
    expect(waterPlant(s, 'soil', 0, T0)).toEqual({ ok: false, reason: 'already' });
    expect(s.waterCharges).toBe(4);
    expect(isRipe(s.layers.soil.cells[0].plant!, T0 + 3 * HOUR)).toBe(true);
    const r = harvestPlant(s, 'soil', 0, T0 + 3 * HOUR);
    expect(r.ok && r.gain.materials.dew).toBe(1);
  });
  it('보관함 한도를 넘지 않는다', () => {
    const s = createInitialState(T0);
    s.materials.moss = 49;
    plantSeed(s, 'soil', 0, 'mossball', T0);
    harvestPlant(s, 'soil', 0, T0 + 3 * HOUR);
    expect(s.materials.moss).toBe(50);
  });
  it('다음 수확 시각은 가장 빨리 자라는 식물 기준', () => {
    const s = createInitialState(T0);
    plantSeed(s, 'soil', 0, 'dewbell', T0);
    s.seeds.starvine = 1;
    plantSeed(s, 'soil', 1, 'starvine', T0);
    expect(nextHarvestAt(s, T0)).toBe(T0 + 3 * HOUR);
    expect(nextHarvestAt(s, T0 + 4 * HOUR)).toBe(T0 + 24 * HOUR);
  });
});
