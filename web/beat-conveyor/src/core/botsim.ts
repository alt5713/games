/**
 * 밸런스 측정용 봇 시뮬레이션 (순수 로직, 결정적).
 * 사람 플레이를 흉내 내는 3가지 프로필로 레벨을 여러 번 플레이해 클리어율·★ 분포·소요 시간을 잰다.
 *  - 판단: 일정 간격(반응 tick)마다 한 번 탭. 확률적으로 '아무 로봇이나' 고르는 실수를 한다.
 *  - 박자: 탭 오차 ~ 정규분포(편향, 표준편차) → core/beat 판정 → 정확도 → ★ 등급.
 * 이어하기·부스터는 쓰지 않는다 (순수 실력 기준 클리어율).
 */
import { judge, rating, RhythmTracker } from './beat';
import { GameEngine, type LaunchSource } from './engine';
import type { LevelData } from './level';
import { createRng } from './rng';
import { suggestLaunch } from './solver';

export interface BotProfile {
  id: 'novice' | 'casual' | 'skilled';
  /** 판단(탭) 간격(ms). 컨베이어가 빠른 레벨일수록 그 사이 더 많은 칸이 지나간다 */
  reactionMs: number;
  /** 최선 대신 아무 로봇이나 고르는 확률 */
  mistakeRate: number;
  /** 대기 슬롯 로봇을 깜빡하고 레인 로봇을 고르는 확률 (초보의 흔한 실수 → 슬롯이 쌓임) */
  slotBlindness: number;
  /** 사람이 로봇 한 대를 고르는 데 쓰는 생각 시간(초). 시간 추정에만 사용 */
  thinkSeconds: number;
  /** 박자 오차 평균/표준편차(ms) */
  timingBiasMs: number;
  timingSdMs: number;
}

export const BOT_PROFILES: BotProfile[] = [
  { id: 'novice', reactionMs: 700, mistakeRate: 0.3, slotBlindness: 0.6, thinkSeconds: 2.2, timingBiasMs: 40, timingSdMs: 120 },
  { id: 'casual', reactionMs: 450, mistakeRate: 0.15, slotBlindness: 0.3, thinkSeconds: 1.4, timingBiasMs: 20, timingSdMs: 85 },
  { id: 'skilled', reactionMs: 260, mistakeRate: 0.04, slotBlindness: 0.05, thinkSeconds: 0.8, timingBiasMs: 5, timingSdMs: 45 },
];

export interface BotRun {
  won: boolean;
  ticks: number;
  /** 플레이 시간(초) = max(tick × stepMs, 출발 수 × 생각 시간) */
  seconds: number;
  accuracy: number;
  stars: 0 | 1 | 2 | 3;
  launches: number;
}

function gaussian(rng: () => number): number {
  const u = Math.max(1e-9, rng());
  const v = rng();
  return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v);
}

/** 지금 탭할 수 있는 모든 출발 원천 (레인 맨 앞 + 차 있는 슬롯) */
function sources(e: GameEngine): LaunchSource[] {
  const out: LaunchSource[] = [];
  e.lanes.forEach((l, lane) => l[0] && out.push({ kind: 'lane', lane, depth: 0 }));
  e.slots.forEach((r, slot) => r && out.push({ kind: 'slot', slot }));
  return out;
}

export function playBot(level: LevelData, bot: BotProfile, seed: number, maxTicks = 60_000): BotRun {
  const rng = createRng(seed * 2654435761 + level.index * 97 + bot.reactionMs);
  const every = Math.max(1, Math.round(bot.reactionMs / level.stepMs));
  const e = new GameEngine(level);
  const rhythm = new RhythmTracker();
  let idle = 0;
  while (e.status === 'playing' && e.ticks < maxTicks) {
    if (e.ticks % every === 0 && e.canLaunch() === 'ok') {
      let from: LaunchSource | null = null;
      const best = suggestLaunch(e);
      if (rng() < bot.mistakeRate) {
        const all = sources(e);
        if (all.length) from = all[Math.floor(rng() * all.length)];
      } else if (best && best.from.kind === 'slot' && rng() < bot.slotBlindness) {
        // 슬롯을 깜빡: 쓸모가 있든 없든 레인 맨 앞 로봇 중 하나를 보낸다
        const lanes = sources(e).filter((x) => x.kind === 'lane');
        from = lanes.length ? lanes[Math.floor(rng() * lanes.length)] : best.from;
      } else if (best) from = best.from;
      else if (e.belt.length === 0) from = suggestLaunch(e, true)?.from ?? null;
      if (from && e.launch(from) === 'ok') rhythm.record(judge(bot.timingBiasMs + gaussian(rng) * bot.timingSdMs));
    }
    if (e.belt.length === 0 && e.canLaunch() === 'ok' && !suggestLaunch(e, true)) {
      if (++idle > every * 3) break;
    } else idle = 0;
    e.tick();
    e.drainEvents();
  }
  const won = e.status === 'won';
  return {
    won,
    ticks: e.ticks,
    seconds: Math.max((e.ticks * level.stepMs) / 1000, e.stats.launches * bot.thinkSeconds),
    accuracy: rhythm.accuracy,
    stars: won ? rating(rhythm.accuracy, 0) : 0,
    launches: e.stats.launches,
  };
}

export interface LevelBalance {
  level: number;
  id: string;
  bot: BotProfile['id'];
  runs: number;
  clearRate: number;
  /** 클리어한 판 중 ★2 이상 / ★3 비율 */
  star2Rate: number;
  star3Rate: number;
  avgStars: number;
  avgSeconds: number;
}

export function measureLevel(level: LevelData, bot: BotProfile, runs: number, seed0 = 1): LevelBalance {
  const rs = Array.from({ length: runs }, (_, i) => playBot(level, bot, seed0 + i));
  const wins = rs.filter((r) => r.won);
  const avg = (xs: number[]) => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : 0);
  return {
    level: level.index + 1,
    id: level.id,
    bot: bot.id,
    runs,
    clearRate: wins.length / runs,
    star2Rate: wins.length ? wins.filter((r) => r.stars >= 2).length / wins.length : 0,
    star3Rate: wins.length ? wins.filter((r) => r.stars === 3).length / wins.length : 0,
    avgStars: avg(wins.map((r) => r.stars)),
    avgSeconds: avg(rs.map((r) => r.seconds)),
  };
}

/** 레벨 사이 메뉴·결과 화면에 쓰는 시간(초) 가정 */
export const OVERHEAD_SECONDS = 8;

/**
 * 첫 10분 진행 곡선: 1레벨부터 순서대로, 실패하면 같은 레벨을 다시 한다.
 * 반환: 분(1..minutes)마다 그때까지 클리어한 레벨 수의 평균.
 */
export function firstMinutesCurve(levels: LevelData[], bot: BotProfile, players: number, minutes = 10): number[] {
  const out = new Array(minutes).fill(0);
  for (let p = 0; p < players; p++) {
    let t = 0;
    let lvl = 0;
    let attempt = 0;
    const clearedAt: number[] = [];
    while (t < minutes * 60 && lvl < levels.length) {
      const r = playBot(levels[lvl], bot, 1000 + p * 131 + attempt++);
      t += r.seconds + OVERHEAD_SECONDS;
      if (r.won && t <= minutes * 60) {
        clearedAt.push(t);
        lvl++;
      }
    }
    for (let m = 1; m <= minutes; m++) out[m - 1] += clearedAt.filter((c) => c <= m * 60).length;
  }
  return out.map((x) => x / players);
}
