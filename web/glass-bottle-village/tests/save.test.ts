import { describe, it, expect } from 'vitest';
import { createInitialState, SAVE_VERSION } from '../src/core/state';
import { exportKey, importKey, loadState, migrate, saveState, SAVE_KEY, BACKUP_KEY, serialize, type KV } from '../src/core/save';
import { plantSeed } from '../src/core/garden';
import { craftItem, placeItem } from '../src/core/craft';
import { HOUR } from '../src/core/time';

const T0 = new Date('2026-10-31T09:00:00').getTime();
class Mem implements KV { m = new Map<string, string>(); getItem(k: string) { return this.m.get(k) ?? null; } setItem(k: string, v: string) { this.m.set(k, v); } }

function richState() {
  const s = createInitialState(T0);
  plantSeed(s, 'soil', 0, 'dewbell', T0);
  craftItem(s, 'pebble_stool');
  placeItem(s, 'pebble_stool', 'soil', 3);
  s.layers.soil.cells[3].item!.rot = 2;
  s.neighbors.bangul = { status: 'resident', hints: ['layer', 'plant', 'decor'], intimacy: 4, lastChatDay: '2026-10-31', movedInAt: T0 };
  s.plantDex.dewbell = { planted: 3, harvested: 2 };
  s.lang = 'en';
  return s;
}

describe('저장·불러오기', () => {
  it('저장 후 그대로 불러온다', () => {
    const kv = new Mem();
    const s = richState();
    expect(saveState(kv, s)).toBe(true);
    expect(loadState(kv, T0 + HOUR)).toEqual(s);
  });
  it('저장이 깨지면 이전 백업에서 불러온다', () => {
    const kv = new Mem();
    const s = richState();
    saveState(kv, s);
    s.stats.harvests = 9;
    saveState(kv, s);
    kv.setItem(SAVE_KEY, '{broken');
    expect(loadState(kv, T0)?.stats.harvests).toBe(0);
    expect(kv.getItem(BACKUP_KEY)).toBeTruthy();
  });
  it('저장이 없으면 null', () => {
    expect(loadState(new Mem(), T0)).toBeNull();
  });
  it('저장 크기는 수십 KB 이내(꽉 찬 병 기준)', () => {
    const s = createInitialState(T0);
    for (const L of Object.values(s.layers)) { L.open = true; L.cells = L.cells.map((_, i) => (i % 2 ? { plant: { id: 'starvine', plantedAt: T0, watered: true } } : { item: { id: 'crystal_light', rot: 3 } })); }
    s.claimedSeedCodes = Array.from({ length: 200 }, (_, i) => `S-${i}abcdef`);
    expect(serialize(s).length).toBeLessThan(30_000);
    expect(exportKey(s).length).toBeLessThan(40_000);
  });
});

describe('저장 마이그레이션', () => {
  it('v1(초기 형식)을 v2로 올린다', () => {
    const v1 = {
      v: 1, createdAt: T0, lastSeen: T0, maxSeen: T0, lastDay: '2026-10-31', lang: 'ko', sound: false,
      garden: { soil: [{ plant: { id: 'clover', plantedAt: T0, watered: false } }], moss: [{ item: { id: 'moss_sofa', rot: 1 } }] },
      openLayers: ['soil', 'moss'],
      inventory: { seeds: { dewbell: 2 }, produce: { clover: 1 }, materials: { leaf: 5 }, items: { pebble_stool: 1 } },
      neighbors: { bangul: { status: 'resident', hints: ['layer'], intimacy: 3 } },
      guest: null, nextGuestAt: 0, plantDex: {}, stats: { harvests: 4, crafts: 1, photos: 0, moveIns: 1 },
      waterCharges: 2, tutorial: 6, rng: 5, claimedSeedCodes: [],
    };
    const s = migrate(v1, T0);
    expect(s.v).toBe(SAVE_VERSION);
    expect(s.layers.soil.cells[0].plant?.id).toBe('clover');
    expect(s.layers.soil.cells).toHaveLength(12);
    expect(s.layers.moss.open).toBe(true);
    expect(s.layers.moss.cells[0].item).toEqual({ id: 'moss_sofa', rot: 1 });
    expect(s.layers.sky.open).toBe(false);
    expect(s.seeds).toEqual({ dewbell: 2 });
    expect(s.materials.leaf).toBe(5);
    expect(s.materials.dew).toBe(0);
    expect(s.items.pebble_stool).toBe(1);
    expect(s.neighbors.bangul.intimacy).toBe(3);
    expect(s.neighbors.posil.status).toBe('unknown');
    expect(s.homeHintShown).toBe(false);
    expect(s.shop.bottle).toBe('classic');
    expect(s.sound).toBe(false);
  });
  it('모르는 식물·가구·이웃은 버리고, 더 새 버전은 거부한다', () => {
    const s = createInitialState(T0) as unknown as Record<string, unknown>;
    (s.layers as Record<string, { cells: unknown[] }>).soil.cells[0] = { plant: { id: 'nope', plantedAt: T0 }, item: { id: 'zzz', rot: 0 } };
    s.guest = { id: 'stranger', arrivedAt: T0, gifted: false };
    const m = migrate(s, T0);
    expect(m.layers.soil.cells[0]).toEqual({});
    expect(m.guest).toBeNull();
    expect(() => migrate({ v: 99 }, T0)).toThrow();
  });
});

describe('병 열쇠', () => {
  it('내보내기 → 불러오기 왕복이 같다', () => {
    const s = richState();
    const key = exportKey(s);
    expect(key.startsWith(`GBV${SAVE_VERSION}.`)).toBe(true);
    expect(importKey(key, T0)).toEqual(s);
  });
  it('줄바꿈·공백이 섞여도 읽는다', () => {
    const s = richState();
    const key = exportKey(s);
    const messy = `  ${key.slice(0, 20)}\n${key.slice(20)} `;
    expect(importKey(messy, T0)).toEqual(s);
  });
  it('한 글자라도 바뀌면 거부(체크섬)', () => {
    const key = exportKey(richState());
    const i = 10;
    const bad = key.slice(0, i) + (key[i] === 'A' ? 'B' : 'A') + key.slice(i + 1);
    expect(importKey(bad, T0)).toBeNull();
    expect(importKey('hello', T0)).toBeNull();
  });
});
