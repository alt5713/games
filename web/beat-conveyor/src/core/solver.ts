import type { Board } from './board';
import { pathCell, pathLength } from './conveyor';
import { GameEngine, type LaunchSource } from './engine';
import type { LevelData } from './level';
import { PALETTE } from './palette';

/** 색별 '사격 기회' 수: 어느 면의 어느 줄에서 처음 보이는 블록이 그 색인 경우의 수. */
export function shotOpportunities(engine: GameEngine): number[] {
  return shotOpportunitiesOnBoard(engine.board, engine.noFire);
}

/** 경로 한 바퀴 동안의 사격 기회. noFire(방음 터널) 칸은 제외. */
export function shotOpportunitiesOnBoard(b: Board, noFire: readonly boolean[] = []): number[] {
  const out = new Array(PALETTE.length).fill(0);
  const P = pathLength(b.width, b.height);
  for (let i = 0; i < P; i++) {
    if (noFire[i]) continue;
    const c = pathCell(i, b.width, b.height);
    const hit = b.firstInLine(c.side, c.line);
    if (hit) out[hit.color]++;
  }
  return out;
}

export interface Suggestion {
  from: LaunchSource;
  score: number;
}

/**
 * 탐욕 정책: 지금 출발시키면 가장 많이 쏠 것 같은 로봇을 고른다.
 * 힌트 표시, 자동 플레이(스모크 테스트), 레벨 생성기의 풀이 가능성 검증에 쓰인다.
 * 쓸모 있는 후보가 없으면 컨베이어가 비어 있을 때만 레인 앞 로봇을 꺼낸다.
 */
export function suggestLaunch(engine: GameEngine, force = false): Suggestion | null {
  if (engine.canLaunch() !== 'ok') return null;
  const opp = shotOpportunities(engine);
  for (const r of engine.belt) opp[r.c] -= r.ammo;

  const cands: Suggestion[] = [];
  engine.slots.forEach((r, slot) => {
    if (r) cands.push({ from: { kind: 'slot', slot }, score: Math.min(r.ammo, opp[r.c]) + 0.5 });
  });
  engine.lanes.forEach((lane, li) => {
    const r = lane[0];
    if (r) cands.push({ from: { kind: 'lane', lane: li, depth: 0 }, score: Math.min(r.ammo, opp[r.c]) });
  });
  if (!cands.length) return null;
  cands.sort((a, b) => b.score - a.score);
  const best = cands[0];
  if (best.score >= 1) return best;
  if (engine.belt.length > 0 && !force) return null;
  // 막혔을 때: 슬롯에 여유가 있으면 레인 앞 로봇(가장 탄이 적은 것)을 꺼내 다음 로봇을 드러낸다
  const lanes = cands.filter((c) => c.from.kind === 'lane');
  if (lanes.length && engine.slots.some((s) => s === null)) {
    const pick = lanes.sort((a, b) => laneAmmo(engine, a.from) - laneAmmo(engine, b.from))[0];
    return { ...pick, score: 0 };
  }
  return null;
}

function laneAmmo(engine: GameEngine, from: LaunchSource): number {
  return from.kind === 'lane' ? (engine.lanes[from.lane][0]?.ammo ?? 0) : 0;
}

export interface SolveResult {
  won: boolean;
  ticks: number;
  launches: number;
  maxSlotsUsed: number;
}

/** 탐욕 정책으로 끝까지 플레이해 본다. */
export function solve(level: LevelData, maxTicks = 200_000): SolveResult {
  const e = new GameEngine(level);
  let idle = 0;
  while (e.status === 'playing' && e.ticks < maxTicks) {
    const s = suggestLaunch(e);
    if (s) e.launch(s.from);
    if (e.belt.length === 0) {
      // 컨베이어가 비었는데 출발시킬 로봇이 없으면 막힌 것
      if (++idle > 2) break;
    } else idle = 0;
    e.tick();
    e.drainEvents();
  }
  return { won: e.status === 'won', ticks: e.ticks, launches: e.stats.launches, maxSlotsUsed: e.stats.maxSlotsUsed };
}
