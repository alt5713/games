import type { SaveState } from './types';

/** mulberry32: 저장된 상태값으로 결정적인 난수(테스트 재현 가능) */
export function nextRandom(state: Pick<SaveState, 'rng'>): number {
  let t = (state.rng = (state.rng + 0x6d2b79f5) | 0);
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}

export function pick<T>(state: Pick<SaveState, 'rng'>, arr: readonly T[]): T {
  return arr[Math.floor(nextRandom(state) * arr.length) % arr.length];
}

/** 문자열 → 32비트 해시 (날씨표·체크섬용) */
export function hashString(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}
