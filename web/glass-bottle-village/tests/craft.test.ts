import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { availableRecipes, canCraft, craftItem, missingMaterials, moveItem, pickUpItem, placeItem, rotateItem } from '../src/core/craft';
import { ITEM_BY_ID } from '../src/data/items';
import { plantSeed } from '../src/core/garden';

const T0 = new Date('2026-10-31T09:00:00').getTime();

describe('제작 레시피', () => {
  it('재료가 있으면 만들고 재료가 줄어든다', () => {
    const s = createInitialState(T0); // pebble 3
    expect(canCraft(s, 'pebble_stool')).toBe(true);
    expect(craftItem(s, 'pebble_stool').ok).toBe(true);
    expect(s.materials.pebble).toBe(1);
    expect(s.items.pebble_stool).toBe(1);
    expect(s.stats.crafts).toBe(1);
  });
  it('재료가 모자라면 실패하고 아무것도 줄지 않는다', () => {
    const s = createInitialState(T0);
    expect(missingMaterials(s, ITEM_BY_ID.twig_bench)).toEqual({ twig: 3 });
    expect(craftItem(s, 'twig_bench')).toEqual({ ok: false, reason: 'notEnough' });
    expect(s.items.twig_bench).toBeUndefined();
  });
  it('닫힌 층의 레시피는 잠겨 있다', () => {
    const s = createInitialState(T0);
    s.materials.moss = 10; s.materials.fluff = 10;
    expect(craftItem(s, 'moss_sofa')).toEqual({ ok: false, reason: 'locked' });
    s.layers.moss.open = true;
    expect(craftItem(s, 'moss_sofa').ok).toBe(true);
    expect(availableRecipes(s).some((d) => d.id === 'moss_sofa')).toBe(true);
  });
});

describe('꾸미기 배치·회전', () => {
  it('빈 칸에 놓고, 옮기고, 돌리고, 다시 넣는다', () => {
    const s = createInitialState(T0);
    craftItem(s, 'pebble_stool');
    expect(placeItem(s, 'pebble_stool', 'soil', 0).ok).toBe(true);
    expect(s.items.pebble_stool).toBeUndefined();
    expect(placeItem(s, 'pebble_stool', 'soil', 1)).toEqual({ ok: false, reason: 'noItem' });
    expect(rotateItem(s, 'soil', 0)).toEqual({ ok: true, rot: 1 });
    rotateItem(s, 'soil', 0); rotateItem(s, 'soil', 0);
    expect(rotateItem(s, 'soil', 0)).toEqual({ ok: true, rot: 0 });
    expect(moveItem(s, { layer: 'soil', idx: 0 }, { layer: 'soil', idx: 3 }).ok).toBe(true);
    expect(s.layers.soil.cells[3].item?.id).toBe('pebble_stool');
    expect(pickUpItem(s, 'soil', 3).ok).toBe(true);
    expect(s.items.pebble_stool).toBe(1);
  });
  it('식물이 있거나 닫힌 층에는 놓을 수 없다', () => {
    const s = createInitialState(T0);
    craftItem(s, 'pebble_stool');
    plantSeed(s, 'soil', 0, 'dewbell', T0);
    expect(placeItem(s, 'pebble_stool', 'soil', 0)).toEqual({ ok: false, reason: 'occupied' });
    expect(placeItem(s, 'pebble_stool', 'moss', 0)).toEqual({ ok: false, reason: 'layerLocked' });
  });
});
