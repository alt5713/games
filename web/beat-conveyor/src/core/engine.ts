import { Board } from './board';
import { noFireMask, pathCell, pathLength } from './conveyor';
import type { LevelData } from './level';

export interface Robot {
  id: number;
  c: number;
  ammo: number;
}

export interface BeltRobot extends Robot {
  /** 컨베이어 경로 칸 인덱스 (0 = 투입구) */
  pos: number;
}

export type GameStatus = 'playing' | 'won' | 'lost';
export type LoseReason = 'slotsFull' | 'noRobots';
export type LaunchSource = { kind: 'lane'; lane: number; depth: number } | { kind: 'slot'; slot: number };
export type LaunchResult = 'ok' | 'notPlaying' | 'beltFull' | 'entryBusy' | 'empty' | 'locked';
export type BoosterKind = 'extraSlot' | 'remix' | 'scout';

export type GameEvent =
  | { type: 'launch'; robot: BeltRobot; from: LaunchSource }
  | { type: 'shot'; robotId: number; x: number; y: number; color: number; ammoLeft: number; destroyed: boolean }
  | { type: 'depleted'; robotId: number }
  | { type: 'toSlot'; robotId: number; slot: number }
  | { type: 'won' }
  | { type: 'lost'; reason: LoseReason }
  | { type: 'continued'; slotsAdded: number }
  | { type: 'booster'; kind: BoosterKind };

export const MAX_SLOTS = 8;

export interface GameStats {
  shots: number;
  launches: number;
  maxSlotsUsed: number;
  boostersUsed: number;
  continues: number;
}

/**
 * 순수 로직 게임 엔진. 렌더링/시간과 분리되어 있으며 tick() 한 번이 컨베이어 한 칸 이동이다.
 * 한 tick 동안: (1) 컨베이어 위 로봇이 순서대로 현재 칸에서 사격 → (2) 모두 한 칸 전진,
 * 한 바퀴를 다 돈 로봇은 탄이 남았으면 대기 슬롯으로, 슬롯이 꽉 차 있으면 실패.
 */
export class GameEngine {
  readonly level: LevelData;
  readonly board: Board;
  readonly lanes: Robot[][];
  readonly slots: (Robot | null)[];
  readonly belt: BeltRobot[] = [];
  readonly pathLen: number;
  /** 경로 칸별 사격 불가(방음 터널) */
  readonly noFire: boolean[];
  status: GameStatus = 'playing';
  loseReason: LoseReason | null = null;
  ticks = 0;
  /** 스카우트 부스터가 켜져 있으면 레인 안쪽 로봇도 바로 출발시킬 수 있다 */
  scoutArmed = false;
  readonly stats: GameStats = { shots: 0, launches: 0, maxSlotsUsed: 0, boostersUsed: 0, continues: 0 };
  private overflow: Robot[] = [];
  private events: GameEvent[] = [];

  constructor(level: LevelData) {
    this.level = level;
    this.board = Board.fromGrid(level.grid, level.amps ?? []);
    let id = 1;
    this.lanes = level.lanes.map((lane) => lane.map((r) => ({ id: id++, c: r.c, ammo: r.a })));
    this.slots = new Array(level.slots).fill(null);
    this.pathLen = pathLength(this.board.width, this.board.height);
    this.noFire = noFireMask(this.pathLen, level.tunnels ?? []);
  }

  drainEvents(): GameEvent[] {
    const e = this.events;
    this.events = [];
    return e;
  }

  get slotsUsed(): number {
    return this.slots.reduce((n, s) => n + (s ? 1 : 0), 0);
  }

  get robotsLeft(): number {
    return this.lanes.reduce((n, l) => n + l.length, 0) + this.slotsUsed + this.belt.length;
  }

  /** 지금 로봇을 출발시킬 수 있는지 (출발 원천과 무관한 조건). */
  canLaunch(): LaunchResult {
    if (this.status !== 'playing') return 'notPlaying';
    if (this.belt.length >= this.level.beltCapacity) return 'beltFull';
    if (this.belt.some((r) => r.pos === 0)) return 'entryBusy';
    return 'ok';
  }

  launch(from: LaunchSource): LaunchResult {
    if (this.status !== 'playing') return 'notPlaying';
    // 출발 원천을 먼저 확인: 빈 레인/잠긴 로봇 탭이 '투입구 대기'로 예약·판정되지 않도록
    if (from.kind === 'lane') {
      const lane = this.lanes[from.lane];
      if (!lane || !lane[from.depth]) return 'empty';
      if (from.depth > 0 && !this.scoutArmed) return 'locked';
    } else if (!this.slots[from.slot]) return 'empty';
    const ok = this.canLaunch();
    if (ok !== 'ok') return ok;
    let robot: Robot | undefined;
    if (from.kind === 'lane') {
      const lane = this.lanes[from.lane];
      if (!lane || !lane[from.depth]) return 'empty';
      if (from.depth > 0 && !this.scoutArmed) return 'locked';
      robot = lane.splice(from.depth, 1)[0];
      if (from.depth > 0) this.scoutArmed = false;
    } else {
      robot = this.slots[from.slot] ?? undefined;
      if (!robot) return 'empty';
      this.slots[from.slot] = null;
    }
    const br: BeltRobot = { ...robot, pos: 0 };
    this.belt.push(br);
    this.stats.launches++;
    this.events.push({ type: 'launch', robot: { ...br }, from });
    return 'ok';
  }

  launchFromLane(lane: number, depth = 0): LaunchResult {
    return this.launch({ kind: 'lane', lane, depth });
  }

  launchFromSlot(slot: number): LaunchResult {
    return this.launch({ kind: 'slot', slot });
  }

  tick(): void {
    if (this.status !== 'playing') return;
    this.ticks++;
    const { width, height } = this.board;

    // 1) 사격
    for (const r of this.belt) {
      if (r.ammo <= 0 || this.noFire[r.pos]) continue;
      const cell = pathCell(r.pos, width, height);
      const hit = this.board.firstInLine(cell.side, cell.line);
      if (hit && hit.color === r.c) {
        const res = this.board.hit(hit.x, hit.y)!;
        r.ammo--;
        this.stats.shots++;
        this.events.push({ type: 'shot', robotId: r.id, x: hit.x, y: hit.y, color: hit.color, ammoLeft: r.ammo, destroyed: res.destroyed });
        if (this.board.remaining === 0) {
          this.status = 'won';
          this.events.push({ type: 'won' });
          return;
        }
      }
    }
    // 탄을 다 쓴 로봇은 즉시 퇴장
    for (let i = this.belt.length - 1; i >= 0; i--) {
      if (this.belt[i].ammo <= 0) {
        this.events.push({ type: 'depleted', robotId: this.belt[i].id });
        this.belt.splice(i, 1);
      }
    }

    // 2) 전진
    const finished: Robot[] = [];
    for (let i = 0; i < this.belt.length; i++) {
      const r = this.belt[i];
      r.pos++;
      if (r.pos >= this.pathLen) {
        finished.push({ id: r.id, c: r.c, ammo: r.ammo });
        this.belt.splice(i, 1);
        i--;
      }
    }
    for (let i = 0; i < finished.length; i++) {
      if (!this.parkInSlot(finished[i])) {
        this.overflow = finished.slice(i);
        this.lose('slotsFull');
        return;
      }
    }

    if (this.robotsLeft === 0 && this.board.remaining > 0) this.lose('noRobots');
  }

  private parkInSlot(r: Robot): boolean {
    const idx = this.slots.indexOf(null);
    if (idx < 0) return false;
    this.slots[idx] = r;
    this.stats.maxSlotsUsed = Math.max(this.stats.maxSlotsUsed, this.slotsUsed);
    this.events.push({ type: 'toSlot', robotId: r.id, slot: idx });
    return true;
  }

  private lose(reason: LoseReason) {
    this.status = 'lost';
    this.loseReason = reason;
    this.events.push({ type: 'lost', reason });
  }

  /** 이어하기 가능 여부: 슬롯 초과 실패이며 슬롯을 더 늘릴 수 있을 때. */
  canContinue(): boolean {
    return this.status === 'lost' && this.loseReason === 'slotsFull' && this.slots.length + this.overflow.length <= MAX_SLOTS;
  }

  /** 이어하기: 넘친 로봇 수만큼 슬롯을 늘리고 그 자리에 놓은 뒤 게임 재개. */
  continueGame(): boolean {
    if (!this.canContinue()) return false;
    const n = this.overflow.length;
    for (let i = 0; i < n; i++) this.slots.push(null);
    const pending = this.overflow;
    this.overflow = [];
    this.status = 'playing';
    this.loseReason = null;
    this.stats.continues++;
    this.events.push({ type: 'continued', slotsAdded: n });
    for (const r of pending) this.parkInSlot(r);
    return true;
  }

  /** 부스터 사용. 성공 시 true. */
  useBooster(kind: BoosterKind): boolean {
    if (this.status !== 'playing') return false;
    switch (kind) {
      case 'extraSlot':
        if (this.slots.length >= MAX_SLOTS) return false;
        this.slots.push(null);
        break;
      case 'remix':
        if (!this.remix()) return false;
        break;
      case 'scout':
        if (this.scoutArmed || this.lanes.every((l) => l.length < 2)) return false;
        this.scoutArmed = true;
        break;
    }
    this.stats.boostersUsed++;
    this.events.push({ type: 'booster', kind });
    return true;
  }

  /**
   * 리믹스: 대기열 로봇을 '지금 보이는 블록이 많은 색' 순으로 재배치.
   * 레인 수와 레인별 로봇 수는 유지하고, 각 레인의 앞쪽부터 채운다.
   */
  private remix(): boolean {
    const all = this.lanes.flat();
    if (all.length < 2) return false;
    const exposed = this.board.exposedCountByColor();
    const order = all
      .map((r, i) => ({ r, i }))
      .sort((a, b) => exposed[b.r.c] - exposed[a.r.c] || a.i - b.i)
      .map((x) => x.r);
    const sizes = this.lanes.map((l) => l.length);
    const newLanes: Robot[][] = sizes.map(() => []);
    let k = 0;
    for (let depth = 0; k < order.length; depth++) {
      for (let li = 0; li < newLanes.length && k < order.length; li++) {
        if (newLanes[li].length < sizes[li] && depth < sizes[li]) newLanes[li].push(order[k++]);
      }
    }
    for (let li = 0; li < this.lanes.length; li++) this.lanes[li].splice(0, this.lanes[li].length, ...newLanes[li]);
    return true;
  }
}
