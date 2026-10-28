/**
 * 픽셀아트 그리드 → 플레이 가능한 레벨 자동 생성.
 *
 * 1) '이상적인 플레이'를 시뮬레이션: 컨베이어에 자리가 날 때마다 지금 가장 많이 쏠 수 있는 색의
 *    가상 로봇(탄수 = chunk)을 올리고, 실제로 쏜 수만큼을 그 로봇의 탄수로 확정한다.
 *    → 색별 탄수 합 == 블록 수 가 자동으로 맞는다.
 * 2) 탄 1~2발짜리 꼬마 로봇은 같은 색 로봇에 합친다.
 * 3) 출발 순서를 레인에 라운드로빈으로 배치하고, 난이도(noise)만큼 순서를 섞는다.
 * 4) 탐욕 솔버로 풀리는지 검증, 안 풀리면 섞기를 줄여 다시 만든다.
 */
import { Board } from './board';
import { noFireMask, pathCell, pathLength, type Tunnel } from './conveyor';
import { LEVEL_SCHEMA_VERSION, type LevelData, type LocalizedText, type RobotSpec } from './level';
import { PALETTE } from './palette';
import { createRng, randInt } from './rng';
import { shotOpportunitiesOnBoard, solve } from './solver';

export interface GenParams {
  id: string;
  index: number;
  name: LocalizedText;
  art: string;
  grid: string[];
  lanes: number;
  beltCapacity: number;
  slots: number;
  chunk: [number, number];
  /** 0..1, 출발 순서를 섞는 정도 */
  noise: number;
  stepMs: number;
  difficulty: number;
  seed: number;
  /** 월드 2 장치 */
  amps?: number[];
  tunnels?: Tunnel[];
  track?: string;
}

interface SimRobot {
  seq: number;
  c: number;
  budget: number;
  shots: number;
  pos: number;
}

/** 이상적인 출발 순서(색, 탄수) 목록을 만든다. */
export function idealSequence(
  grid: string[],
  beltCapacity: number,
  chunk: [number, number],
  rng: () => number,
  devices: { amps?: number[]; tunnels?: Tunnel[] } = {},
): RobotSpec[] {
  const board = Board.fromGrid(grid, devices.amps ?? []);
  const { width: w, height: h } = board;
  const P = pathLength(w, h);
  const noFire = noFireMask(P, devices.tunnels ?? []);
  const budget = board.colorCounts();
  const seq: RobotSpec[] = [];
  const belt: SimRobot[] = [];
  let guard = 0;

  const finish = (r: SimRobot) => {
    seq[r.seq].a = r.shots;
    budget[r.c] -= r.shots;
  };

  while (board.remaining > 0) {
    if (++guard > 1_000_000) throw new Error('idealSequence did not converge');
    // 출발
    if (belt.length < beltCapacity && !belt.some((r) => r.pos === 0)) {
      const opp = shotOpportunitiesOnBoard(board, noFire);
      const reserved = new Array(PALETTE.length).fill(0);
      for (const r of belt) {
        opp[r.c] -= r.budget - r.shots;
        reserved[r.c] += r.budget;
      }
      let best = -1;
      for (let c = 0; c < PALETTE.length; c++) {
        if (budget[c] - reserved[c] <= 0) continue;
        if (best < 0 || opp[c] > opp[best]) best = c;
      }
      if (best >= 0 && (opp[best] > 0 || belt.length === 0)) {
        const amount = Math.min(randInt(rng, chunk[0], chunk[1]), budget[best] - reserved[best]);
        seq.push({ c: best, a: 0 });
        belt.push({ seq: seq.length - 1, c: best, budget: amount, shots: 0, pos: 0 });
      }
    }
    // 사격
    for (const r of belt) {
      if (r.shots >= r.budget || noFire[r.pos]) continue;
      const cell = pathCell(r.pos, w, h);
      const hit = board.firstInLine(cell.side, cell.line);
      if (hit && hit.color === r.c) {
        board.hit(hit.x, hit.y);
        r.shots++;
      }
    }
    // 소진/전진
    for (let i = belt.length - 1; i >= 0; i--) {
      const r = belt[i];
      if (r.shots >= r.budget || board.remaining === 0) {
        finish(r);
        belt.splice(i, 1);
        continue;
      }
      r.pos++;
      if (r.pos >= P) {
        finish(r);
        belt.splice(i, 1);
      }
    }
  }
  for (const r of belt) finish(r);
  return seq.filter((r) => r.a > 0);
}

/** 탄 minAmmo 미만 로봇을 가까운 같은 색 로봇에 합친다. */
export function mergeTiny(seq: RobotSpec[], minAmmo = 3): RobotSpec[] {
  const out = seq.map((r) => ({ ...r }));
  for (let i = 0; i < out.length; i++) {
    const r = out[i];
    if (r.a >= minAmmo) continue;
    let j = -1;
    for (let d = 1; d < out.length && j < 0; d++) {
      if (out[i - d]?.c === r.c && out[i - d].a > 0) j = i - d;
      else if (out[i + d]?.c === r.c && out[i + d].a > 0) j = i + d;
    }
    if (j >= 0) {
      out[j].a += r.a;
      r.a = 0;
    }
  }
  return out.filter((r) => r.a > 0);
}

export function shuffleOrder(seq: RobotSpec[], noise: number, lanes: number, rng: () => number): RobotSpec[] {
  const out = seq.slice();
  const swaps = Math.round(out.length * noise);
  for (let k = 0; k < swaps; k++) {
    const i = Math.floor(rng() * out.length);
    const j = Math.min(out.length - 1, i + 1 + Math.floor(rng() * lanes * 2));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

export function distribute(seq: RobotSpec[], lanes: number): RobotSpec[][] {
  const out: RobotSpec[][] = Array.from({ length: lanes }, () => []);
  seq.forEach((r, i) => out[i % lanes].push(r));
  return out.filter((l) => l.length > 0);
}

export function generateLevel(p: GenParams): LevelData {
  let noise = p.noise;
  for (let attempt = 0; attempt < 16; attempt++) {
    const rng = createRng(p.seed * 7919 + attempt * 104729 + 1);
    const seq = mergeTiny(idealSequence(p.grid, p.beltCapacity, p.chunk, rng, { amps: p.amps, tunnels: p.tunnels }));
    const order = shuffleOrder(seq, noise, p.lanes, rng);
    const level: LevelData = {
      schemaVersion: LEVEL_SCHEMA_VERSION,
      id: p.id,
      index: p.index,
      name: p.name,
      art: p.art,
      width: p.grid[0].length,
      height: p.grid.length,
      grid: p.grid,
      lanes: distribute(order, p.lanes),
      slots: p.slots,
      beltCapacity: p.beltCapacity,
      stepMs: p.stepMs,
      difficulty: p.difficulty,
      ...(p.amps?.length ? { amps: p.amps } : {}),
      ...(p.tunnels?.length ? { tunnels: p.tunnels } : {}),
      ...(p.track ? { track: p.track } : {}),
    };
    if (solve(level).won) return level;
    noise *= 0.7;
  }
  throw new Error(`could not generate a solvable level for ${p.id}`);
}
