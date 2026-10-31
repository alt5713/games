import type { LayerId, SaveState } from './types';
import { LAYERS } from '../data/layers';
import { residentCount } from './state';

export interface LayerStatus { open: boolean; ready: boolean; needResidents: number; needHarvests: number; residents: number; harvests: number }

export function layerStatus(state: SaveState, id: LayerId): LayerStatus {
  const def = LAYERS.find((l) => l.id === id)!;
  const residents = residentCount(state);
  const harvests = state.stats.harvests;
  return {
    open: state.layers[id].open,
    ready: residents >= def.needResidents && harvests >= def.needHarvests,
    needResidents: def.needResidents, needHarvests: def.needHarvests, residents, harvests,
  };
}

/** 조건을 채운 층을 아래에서부터 차례로 연다(아래층이 닫혀 있으면 위층도 닫힘). 새로 열린 층 목록을 돌려준다. */
export function checkUnlocks(state: SaveState): LayerId[] {
  const opened: LayerId[] = [];
  for (let i = 0; i < LAYERS.length; i++) {
    const id = LAYERS[i].id;
    if (state.layers[id].open) continue;
    const below = i === 0 || state.layers[LAYERS[i - 1].id].open;
    if (below && layerStatus(state, id).ready) {
      state.layers[id].open = true;
      opened.push(id);
    } else break;
  }
  return opened;
}
