import type { L10n, LayerDef, LayerId } from '../core/types';

/** 병 층(아래 → 위). 열림 조건은 예시 값. */
export const LAYERS: LayerDef[] = [
  { id: 'soil', name: { ko: '흙층', en: 'Soil Floor' }, needResidents: 0, needHarvests: 0 },
  { id: 'moss', name: { ko: '이끼 언덕', en: 'Moss Hill' }, needResidents: 1, needHarvests: 3 },
  { id: 'sky', name: { ko: '하늘정원', en: 'Sky Garden' }, needResidents: 4, needHarvests: 15 },
];
export const LAYER_IDS: LayerId[] = LAYERS.map((l) => l.id);
export const LAYER_BY_ID = Object.fromEntries(LAYERS.map((l) => [l.id, l])) as Record<LayerId, LayerDef>;
export const GRID_COLS = 4;
export const GRID_ROWS = 3;
export const CELLS_PER_LAYER = GRID_COLS * GRID_ROWS;

export const LAYER_HINTS: Record<LayerId, L10n> = {
  soil: { ko: '발밑이 포근한, 병 바닥 가까운 칸이 좋아요.', en: 'I like cozy spots near the bottom of the bottle.' },
  moss: { ko: '폭신한 초록 언덕, 병 한가운데쯤이 좋아요.', en: 'I like the soft green hill in the middle.' },
  sky: { ko: '마개 가까이, 빛이 잘 드는 높은 곳이 좋아요.', en: 'I like high places near the cork, full of light.' },
};
