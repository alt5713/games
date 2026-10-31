import type { SaveState, WeatherId } from './types';
import { addCount, WATER_PER_DAY } from './state';
import { DAY, dayKey, effectiveNow, MINUTE, offlineElapsed, rebaseClock } from './time';
import { ripenedSince } from './garden';
import { pick } from './rng';
import { seasonOf, seasonSeedPool } from './season';
import { weatherFor } from './weather';

export interface OpenSummary {
  awayMs: number;
  ripened: number;
  newDay: boolean;
  dailySeed: string | null;
  waterRefilled: boolean;
  weather: WeatherId;
  /** 김 서린 병을 닦는 연출을 보여 줄지 */
  misty: boolean;
}

/** 이만큼 떠나 있으면 병에 김이 서린다 */
export const MIST_AFTER = 20 * MINUTE;

/** 마지막 접속/지금 시각을 기록(시계 되돌리기 방어용 maxSeen 포함) */
export function touch(state: SaveState, now: number): void {
  rebaseClock(state, now);
  state.maxSeen = Math.max(state.maxSeen || 0, now);
  state.lastSeen = effectiveNow(state, now);
}

/** 날짜가 바뀌었으면 물뿌리개를 채우고 오늘의 씨앗을 준다 */
export function rollDay(state: SaveState, now: number): { newDay: boolean; dailySeed: string | null } {
  const t = effectiveNow(state, now);
  const today = dayKey(t);
  // 날짜는 앞으로만 넘어간다(시계를 하루 되돌려 '새 날'을 다시 받는 것 방지)
  if (today <= state.lastDay) {
    // 시계가 크게(이틀 넘게) 틀렸다가 고쳐진 경우: 선물 없이 오늘로 맞춰 '새 날'이 영영 안 오는 일을 막는다
    if (dayKey(t + 2 * DAY) < state.lastDay) state.lastDay = today;
    return { newDay: false, dailySeed: null };
  }
  state.lastDay = today;
  state.waterCharges = WATER_PER_DAY;
  let dailySeed: string | null = null;
  if (state.tutorial >= 3) {
    dailySeed = pick(state, seasonSeedPool(seasonOf(t)));
    addCount(state.seeds, dailySeed, 1);
  }
  return { newDay: true, dailySeed };
}

/** 게임을 열 때: 오프라인 경과 계산 → 밤사이 생긴 일 요약 */
export function openBottle(state: SaveState, now: number): OpenSummary {
  rebaseClock(state, now);
  const awayMs = offlineElapsed(state, now);
  const ripened = ripenedSince(state, state.lastSeen, now);
  const { newDay, dailySeed } = rollDay(state, now);
  touch(state, now);
  const t = effectiveNow(state, now);
  return {
    awayMs, ripened, newDay, dailySeed, waterRefilled: newDay, weather: weatherFor(t, seasonOf(t)),
    misty: state.tutorial === 0 || awayMs >= MIST_AFTER,
  };
}

/** 튜토리얼: 0 닦기 → 1 물 → 2 인사 → 3 거두기 → 4 건네기 → 5 방울의 집 칸 꾸미기 → 6 끝 */
export const TUT = { WIPE: 0, WATER: 1, GREET: 2, HARVEST: 3, GIVE: 4, HOME: 5, DONE: 6 } as const;

export function advanceTutorial(state: SaveState, from: number): boolean {
  if (state.tutorial === from) { state.tutorial = from + 1; return true; }
  return false;
}
