/**
 * 5분 런 스폰 일정. 구간마다 초당 스폰 수·최대 동시 수·종류 가중치를 정한다.
 * 목표: 3분대 이후 동시 200~300 마리.
 */
import type { EnemyKind } from './enemies';

export const RUN_DURATION = 300;

export interface WaveSegment {
  from: number;
  to: number;
  /** 초당 스폰 수 */
  rate: number;
  maxAlive: number;
  weights: Partial<Record<EnemyKind, number>>;
}

export const WAVES: WaveSegment[] = [
  { from: 0, to: 30, rate: 2.2, maxAlive: 40, weights: { drop: 1 } },
  { from: 30, to: 60, rate: 3.6, maxAlive: 70, weights: { drop: 3, wing: 2 } },
  { from: 60, to: 100, rate: 5, maxAlive: 110, weights: { drop: 3, wing: 3, wisp: 1 } },
  { from: 100, to: 150, rate: 6, maxAlive: 140, weights: { drop: 2, wing: 3, wisp: 2, hulk: 1 } },
  { from: 150, to: 200, rate: 7, maxAlive: 180, weights: { wing: 3, wisp: 3, hulk: 1.5 } },
  { from: 200, to: 240, rate: 9, maxAlive: 230, weights: { drop: 2, wing: 3, wisp: 3, hulk: 2, thick: 1 } },
  { from: 240, to: 300, rate: 11, maxAlive: 300, weights: { wing: 4, wisp: 3, hulk: 3, thick: 1.5 } },
];

/** 정해진 시각에 한꺼번에 둘러싸는 무리 */
export interface SwarmEvent {
  at: number;
  kind: EnemyKind;
  count: number;
}

export const SWARMS: SwarmEvent[] = [
  // 밸런스(폴리싱 P4): 첫 1분이 너무 쉬워(봇 체력 100% 유지) 50초에 작은 무리를 추가
  { at: 50, kind: 'drop', count: 18 },
  { at: 75, kind: 'wing', count: 24 },
  { at: 125, kind: 'drop', count: 36 },
  { at: 195, kind: 'wisp', count: 32 },
  { at: 255, kind: 'wing', count: 48 },
];

export interface BossEvent {
  at: number;
  kind: EnemyKind;
}

export const BOSS_EVENTS: BossEvent[] = [
  { at: 150, kind: 'crown' },
  { at: 270, kind: 'conductor' },
];

export function segmentAt(t: number): WaveSegment {
  for (const s of WAVES) if (t >= s.from && t < s.to) return s;
  return WAVES[WAVES.length - 1];
}

/** 시간에 따른 적 체력 배율 (보스 제외) */
export function hpScale(t: number): number {
  return 1 + t / 170 + 0.6 * (t / 300) ** 2;
}
