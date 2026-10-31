import type { HintKey, LayerId, SaveState, Taste, WeatherId } from './types';
import { NEIGHBORS, NEIGHBOR_BY_ID } from '../data/neighbors';
import { PLANT_BY_ID } from '../data/plants';
import { ITEM_BY_ID } from '../data/items';
import { addCount } from './state';
import { dayKey, effectiveNow, HOUR } from './time';
import type { Fail, Ok } from './garden';
import { allPlants } from './garden';

/** 이사 뒤 다음 손님이 오기까지(예시 값) */
export const GUEST_GAP = 36 * HOUR;
export const MAX_INTIMACY = 10;
export const GIFT_AT = [3, 6, 9];
const HINT_ORDER: HintKey[] = ['layer', 'plant', 'decor'];

/** 집 칸 조합 판정: 층이 열려 있고, 그 층에 취향 태그 식물(자라는 중 포함)과 장식이 있는가 */
export function judgeTaste(state: SaveState, taste: Taste): Record<HintKey, boolean> {
  const L = state.layers[taste.layer];
  const cells = L.open ? L.cells : [];
  return {
    layer: L.open,
    plant: cells.some((c) => c.plant && PLANT_BY_ID[c.plant.id]?.tag === taste.plantTag),
    decor: cells.some((c) => c.item && ITEM_BY_ID[c.item.id]?.tag === taste.decorTag),
  };
}

export function tasteSatisfied(state: SaveState, taste: Taste): boolean {
  const j = judgeTaste(state, taste);
  return j.layer && j.plant && j.decor;
}

/** 다음 손님 고르기: 아직 안 이사 온 이웃 중 살 층이 열린 이웃, 오늘 날씨를 좋아하는 이웃 먼저 */
export function pickNextGuest(state: SaveState, weather: WeatherId): string | null {
  const eligible = NEIGHBORS.filter((n) => state.neighbors[n.id]?.status !== 'resident' && state.layers[n.taste.layer].open);
  if (!eligible.length) return null;
  const head = eligible.slice(0, 3);
  return (head.find((n) => n.weather.includes(weather)) ?? eligible[0]).id;
}

function hasWanted(state: SaveState, plantId: string): boolean {
  return (state.produce[plantId] ?? 0) > 0 || (state.seeds[plantId] ?? 0) > 0 || allPlants(state).some((x) => x.plant.id === plantId);
}

/** 손님 도착 확인. 원하는 식물을 구할 길이 없으면 손님이 씨앗을 하나 준다(막힘 없음). */
export function maybeArriveGuest(state: SaveState, now: number, weather: WeatherId): { id: string; seedGift: string | null } | null {
  if (state.tutorial < 2 || state.guest) return null;
  const t = effectiveNow(state, now);
  if (t < state.nextGuestAt) return null;
  const id = pickNextGuest(state, weather);
  if (!id) return null;
  state.guest = { id, arrivedAt: t, gifted: false };
  state.neighbors[id].status = 'met';
  const want = NEIGHBOR_BY_ID[id].wantPlant;
  let seedGift: string | null = null;
  if (!hasWanted(state, want)) {
    addCount(state.seeds, want, 1);
    seedGift = want;
  }
  return { id, seedGift };
}

/** 원하는 식물 건네기 */
export function giveToGuest(state: SaveState): Ok | Fail {
  const g = state.guest;
  if (!g) return { ok: false, reason: 'noGuest' };
  if (g.gifted) return { ok: false, reason: 'already' };
  const want = NEIGHBOR_BY_ID[g.id].wantPlant;
  if ((state.produce[want] ?? 0) <= 0) return { ok: false, reason: 'noProduce' };
  addCount(state.produce, want, -1);
  g.gifted = true;
  return { ok: true };
}

export type MoveInResult = { ok: true; movedIn: true; id: string } | { ok: true; movedIn: false; id: string; hint: HintKey; seedGift: string | null } | Fail;

/** 이 태그의 식물을 구할 길(심은 것·씨앗)이 있는가 */
export function hasPlantTagPath(state: SaveState, tag: string): boolean {
  return allPlants(state).some((x) => PLANT_BY_ID[x.plant.id]?.tag === tag) || Object.keys(state.seeds).some((id) => (state.seeds[id] ?? 0) > 0 && PLANT_BY_ID[id]?.tag === tag);
}

/** 이사 확인: 맞으면 이사 확정·도감 등록, 안 맞으면 아직 모르는 조건 하나를 힌트로 */
export function tryMoveIn(state: SaveState, now: number): MoveInResult {
  const g = state.guest;
  if (!g) return { ok: false, reason: 'noGuest' };
  if (!g.gifted) return { ok: false, reason: 'notGifted' };
  const def = NEIGHBOR_BY_ID[g.id];
  const j = judgeTaste(state, def.taste);
  const ns = state.neighbors[g.id];
  if (j.layer && j.plant && j.decor) {
    const t = effectiveNow(state, now);
    ns.status = 'resident';
    ns.movedInAt = t;
    ns.hints = [...HINT_ORDER];
    ns.intimacy = Math.max(ns.intimacy, 1);
    state.guest = null;
    state.nextGuestAt = t + GUEST_GAP;
    state.stats.moveIns++;
    return { ok: true, movedIn: true, id: g.id };
  }
  const miss = HINT_ORDER.find((k) => !j[k])!;
  if (!ns.hints.includes(miss)) ns.hints.push(miss);
  // 막힘 방지: 좋아하는 식물 종류를 심을 씨앗이 하나도 없으면 손님이 씨앗을 건넨다
  let seedGift: string | null = null;
  if (!j.plant && !hasPlantTagPath(state, def.taste.plantTag)) {
    addCount(state.seeds, def.wantPlant, 1);
    seedGift = def.wantPlant;
  }
  return { ok: true, movedIn: false, id: g.id, hint: miss, seedGift };
}

export function homeLayerOf(id: string): LayerId {
  return NEIGHBOR_BY_ID[id].taste.layer;
}

function addIntimacy(state: SaveState, id: string, n: number): string | null {
  const ns = state.neighbors[id];
  const before = ns.intimacy;
  ns.intimacy = Math.min(MAX_INTIMACY, before + n);
  const crossed = GIFT_AT.find((g) => before < g && ns.intimacy >= g);
  if (crossed === undefined) return null;
  const plant = NEIGHBOR_BY_ID[id].wantPlant;
  addCount(state.seeds, plant, 2);
  return plant;
}

/** 이웃과 대화: 하루 한 번 친밀도 +1. 3·6·9에 씨앗 선물 */
export function chatWith(state: SaveState, id: string, now: number): { line: number; gained: boolean; gift: string | null } | null {
  const ns = state.neighbors[id];
  if (!ns || ns.status !== 'resident') return null;
  const t = effectiveNow(state, now);
  const today = dayKey(t);
  const def = NEIGHBOR_BY_ID[id];
  const line = Math.floor(t / 60000) % def.lines.length;
  if (ns.lastChatDay && ns.lastChatDay > today) ns.lastChatDay = today; // 시계를 되돌린 경우
  if (ns.lastChatDay === today) return { line, gained: false, gift: null };
  ns.lastChatDay = today;
  return { line, gained: true, gift: addIntimacy(state, id, 1) };
}

/** 이웃에게 좋아하는 식물 주기: 친밀도 +2 */
export function feedResident(state: SaveState, id: string): Ok<{ gift: string | null }> | Fail {
  const ns = state.neighbors[id];
  if (!ns || ns.status !== 'resident') return { ok: false, reason: 'notResident' };
  const want = NEIGHBOR_BY_ID[id].wantPlant;
  if ((state.produce[want] ?? 0) <= 0) return { ok: false, reason: 'noProduce' };
  if (ns.intimacy >= MAX_INTIMACY) return { ok: false, reason: 'max' };
  addCount(state.produce, want, -1);
  return { ok: true, gift: addIntimacy(state, id, 2) };
}
