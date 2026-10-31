import { describe, it, expect } from 'vitest';
import { PLANTS } from '../src/data/plants';
import { ITEMS } from '../src/data/items';
import { NEIGHBORS } from '../src/data/neighbors';
import { LAYERS } from '../src/data/layers';
import { MATERIAL_IDS } from '../src/data/materials';

describe('데이터 모델', () => {
  it('MVP 수량: 식물 20, 가구·장식 40, 이웃 8, 층 3, 재료 8', () => {
    expect(PLANTS).toHaveLength(20);
    expect(ITEMS).toHaveLength(40);
    expect(NEIGHBORS).toHaveLength(8);
    expect(LAYERS).toHaveLength(3);
    expect(MATERIAL_IDS).toHaveLength(8);
  });
  it('id가 겹치지 않는다', () => {
    for (const arr of [PLANTS, ITEMS, NEIGHBORS]) {
      expect(new Set(arr.map((x) => x.id)).size).toBe(arr.length);
    }
  });
  it('이웃이 원하는 식물과 취향이 실제 데이터에 있다', () => {
    for (const n of NEIGHBORS) {
      expect(PLANTS.some((p) => p.id === n.wantPlant)).toBe(true);
      expect(PLANTS.some((p) => p.tag === n.taste.plantTag && p.seasons.length === 0)).toBe(true);
      expect(ITEMS.some((i) => i.tag === n.taste.decorTag)).toBe(true);
    }
  });
  it('재료 비용은 모두 알려진 재료', () => {
    for (const i of ITEMS) for (const k of Object.keys(i.cost)) expect(MATERIAL_IDS).toContain(k);
  });
  it('모든 이름은 한국어·영어가 있다', () => {
    for (const x of [...PLANTS, ...ITEMS, ...NEIGHBORS]) {
      expect(x.name.ko.length).toBeGreaterThan(0);
      expect(x.name.en.length).toBeGreaterThan(0);
    }
  });
});
