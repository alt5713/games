import type { Cell, LayerId, MaterialId, Mats, SaveState } from './types';
import { CELLS_PER_LAYER } from '../data/layers';
import { MATERIAL_CAP, MATERIAL_CAP_EXPANDED, MATERIAL_IDS } from '../data/materials';
import { NEIGHBORS } from '../data/neighbors';
import { HOUR, dayKey } from './time';

export const SAVE_VERSION = 2;

export function emptyCells(): Cell[] {
  return Array.from({ length: CELLS_PER_LAYER }, () => ({}));
}

export function emptyMaterials(): Record<MaterialId, number> {
  return Object.fromEntries(MATERIAL_IDS.map((m) => [m, 0])) as Record<MaterialId, number>;
}

export const WATER_PER_DAY = 5;

/** 첫 실행 상태. 바로 거둘 수 있는 클로버 하나와 재료 조금을 준다(첫 1분 안에 첫 이사 가능). */
export function createInitialState(now: number, seed = 20261031): SaveState {
  const soil = emptyCells();
  soil[5] = { plant: { id: 'clover', plantedAt: now - 3 * HOUR, watered: false } };
  const materials = emptyMaterials();
  materials.pebble = 3;
  materials.leaf = 1;
  return {
    v: SAVE_VERSION,
    createdAt: now,
    lastSeen: now,
    maxSeen: now,
    lastDay: dayKey(now),
    lang: 'ko',
    sound: true,
    layers: {
      soil: { open: true, cells: soil },
      moss: { open: false, cells: emptyCells() },
      sky: { open: false, cells: emptyCells() },
    },
    seeds: { clover: 1, dewbell: 2, mossball: 1 },
    produce: {},
    materials,
    items: {},
    neighbors: Object.fromEntries(NEIGHBORS.map((n) => [n.id, { status: 'unknown', hints: [], intimacy: 0 }])),
    guest: null,
    nextGuestAt: 0,
    plantDex: { clover: { planted: 1, harvested: 0 } },
    stats: { harvests: 0, crafts: 0, photos: 0, moveIns: 0 },
    waterCharges: WATER_PER_DAY,
    tutorial: 0,
    rng: seed,
    claimedSeedCodes: [],
    shop: { owned: [], bottle: 'classic', windowBg: 'sunny', lastSeedBagDay: '' },
    homeHintShown: false,
    bigText: false,
    calm: false,
  };
}

export function materialCap(state: SaveState): number {
  return state.shop.owned.includes('storage_plus') ? MATERIAL_CAP_EXPANDED : MATERIAL_CAP;
}

/** 재료 넣기(보관함 한도까지). 실제로 들어간 양을 돌려준다. */
export function addMaterials(state: SaveState, mats: Mats): Mats {
  const cap = materialCap(state);
  const added: Mats = {};
  for (const [k, v] of Object.entries(mats) as [MaterialId, number][]) {
    const before = state.materials[k] ?? 0;
    const after = Math.min(cap, before + v);
    state.materials[k] = after;
    if (after - before > 0) added[k] = after - before;
  }
  return added;
}

export function addCount(rec: Record<string, number>, id: string, n = 1): void {
  rec[id] = Math.max(0, (rec[id] ?? 0) + n);
  if (rec[id] === 0) delete rec[id];
}

export function getCell(state: SaveState, layer: LayerId, idx: number): Cell | undefined {
  return state.layers[layer]?.cells[idx];
}

export function residentCount(state: SaveState): number {
  return Object.values(state.neighbors).filter((n) => n.status === 'resident').length;
}
