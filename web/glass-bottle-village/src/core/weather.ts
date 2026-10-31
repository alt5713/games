import type { SeasonId, WeatherId } from './types';
import { hashString } from './rng';
import { dayKey } from './time';

/**
 * 병 속 날씨표: 서버·외부 요청 없이 날짜와 계절로 정해지는 로컬 표.
 * 같은 날이면 누구에게나 같은 날씨(공유 대화 거리), 계절마다 확률표가 다르다.
 */
export const WEATHER_TABLE: Record<SeasonId, [WeatherId, number][]> = {
  spring: [['clear', 40], ['cloudy', 20], ['rain', 25], ['fog', 5], ['rainbow', 10]],
  summer: [['clear', 45], ['cloudy', 15], ['rain', 30], ['rainbow', 10]],
  autumn: [['clear', 45], ['cloudy', 25], ['rain', 10], ['fog', 15], ['rainbow', 5]],
  winter: [['clear', 35], ['cloudy', 25], ['snow', 30], ['fog', 10]],
};

export function weatherFor(ts: number, season: SeasonId): WeatherId {
  const table = WEATHER_TABLE[season];
  const total = table.reduce((a, [, w]) => a + w, 0);
  let roll = hashString(`gbv-weather-${dayKey(ts)}`) % total;
  for (const [id, w] of table) {
    if (roll < w) return id;
    roll -= w;
  }
  return table[0][0];
}

export function isNight(ts: number): boolean {
  const h = new Date(ts).getHours();
  return h >= 19 || h < 6;
}

export const WEATHER_ICON: Record<WeatherId, string> = {
  clear: '☀️', cloudy: '⛅', rain: '🌧️', fog: '🌫️', snow: '❄️', rainbow: '🌈',
};
