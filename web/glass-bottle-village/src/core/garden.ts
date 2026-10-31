import type { LayerId, Mats, SaveState } from './types';
import { PLANT_BY_ID } from '../data/plants';
import { addCount, addMaterials, getCell } from './state';
import { effectiveNow, isRipe, ripeAt } from './time';
import { nextRandom, pick } from './rng';
import { seasonOf, seasonSeedPool } from './season';

export type Fail = { ok: false; reason: string };
export type Ok<T = object> = { ok: true } & T;

export function plantSeed(state: SaveState, layer: LayerId, idx: number, plantId: string, now: number): Ok | Fail {
  const L = state.layers[layer];
  if (!L?.open) return { ok: false, reason: 'layerLocked' };
  const cell = getCell(state, layer, idx);
  if (!cell) return { ok: false, reason: 'noCell' };
  if (cell.plant || cell.item) return { ok: false, reason: 'occupied' };
  if (!PLANT_BY_ID[plantId]) return { ok: false, reason: 'unknownPlant' };
  if ((state.seeds[plantId] ?? 0) <= 0) return { ok: false, reason: 'noSeed' };
  addCount(state.seeds, plantId, -1);
  cell.plant = { id: plantId, plantedAt: effectiveNow(state, now), watered: false };
  const dex = (state.plantDex[plantId] ??= { planted: 0, harvested: 0 });
  dex.planted++;
  return { ok: true };
}

/** 물 주기: 자라는 중인 식물에 한 번. 성장 시간은 그대로, 거둘 때 이슬 +1. */
export function waterPlant(state: SaveState, layer: LayerId, idx: number, now: number): Ok | Fail {
  const cell = getCell(state, layer, idx);
  const p = cell?.plant;
  if (!p) return { ok: false, reason: 'noPlant' };
  if (isRipe(p, effectiveNow(state, now))) return { ok: false, reason: 'ripe' };
  if (p.watered) return { ok: false, reason: 'already' };
  if (state.waterCharges <= 0) return { ok: false, reason: 'noWater' };
  state.waterCharges--;
  p.watered = true;
  return { ok: true };
}

export interface HarvestGain { plantId: string; materials: Mats; seeds: Record<string, number> }

export const BONUS_SEED_CHANCE = 0.3;

export function harvestPlant(state: SaveState, layer: LayerId, idx: number, now: number): Ok<{ gain: HarvestGain }> | Fail {
  const cell = getCell(state, layer, idx);
  const p = cell?.plant;
  if (!cell || !p) return { ok: false, reason: 'noPlant' };
  const t = effectiveNow(state, now);
  if (!isRipe(p, t)) return { ok: false, reason: 'notRipe' };
  const def = PLANT_BY_ID[p.id];
  const mats: Mats = { ...def.yields };
  if (p.watered) mats.dew = (mats.dew ?? 0) + 1;
  const added = addMaterials(state, mats);
  addCount(state.produce, p.id, 1);
  const seeds: Record<string, number> = { [p.id]: 1 };
  if (nextRandom(state) < BONUS_SEED_CHANCE) {
    const bonus = pick(state, seasonSeedPool(seasonOf(t)));
    seeds[bonus] = (seeds[bonus] ?? 0) + 1;
  }
  for (const [id, n] of Object.entries(seeds)) addCount(state.seeds, id, n);
  const dex = (state.plantDex[p.id] ??= { planted: 0, harvested: 0 });
  dex.harvested++;
  state.stats.harvests++;
  delete cell.plant;
  return { ok: true, gain: { plantId: p.id, materials: added, seeds } };
}

/** 모든 층의 식물 목록 */
export function allPlants(state: SaveState) {
  const out: { layer: LayerId; idx: number; plant: NonNullable<SaveState['layers']['soil']['cells'][number]['plant']> }[] = [];
  for (const layer of Object.keys(state.layers) as LayerId[]) {
    state.layers[layer].cells.forEach((c, idx) => c.plant && out.push({ layer, idx, plant: c.plant }));
  }
  return out;
}

export function ripeCount(state: SaveState, now: number): number {
  const t = effectiveNow(state, now);
  return allPlants(state).filter((x) => isRipe(x.plant, t)).length;
}

/** 다음 수확 예정 시각(자라는 중인 식물 중 가장 빠른 것). 없으면 null */
export function nextHarvestAt(state: SaveState, now: number): number | null {
  const t = effectiveNow(state, now);
  const times = allPlants(state).map((x) => ripeAt(x.plant)).filter((r) => r > t);
  return times.length ? Math.min(...times) : null;
}

/** 지난 접속 이후 다 자란 식물 수 */
export function ripenedSince(state: SaveState, since: number, now: number): number {
  const t = effectiveNow(state, now);
  return allPlants(state).filter((x) => {
    const r = ripeAt(x.plant);
    return r > since && r <= t;
  }).length;
}
