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
