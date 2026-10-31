import type { SeasonId } from './types';
import { PLANTS } from '../data/plants';

/** 현실 계절(북반구·한국 기준): 3~5 봄, 6~8 여름, 9~11 가을, 12~2 겨울 */
export function seasonOf(ts: number): SeasonId {
  const m = new Date(ts).getMonth() + 1;
  if (m >= 3 && m <= 5) return 'spring';
  if (m >= 6 && m <= 8) return 'summer';
  if (m >= 9 && m <= 11) return 'autumn';
  return 'winter';
}

/** 이 계절에 씨앗 선물로 나올 수 있는 식물(사계절 + 계절 한정) */
export function seasonSeedPool(season: SeasonId): string[] {
  return PLANTS.filter((p) => p.seasons.length === 0 || p.seasons.includes(season)).map((p) => p.id);
}

export function seasonOnlyPlants(season: SeasonId): string[] {
  return PLANTS.filter((p) => p.seasons.includes(season)).map((p) => p.id);
}

export const SEASON_TINT: Record<SeasonId, { glass: string; glass2: string; sky: string; sky2: string; accent: string }> = {
  spring: { glass: '#fbe3ec', glass2: '#e3f3ea', sky: '#fdeef3', sky2: '#e8f4fb', accent: '#f3a6bf' },
  summer: { glass: '#dff5ec', glass2: '#e0f0fb', sky: '#e7f8f6', sky2: '#fff8dc', accent: '#6cc4a4' },
  autumn: { glass: '#fbe9d6', glass2: '#f5e3c8', sky: '#fff1e2', sky2: '#f7e3ef', accent: '#e59a64' },
  winter: { glass: '#e5eefb', glass2: '#f1f0fb', sky: '#eef3fb', sky2: '#f7f4fb', accent: '#8fb3e0' },
};
