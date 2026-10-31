import type { PlantedPlant, SaveState } from './types';
import { PLANT_BY_ID } from '../data/plants';

export const MINUTE = 60_000;
export const HOUR = 60 * MINUTE;
export const DAY = 24 * HOUR;

/** 두 시각 사이 경과. 시계를 되돌려 음수가 되면 0. */
export function elapsed(from: number, to: number): number {
  const d = to - from;
  return Number.isFinite(d) && d > 0 ? d : 0;
}

/** 오프라인 경과 시간(마지막 접속 → 지금). 음수는 0. */
export function offlineElapsed(state: Pick<SaveState, 'lastSeen'>, now: number): number {
  return elapsed(state.lastSeen, now);
}

/**
 * 게임 안에서 쓰는 '지금'. 기기 시계가 뒤로 가도 식물이 되돌아가지 않도록
 * 지금까지 본 가장 늦은 시각보다 작아지지 않는다.
 */
export function effectiveNow(state: Pick<SaveState, 'maxSeen'>, now: number): number {
  return Math.max(now, state.maxSeen || 0);
}

/** 이만큼 넘게 시계가 뒤로 가면 저장된 시각을 함께 옮긴다(작은 오차는 effectiveNow가 흡수) */
export const REBASE_AFTER = 5 * MINUTE;

/**
 * 시계 되돌리기 보정. 기기 시계를 앞으로 돌렸다가 되돌리면 maxSeen이 미래에 묶여
 * 식물·손님 시간이 멈춰 버린다. 그래서 시계가 크게 뒤로 가면 저장된 모든 시각을 같은 만큼 앞당겨
 * '자란 정도'는 그대로 두고 그 뒤부터는 다시 실제 시간대로 흐르게 한다. 옮긴 양(ms, 0 이상)을 돌려준다.
 */
export function rebaseClock(state: SaveState, now: number): number {
  const back = (state.maxSeen || 0) - now;
  if (!Number.isFinite(back) || back <= REBASE_AFTER) return 0;
  const shift = (v: number) => (Number.isFinite(v) && v > 0 ? v - back : v);
  state.maxSeen = now;
  state.lastSeen = Math.min(shift(state.lastSeen), now);
  state.createdAt = shift(state.createdAt);
  state.nextGuestAt = shift(state.nextGuestAt);
  if (state.guest) state.guest.arrivedAt = shift(state.guest.arrivedAt);
  for (const L of Object.values(state.layers)) for (const c of L.cells) if (c.plant) c.plant.plantedAt = shift(c.plant.plantedAt);
  for (const n of Object.values(state.neighbors)) if (n.movedInAt) n.movedInAt = shift(n.movedInAt);
  return back;
}

export function growMs(plantId: string): number {
  const def = PLANT_BY_ID[plantId];
  return (def ? def.growHours : 3) * HOUR;
}

/** 0~1. 1이 되면 '다 자람'에서 영원히 기다린다(시들지 않음). */
export function growthProgress(p: PlantedPlant, now: number): number {
  return Math.min(1, elapsed(p.plantedAt, now) / growMs(p.id));
}

/** 0 씨앗 · 1 새싹 · 2 봉오리 · 3 다 자람 */
export function growthStage(p: PlantedPlant, now: number): 0 | 1 | 2 | 3 {
  const g = growthProgress(p, now);
  if (g >= 1) return 3;
  if (g >= 0.6) return 2;
  if (g >= 0.25) return 1;
  return 0;
}

export function isRipe(p: PlantedPlant, now: number): boolean {
  return growthProgress(p, now) >= 1;
}

export function remainingMs(p: PlantedPlant, now: number): number {
  return Math.max(0, p.plantedAt + growMs(p.id) - now);
}

export function ripeAt(p: PlantedPlant): number {
  return p.plantedAt + growMs(p.id);
}

/** 기기 현지 날짜 키 YYYY-MM-DD */
export function dayKey(ts: number): string {
  const d = new Date(ts);
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${d.getFullYear()}-${m}-${day}`;
}

export function formatDuration(ms: number, lang: 'ko' | 'en'): string {
  const totalMin = Math.ceil(ms / MINUTE);
  const h = Math.floor(totalMin / 60);
  const m = totalMin % 60;
  if (lang === 'en') return h > 0 ? `${h}h ${m}m` : `${m}m`;
  return h > 0 ? `${h}시간 ${m}분` : `${m}분`;
}

export function formatClock(ts: number, lang: 'ko' | 'en'): string {
  const d = new Date(ts);
  return d.toLocaleTimeString(lang === 'ko' ? 'ko-KR' : 'en-US', { hour: 'numeric', minute: '2-digit' });
}
