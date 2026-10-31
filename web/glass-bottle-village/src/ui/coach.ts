import type { LayerId, SaveState } from '../core/types';
import { TUT } from '../core/daily';
import { PLANT_BY_ID, PLANTS } from '../data/plants';
import { ITEM_BY_ID, ITEMS } from '../data/items';
import { NEIGHBOR_BY_ID } from '../data/neighbors';
import { isRipe } from '../core/time';
import { canCraft } from '../core/craft';
import type { StrKey } from '../i18n';

/** 코치(손가락 안내)가 읽는 화면 상태 */
export interface CoachView {
  state: SaveState;
  now: number;
  mode: 'view' | 'water' | 'plant' | 'decor';
  layer: LayerId;
  selSeed: string | null;
  selItem: string | null;
  decorTab: 'inv' | 'craft';
  fog: boolean;
  /** 열린 창이 있으면 그 안의 버튼 data-act 목록 */
  modalActs: string[] | null;
}

/** 손가락이 가리킬 대상(CSS 선택자)과 안내 글 키. sel=null 이면 손가락 숨김 */
export interface CoachStep { sel: string | null; text: StrKey | null; step: number; rub?: boolean }

export const TUT_STEPS = 6;

const layerSel = (want: LayerId, cur: LayerId): string | null => {
  const order: LayerId[] = ['soil', 'moss', 'sky'];
  const d = order.indexOf(want) - order.indexOf(cur);
  return d === 0 ? null : d > 0 ? '[data-act=layer-up]' : '[data-act=layer-down]';
};

/** 가운데 줄 → 아래 줄 → 위 줄 순서(작은 화면에서 위 줄은 안내 띠·손님 말풍선에 가려질 수 있음) */
const PREF = [4, 5, 6, 7, 8, 9, 10, 11, 0, 1, 2, 3];
function firstEmpty(state: SaveState, layer: LayerId): number {
  const cells = state.layers[layer].cells;
  return PREF.find((i) => cells[i] && !cells[i].plant && !cells[i].item) ?? -1;
}

/**
 * 튜토리얼 단계별로 '지금 누를 곳' 하나를 고른다. 화면과 분리된 순수 함수라 단위 테스트로
 * 모든 단계가 막힘 없이 다음 단계로 이어지는지 확인할 수 있다.
 */
export function coachStep(v: CoachView): CoachStep {
  const s = v.state;
  const T = s.tutorial;
  const none = (text: StrKey | null = null): CoachStep => ({ sel: null, text, step: T });
  if (T >= TUT.DONE) return none();
  if (v.fog) return { sel: 'canvas.fog', text: 'tutWipe', step: TUT.WIPE, rub: true };
  if (v.modalActs) {
    if (v.modalActs.includes('give')) return { sel: '.modal [data-act=give]', text: 'tutGive', step: T };
    if (v.modalActs.includes('close-modal')) return { sel: '.modal .actions [data-act=close-modal], .modal [data-act=close-modal]', text: null, step: T };
    return none();
  }
  const guest = s.guest;
  switch (T) {
    case TUT.WIPE:
      return none();
    case TUT.WATER: {
      if (v.mode !== 'water') return { sel: '[data-act=mode-water]', text: 'tutWater', step: T };
      const L = layerSel('soil', v.layer);
      if (L) return { sel: L, text: 'tutWaterSoil', step: T };
      return { sel: '[data-cell="soil:0"] .cell-hit', text: 'tutWaterSoil', step: T };
    }
    case TUT.GREET:
      return guest ? { sel: '.bubble', text: 'tutGreet', step: T } : none();
    case TUT.HARVEST: {
      for (const layer of ['soil', 'moss', 'sky'] as LayerId[]) {
        if (!s.layers[layer].open) continue;
        const idx = s.layers[layer].cells.findIndex((c) => c.plant && isRipe(c.plant, v.now));
        if (idx < 0) continue;
        if (v.mode === 'decor') return { sel: '[data-act=mode-decor]', text: 'tutHarvest', step: T };
        const L = layerSel(layer, v.layer);
        return { sel: L ?? `[data-cell="${layer}:${idx}"] .cell-hit`, text: 'tutHarvest', step: T };
      }
      return none('tutHarvest');
    }
    case TUT.GIVE:
      return guest ? { sel: '.bubble', text: 'tutGive', step: T } : none();
    case TUT.HOME: {
      if (!guest) return none();
      const taste = NEIGHBOR_BY_ID[guest.id].taste;
      if (!guest.gifted) return { sel: '.bubble', text: 'tutGive', step: T };
      const cells = s.layers[taste.layer].cells;
      const needPlant = !cells.some((c) => c.plant && PLANT_BY_ID[c.plant.id]?.tag === taste.plantTag);
      const needDecor = !cells.some((c) => c.item && ITEM_BY_ID[c.item.id]?.tag === taste.decorTag);
      const L = layerSel(taste.layer, v.layer);
      if (needPlant) {
        const seed = PLANTS.find((p) => p.tag === taste.plantTag && (s.seeds[p.id] ?? 0) > 0);
        if (!seed) return none('tutHomePlant');
        if (v.mode !== 'plant') return { sel: '[data-act=mode-plant]', text: 'tutHomePlant', step: T };
        if (v.selSeed !== seed.id) return { sel: `[data-seed="${seed.id}"]`, text: 'tutHomePlant', step: T };
        if (L) return { sel: L, text: 'tutHomePlant', step: T };
        const e = firstEmpty(s, taste.layer);
        return e < 0 ? none('tutHomePlant') : { sel: `[data-cell="${taste.layer}:${e}"] .cell-hit`, text: 'tutHomePlant', step: T };
      }
      if (needDecor) {
        if (v.mode !== 'decor') return { sel: '[data-act=mode-decor]', text: 'tutHomeDecor', step: T };
        const owned = Object.keys(s.items).find((id) => (s.items[id] ?? 0) > 0 && ITEM_BY_ID[id]?.tag === taste.decorTag);
        if (owned) {
          if (v.decorTab !== 'inv') return { sel: '[data-act=dtab-inv]', text: 'tutHomeDecor', step: T };
          if (v.selItem !== owned) return { sel: `[data-item="${owned}"]`, text: 'tutHomeDecor', step: T };
          if (L) return { sel: L, text: 'tutHomeDecor', step: T };
          const e = firstEmpty(s, taste.layer);
          return e < 0 ? none('tutHomeDecor') : { sel: `[data-cell="${taste.layer}:${e}"] .cell-hit`, text: 'tutHomeDecor', step: T };
        }
        const recipe = ITEMS.find((d) => d.tag === taste.decorTag && canCraft(s, d.id));
        if (!recipe) return none('tutHomeDecor');
        if (v.decorTab !== 'craft') return { sel: '[data-act=dtab-craft]', text: 'tutHomeCraft', step: T };
        return { sel: `[data-act="craft:${recipe.id}"]`, text: 'tutHomeCraft', step: T };
      }
      return { sel: '.bubble', text: 'tutGive', step: T };
    }
  }
  return none();
}
