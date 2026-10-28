/** 런 결과 → 별조각 보상 계산 (순수 함수) */
import type { World } from './world';
import { RUN_DURATION } from '../data/waves';
import { STAGES, type StageId } from '../data/stages';

export interface RunSummary {
  won: boolean;
  time: number;
  level: number;
  kills: number;
  bossesDefeated: number;
  /** 런 중 '별조각 주머니' 선택 보상 */
  bonusShards: number;
  stage: StageId;
  /** 이번 런에서 진화한 무기 수 */
  evolutions: number;
}

export interface RunReward {
  kills: number;
  time: number;
  bosses: number;
  clear: number;
  bonus: number;
  /** 메타 업그레이드 '팬레터'·스테이지 배율 반영 전 합계 */
  subtotal: number;
  total: number;
}

export const REWARD = {
  killsPerShard: 8,
  secondsPerShard: 10,
  perBoss: 40,
  clear: 60,
} as const;

export function summarize(w: World): RunSummary {
  return {
    won: w.state === 'won',
    time: Math.floor(Math.min(RUN_DURATION, w.time)),
    level: w.level,
    kills: w.kills,
    bossesDefeated: w.bossesDefeated,
    bonusShards: w.bonusShards,
    stage: w.stage.id,
    evolutions: w.evolutions,
  };
}

export function computeReward(s: RunSummary, goldMult: number): RunReward {
  const kills = Math.floor(Math.max(0, s.kills) / REWARD.killsPerShard);
  const time = Math.floor(Math.max(0, Math.min(300, s.time)) / REWARD.secondsPerShard);
  const bosses = Math.max(0, s.bossesDefeated) * REWARD.perBoss;
  const clear = s.won ? REWARD.clear : 0;
  const bonus = Math.max(0, s.bonusShards);
  const subtotal = kills + time + bosses + clear + bonus;
  const stageMult = STAGES[s.stage]?.rewardMult ?? 1;
  return { kills, time, bosses, clear, bonus, subtotal, total: Math.round(subtotal * Math.max(1, goldMult) * stageMult) };
}

/**
 * 결과 2배(보상형 광고): 이번 런 보상만큼 한 번 더. 런당 1회.
 * 이미 받았으면 0. state 를 갱신한다.
 */
export function doubleResult(state: { doubled: boolean }, reward: RunReward): number {
  if (state.doubled || reward.total <= 0) return 0;
  state.doubled = true;
  return reward.total;
}
