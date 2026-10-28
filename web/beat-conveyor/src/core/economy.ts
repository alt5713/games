/** 재화(별)·부스터·일일 보상·광고 노출 정책. 모두 순수 함수 (가격/수치는 예시 데이터). */
import type { BoosterKind } from './engine';
import type { SaveData } from './save';

export const BOOSTERS: BoosterKind[] = ['extraSlot', 'remix', 'scout'];
export const BOOSTER_PRICE_STARS = 30;
export const CONTINUE_PRICE_STARS = 40;
/** 전면 광고: 최소 이 판수마다 한 번 이하 */
export const INTERSTITIAL_EVERY = 3;
/** 이 레벨(0-based) 이전에는 전면 광고 없음 */
export const INTERSTITIAL_FROM_LEVEL = 3;

export interface DailyReward {
  stars: number;
  boosters?: number;
}

export const DAILY_REWARDS: DailyReward[] = [{ stars: 10 }, { stars: 15 }, { stars: 20 }, { stars: 25 }, { stars: 30 }, { stars: 40 }, { stars: 50, boosters: 1 }];

export interface ClearResult {
  stars: number;
  perfectBonus: number;
  /** 최고 등급(★)을 새로 올렸을 때 보너스 */
  ratingBonus: number;
  firstClear: boolean;
  perfect: boolean;
  rating: number;
  newBest: boolean;
}

/** 등급 ★ 하나를 처음 올릴 때마다 주는 별 */
export const RATING_STAR_BONUS = 3;

/**
 * 레벨 클리어 보상 계산 + save 반영.
 * perfect = 부스터·이어하기 없이 클리어, rating = 박자 정확도 등급 ★1~3 (core/beat.ts).
 */
export function applyClear(save: SaveData, levelIndex: number, levelCount: number, perfect: boolean, rating = 1): ClearResult {
  const firstClear = !save.cleared.includes(levelIndex);
  const base = firstClear ? 10 + Math.floor(levelIndex / 10) * 5 : 2;
  const perfectBonus = perfect && !save.perfect.includes(levelIndex) ? 5 : 0;
  const r = Math.max(1, Math.min(3, Math.floor(rating)));
  const prevBest = save.best[levelIndex] ?? 0;
  // ★1 은 클리어 자체 보상에 포함, ★2·★3 을 처음 달성할 때만 보너스
  const ratingBonus = Math.max(0, r - Math.max(1, prevBest)) * RATING_STAR_BONUS;
  save.stars += base + perfectBonus + ratingBonus;
  if (firstClear) save.cleared = [...save.cleared, levelIndex].sort((a, b) => a - b);
  save.best = { ...save.best, [levelIndex]: Math.max(prevBest, r) };
  if (perfect && !save.perfect.includes(levelIndex)) save.perfect = [...save.perfect, levelIndex].sort((a, b) => a - b);
  save.unlocked = Math.min(levelCount - 1, Math.max(save.unlocked, levelIndex + 1));
  save.stats.wins++;
  save.ads.clearsSinceInterstitial++;
  return { stars: base, perfectBonus, ratingBonus, firstClear, perfect, rating: r, newBest: r > prevBest };
}

export function buyBooster(save: SaveData, kind: BoosterKind): boolean {
  if (save.stars < BOOSTER_PRICE_STARS) return false;
  save.stars -= BOOSTER_PRICE_STARS;
  save.boosters[kind]++;
  return true;
}

export function consumeBooster(save: SaveData, kind: BoosterKind): boolean {
  if (save.boosters[kind] <= 0) return false;
  save.boosters[kind]--;
  return true;
}

export function payContinue(save: SaveData): boolean {
  if (save.stars < CONTINUE_PRICE_STARS) return false;
  save.stars -= CONTINUE_PRICE_STARS;
  return true;
}

/** 클리어 직후 전면 광고를 보여줄지. 보여주면 caller 가 markInterstitialShown 호출. */
export function shouldShowInterstitial(save: SaveData, clearedLevelIndex: number): boolean {
  if (save.ads.removed) return false;
  if (clearedLevelIndex < INTERSTITIAL_FROM_LEVEL - 1) return false;
  return save.ads.clearsSinceInterstitial >= INTERSTITIAL_EVERY;
}

export function markInterstitialShown(save: SaveData): void {
  save.ads.clearsSinceInterstitial = 0;
}

// ---- 일일 보상 ----

export function localDateString(d: Date): string {
  const p = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}

function dayNumber(date: string): number {
  const [y, m, d] = date.split('-').map(Number);
  return Math.round(Date.UTC(y, m - 1, d) / 86_400_000);
}

export interface DailyState {
  canClaim: boolean;
  /** 오늘 받을(받은) 보상의 일차 1..7 */
  day: number;
  streakBroken: boolean;
}

export function dailyState(save: SaveData, today: string): DailyState {
  const last = save.daily.lastClaim;
  if (last === today) return { canClaim: false, day: save.daily.streak, streakBroken: false };
  // 기기 시계를 과거로 돌린 경우: 다시 받을 수 없음
  if (last !== null && dayNumber(today) < dayNumber(last)) return { canClaim: false, day: save.daily.streak, streakBroken: false };
  const consecutive = last !== null && dayNumber(today) - dayNumber(last) === 1;
  const day = consecutive ? (save.daily.streak % 7) + 1 : 1;
  return { canClaim: true, day, streakBroken: last !== null && !consecutive };
}

export function claimDaily(save: SaveData, today: string): DailyReward | null {
  const st = dailyState(save, today);
  if (!st.canClaim) return null;
  const reward = DAILY_REWARDS[st.day - 1];
  save.stars += reward.stars;
  if (reward.boosters) for (const k of BOOSTERS) save.boosters[k] += reward.boosters;
  save.daily = { lastClaim: today, streak: st.day };
  return reward;
}
