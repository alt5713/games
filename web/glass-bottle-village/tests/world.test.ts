import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { checkUnlocks, layerStatus } from '../src/core/progress';
import { seasonOf, seasonSeedPool, seasonOnlyPlants } from '../src/core/season';
import { weatherFor, WEATHER_TABLE } from '../src/core/weather';
import { PLANTS } from '../src/data/plants';

const T0 = new Date('2026-10-31T09:00:00').getTime();

describe('층 열기', () => {
  it('처음엔 흙층만 열려 있다', () => {
    const s = createInitialState(T0);
    expect([s.layers.soil.open, s.layers.moss.open, s.layers.sky.open]).toEqual([true, false, false]);
    expect(checkUnlocks(s)).toEqual([]);
  });
  it('이웃 1명 + 수확 3번이면 이끼 언덕이 열린다', () => {
    const s = createInitialState(T0);
    s.neighbors.bangul.status = 'resident';
    s.stats.harvests = 2;
    expect(checkUnlocks(s)).toEqual([]);
    s.stats.harvests = 3;
    expect(checkUnlocks(s)).toEqual(['moss']);
    expect(s.layers.moss.open).toBe(true);
    expect(checkUnlocks(s)).toEqual([]);
  });
  it('이웃 4명 + 수확 15번이면 하늘정원까지 한 번에(Phase 8 밸런스 조정 값)', () => {
    const s = createInitialState(T0);
    for (const id of ['bangul', 'kkomul', 'ttokttak', 'jagal']) s.neighbors[id].status = 'resident';
    s.stats.harvests = 14;
    expect(checkUnlocks(s)).toEqual(['moss']);
    s.stats.harvests = 15;
    s.layers.moss.open = false;
    expect(checkUnlocks(s)).toEqual(['moss', 'sky']);
    const st = layerStatus(s, 'sky');
    expect(st.open && st.ready).toBe(true);
  });
});

describe('계절 판정', () => {
  it('현실 월에 따라 계절', () => {
    const at = (m: number) => new Date(2026, m - 1, 15).getTime();
    expect([3, 4, 5].map((m) => seasonOf(at(m)))).toEqual(['spring', 'spring', 'spring']);
    expect([6, 7, 8].map((m) => seasonOf(at(m)))).toEqual(['summer', 'summer', 'summer']);
    expect([9, 10, 11].map((m) => seasonOf(at(m)))).toEqual(['autumn', 'autumn', 'autumn']);
    expect([12, 1, 2].map((m) => seasonOf(at(m)))).toEqual(['winter', 'winter', 'winter']);
  });
  it('계절마다 한정 씨앗이 달라진다', () => {
    expect(seasonOnlyPlants('spring')).toEqual(['cherrypuff', 'peavine']);
    expect(seasonOnlyPlants('winter')).toEqual(['snowbell', 'pinesprout']);
    const always = PLANTS.filter((p) => p.seasons.length === 0).length;
    expect(seasonSeedPool('autumn')).toHaveLength(always + 2);
    expect(seasonSeedPool('autumn')).not.toContain('snowbell');
  });
});

describe('병 속 날씨표', () => {
  it('같은 날은 같은 날씨, 계절표 안에서만 나온다', () => {
    const w1 = weatherFor(T0, 'autumn');
    expect(weatherFor(T0 + 3 * 3600_000, 'autumn')).toBe(w1);
    const allowed = WEATHER_TABLE.winter.map(([w]) => w);
    for (let d = 0; d < 60; d++) expect(allowed).toContain(weatherFor(T0 + d * 86400_000, 'winter'));
  });
  it('여름에 눈은 오지 않는다', () => {
    for (let d = 0; d < 90; d++) expect(weatherFor(T0 + d * 86400_000, 'summer')).not.toBe('snow');
  });
});
