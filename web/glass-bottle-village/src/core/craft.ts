import type { ItemDef, LayerId, MaterialId, SaveState } from './types';
import { ITEMS, ITEM_BY_ID } from '../data/items';
import { addCount, getCell } from './state';
import type { Fail, Ok } from './garden';

/** 이 층이 열려 있어야 그 층 레시피를 만들 수 있다 */
export function recipeUnlocked(state: SaveState, def: ItemDef): boolean {
  return state.layers[def.layer].open;
}

export function missingMaterials(state: SaveState, def: ItemDef): Partial<Record<MaterialId, number>> {
  const miss: Partial<Record<MaterialId, number>> = {};
  for (const [k, v] of Object.entries(def.cost) as [MaterialId, number][]) {
    const have = state.materials[k] ?? 0;
    if (have < v) miss[k] = v - have;
  }
  return miss;
}

export function canCraft(state: SaveState, itemId: string): boolean {
  const def = ITEM_BY_ID[itemId];
  return !!def && recipeUnlocked(state, def) && Object.keys(missingMaterials(state, def)).length === 0;
}

export function craftItem(state: SaveState, itemId: string): Ok | Fail {
  const def = ITEM_BY_ID[itemId];
  if (!def) return { ok: false, reason: 'unknownItem' };
  if (!recipeUnlocked(state, def)) return { ok: false, reason: 'locked' };
  if (Object.keys(missingMaterials(state, def)).length) return { ok: false, reason: 'notEnough' };
  for (const [k, v] of Object.entries(def.cost) as [MaterialId, number][]) state.materials[k] -= v;
  addCount(state.items, itemId, 1);
  state.stats.crafts++;
  return { ok: true };
}

export function availableRecipes(state: SaveState): ItemDef[] {
  return ITEMS.filter((d) => recipeUnlocked(state, d));
}

export function placeItem(state: SaveState, itemId: string, layer: LayerId, idx: number): Ok | Fail {
  if (!state.layers[layer]?.open) return { ok: false, reason: 'layerLocked' };
  const cell = getCell(state, layer, idx);
  if (!cell) return { ok: false, reason: 'noCell' };
  if (cell.item || cell.plant) return { ok: false, reason: 'occupied' };
  if ((state.items[itemId] ?? 0) <= 0) return { ok: false, reason: 'noItem' };
  addCount(state.items, itemId, -1);
  cell.item = { id: itemId, rot: 0 };
  return { ok: true };
}

export function moveItem(state: SaveState, from: { layer: LayerId; idx: number }, to: { layer: LayerId; idx: number }): Ok | Fail {
  const a = getCell(state, from.layer, from.idx);
  const b = getCell(state, to.layer, to.idx);
  if (!a?.item) return { ok: false, reason: 'noItem' };
  if (!b || !state.layers[to.layer].open) return { ok: false, reason: 'layerLocked' };
  if (a === b) return { ok: true };
  if (b.item || b.plant) return { ok: false, reason: 'occupied' };
  b.item = a.item;
  delete a.item;
  return { ok: true };
}

export function pickUpItem(state: SaveState, layer: LayerId, idx: number): Ok | Fail {
  const cell = getCell(state, layer, idx);
  if (!cell?.item) return { ok: false, reason: 'noItem' };
  addCount(state.items, cell.item.id, 1);
  delete cell.item;
  return { ok: true };
}

/** 두 번 탭: 방향 4가지를 돌아가며 */
export function rotateItem(state: SaveState, layer: LayerId, idx: number): Ok<{ rot: number }> | Fail {
  const cell = getCell(state, layer, idx);
  if (!cell?.item) return { ok: false, reason: 'noItem' };
  cell.item.rot = ((cell.item.rot + 1) % 4) as 0 | 1 | 2 | 3;
  return { ok: true, rot: cell.item.rot };
}
