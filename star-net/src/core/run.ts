import { Rng } from './rng.ts';
import type { Board, JournalId, ShakeScore, StarKind, ThreadId, ViewMode } from './types.ts';
import { CELLS, STAR_KINDS } from './types.ts';
import { BASE_POINTS, rollBoard } from './stars.ts';
import { scoreBoard, type ScoreContext } from './scoring.ts';
import { DEW_RATE, JOURNALS, type JournalRules } from './journals.ts';
import { NIGHT_STAGES, targetFor } from './goals.ts';
import { ACTIVE_TARGET_CURVE, type TargetCurveId } from '../content/curves.ts';
import { MAX_EQUIPPED, RARITY_WEIGHT, THREADS, priceFor, sellValue } from './threads.ts';

export type Phase =
  | 'pickStart'
  | 'choosePromise'
  | 'chooseMode'
  | 'observe'
  | 'deposit'
  | 'sealOffer'
  | 'shop'
  | 'dawn'
  | 'lost';

export interface ShopSlot {
  id: ThreadId;
  price: number;
  sold: boolean;
}

export interface ShopState {
  slots: ShopSlot[];
  rerolls: number;
}

export interface RunStats {
  bestShake: number;
  totalStarlight: number;
  shakes: number;
  patterns: number;
  earlySeals: number;
  biggestRing: number;
  bestStage: number;
}

export interface RunState {
  seed: number;
  rng: number;
  journal: JournalId;
  curve: TargetCurveId;
  pool: ThreadId[];
  phase: Phase;
  stage: number;
  endless: boolean;
  target: number;
  jar: number;
  observation: number;
  observationsLeft: number;
  mode: ViewMode | null;
  shakesLeft: number;
  board: Board;
  locks: number[];
  obsStarlight: number;
  obsKinds: StarKind[];
  dew: number;
  threads: ThreadId[];
  patternBonus: number;
  dewStarBonus: number;
  promiseKind: StarKind | null;
  sketchUsed: boolean;
  extraLockNext: number;
  bonusShakesNextStage: number;
  lastShake: ShakeScore | null;
  shop: ShopState | null;
  startOffer: ThreadId[];
  stats: RunStats;
}

export type RunEvent =
  | { type: 'shake'; score: ShakeScore; changed: number[]; transformed: number[] }
  | { type: 'redraw'; changed: number[] }
  | { type: 'deposit'; amount: number; dew: number }
  | { type: 'sealed'; bonus: number; skipped: number }
  | { type: 'stageClear'; stage: number; bonus: number }
  | { type: 'stageStart'; stage: number; target: number }
  | { type: 'dawn' }
  | { type: 'lost'; stage: number }
  | { type: 'bought'; id: ThreadId }
  | { type: 'sold'; id: ThreadId };

export interface NewRunOptions {
  seed: number;
  journal: JournalId;
  pool: ThreadId[];
  curve?: TargetCurveId;
}

export const STAGE_CLEAR_DEW = 3;
export const SEAL_DEW_PER_OBSERVATION = 3;
export const SHOP_SLOTS = 3;
export const REROLL_BASE = 2;
export const DEW_CAP_BASE = 3;
export const DEW_CAP_PER_STAGE = 2;

function withRng<T>(state: RunState, fn: (rng: Rng) => T): T {
  const rng = new Rng(0);
  rng.state = state.rng;
  const out = fn(rng);
  state.rng = rng.state;
  return out;
}

export function rules(state: RunState): JournalRules {
  return JOURNALS[state.journal];
}

export function has(state: RunState, id: ThreadId): boolean {
  return state.threads.includes(id);
}

export function count(state: RunState, id: ThreadId): number {
  return state.threads.filter((t) => t === id).length;
}

export function maxLocks(state: RunState): number {
  const base = rules(state).maxLocks;
  if (base === 0) return 0;
  return base + (has(state, 'meteor_needle') ? 1 : 0) + state.extraLockNext;
}

export function dewRate(state: RunState): number {
  return (state.mode ? DEW_RATE[state.mode] : 0) + 0.03 * count(state, 'dew_jar');
}

export function dewCap(state: RunState): number {
  return (state.mode === 'deep' ? 2 : 1) * (DEW_CAP_BASE + DEW_CAP_PER_STAGE * state.stage);
}

export function scoreContext(state: RunState): ScoreContext {
  const points = { ...BASE_POINTS };
  points.dew += state.dewStarBonus;
  if (has(state, 'crescent_scythe')) points.crescent += 2;
  return {
    points,
    patternBonus: rules(state).patternBonus + state.patternBonus,
    diagonal: has(state, 'yarn'),
    ringDouble: has(state, 'ring_compass'),
    twinRepeat: has(state, 'twin_mirror'),
  };
}

function nextLookPhase(state: RunState): Phase {
  return has(state, 'promise_star') && !state.promiseKind ? 'choosePromise' : 'chooseMode';
}

function shopSize(state: RunState): number {
  return SHOP_SLOTS + (has(state, 'quiet_scope') ? 1 : 0);
}

function offerable(state: RunState): ThreadId[] {
  return state.pool.filter((id) => THREADS[id].stackable || !has(state, id));
}

function drawThreads(state: RunState, n: number, from: ThreadId[]): ThreadId[] {
  return withRng(state, (rng) => {
    const left = from.slice();
    const out: ThreadId[] = [];
    while (out.length < n && left.length) {
      const id = rng.weighted(left.map((t) => [t, RARITY_WEIGHT[THREADS[t].rarity]] as const));
      out.push(id);
      left.splice(left.indexOf(id), 1);
    }
    return out;
  });
}

export function createRun(options: NewRunOptions): RunState {
  const r = JOURNALS[options.journal];
  const state: RunState = {
    seed: options.seed,
    rng: options.seed >>> 0,
    journal: options.journal,
    curve: options.curve ?? ACTIVE_TARGET_CURVE,
    pool: options.pool.slice(),
    phase: 'pickStart',
    stage: 0,
    endless: false,
    target: 0,
    jar: 0,
    observation: 0,
    observationsLeft: 0,
    mode: null,
    shakesLeft: 0,
    board: Array.from({ length: CELLS }, () => null),
    locks: [],
    obsStarlight: 0,
    obsKinds: [],
    dew: r.startDew,
    threads: [],
    patternBonus: 0,
    dewStarBonus: 0,
    promiseKind: null,
    sketchUsed: false,
    extraLockNext: 0,
    bonusShakesNextStage: 0,
    lastShake: null,
    shop: null,
    startOffer: [],
    stats: { bestShake: 0, totalStarlight: 0, shakes: 0, patterns: 0, earlySeals: 0, biggestRing: 0, bestStage: 0 },
  };
  const starters = state.pool.filter((id) => THREADS[id].rarity !== 'rare' && id !== 'quiet_scope');
  state.startOffer = drawThreads(state, 2, starters.length >= 2 ? starters : state.pool);
  return state;
}

function beginStage(state: RunState, events: RunEvent[]): void {
  state.stage += 1;
  state.stats.bestStage = Math.max(state.stats.bestStage, state.stage);
  state.target = targetFor(state.stage, rules(state).targetScale, state.curve);
  state.jar = 0;
  state.observation = 0;
  state.observationsLeft = rules(state).observations;
  state.sketchUsed = false;
  state.shop = null;
  state.promiseKind = null;
  state.lastShake = null;
  state.board = Array.from({ length: CELLS }, () => null);
  state.locks = [];
  state.phase = nextLookPhase(state);
  events.push({ type: 'stageStart', stage: state.stage, target: state.target });
}

export function pickStartThread(state: RunState, id: ThreadId | null): RunEvent[] {
  if (state.phase !== 'pickStart') return [];
  if (id && state.startOffer.includes(id)) state.threads.push(id);
  const events: RunEvent[] = [];
  beginStage(state, events);
  return events;
}

export function choosePromise(state: RunState, kind: StarKind): RunEvent[] {
  if (state.phase !== 'choosePromise') return [];
  state.promiseKind = kind;
  state.phase = 'chooseMode';
  return [];
}

function enforcePromise(state: RunState, board: Board, rng: Rng, changed: number[]): number[] {
  const kind = state.promiseKind;
  const converted: number[] = [];
  if (!kind || !has(state, 'promise_star')) return converted;
  let present = board.filter((c) => c === kind).length;
  const candidates = rng.shuffle(changed.filter((i) => board[i] !== kind));
  while (present < 2 && candidates.length) {
    const i = candidates.pop() as number;
    board[i] = kind;
    converted.push(i);
    present++;
  }
  return converted;
}

function reroll(state: RunState, rng: Rng): { board: Board; changed: number[]; transformed: number[] } {
  const board = rollBoard(rng, state.stage, state.board, state.locks);
  const changed = Array.from({ length: CELLS }, (_, i) => i).filter((i) => !state.locks.includes(i));
  const transformed: number[] = [];
  if (has(state, 'fog_eraser')) {
    const empties = changed.filter((i) => board[i] === null);
    if (empties.length) {
      const i = rng.pick(empties);
      board[i] = 'dew';
      transformed.push(i);
    }
  }
  if (has(state, 'polaris_pin')) {
    const options = changed.filter((i) => board[i] !== 'polaris');
    if (options.length) {
      const i = rng.pick(options);
      board[i] = 'polaris';
      transformed.push(i);
    }
  }
  transformed.push(...enforcePromise(state, board, rng, changed));
  return { board, changed, transformed };
}

export function chooseMode(state: RunState, mode: ViewMode): RunEvent[] {
  if (state.phase !== 'chooseMode') return [];
  state.mode = mode;
  state.observation += 1;
  state.shakesLeft = rules(state).shakes[mode];
  if (state.observation === 1 && state.bonusShakesNextStage) {
    state.shakesLeft += state.bonusShakesNextStage;
    state.bonusShakesNextStage = 0;
  }
  state.obsStarlight = 0;
  state.obsKinds = [];
  state.locks = [];
  state.extraLockNext = 0;
  state.lastShake = null;
  withRng(state, (rng) => {
    state.board = rollBoard(rng, state.stage);
    if (has(state, 'promise_star')) enforcePromise(state, state.board, rng, Array.from({ length: CELLS }, (_, i) => i));
  });
  state.phase = 'observe';
  return [];
}

export function toggleLock(state: RunState, cell: number): boolean {
  if (state.phase !== 'observe') return false;
  const at = state.locks.indexOf(cell);
  if (at >= 0) {
    state.locks.splice(at, 1);
    return true;
  }
  if (state.board[cell] == null || state.locks.length >= maxLocks(state)) return false;
  state.locks.push(cell);
  return true;
}

export function shake(state: RunState): RunEvent[] {
  if (state.phase !== 'observe' || state.shakesLeft <= 0) return [];
  const { board, changed, transformed } = withRng(state, (rng) => reroll(state, rng));
  state.board = board;
  const score = scoreBoard(board, scoreContext(state));
  state.lastShake = score;
  state.obsStarlight += score.total;
  state.shakesLeft -= 1;
  state.stats.shakes += 1;
  state.stats.patterns += score.patterns.length;
  state.stats.bestShake = Math.max(state.stats.bestShake, score.total);
  for (const p of score.patterns) {
    if (!state.obsKinds.includes(p.kind)) state.obsKinds.push(p.kind);
    if (p.type === 'ring') state.stats.biggestRing = Math.max(state.stats.biggestRing, p.cells.length);
  }
  if (has(state, 'milky_ribbon')) {
    state.patternBonus += score.patterns.filter((p) => p.type === 'line' && p.cells.length >= 4).length;
  }
  if (has(state, 'stardust_pouch') && score.patterns.some((p) => p.kind === 'dew')) state.dewStarBonus += 1;
  state.extraLockNext = has(state, 'crescent_scythe') && board.filter((c) => c === 'crescent').length >= 3 ? 1 : 0;
  while (state.locks.length > maxLocks(state)) state.locks.pop();
  if (state.shakesLeft === 0) state.phase = 'deposit';
  return [{ type: 'shake', score, changed, transformed }];
}

export function canRedraw(state: RunState): boolean {
  return state.phase === 'observe' && has(state, 'sketch') && !state.sketchUsed;
}

export function redraw(state: RunState): RunEvent[] {
  if (!canRedraw(state)) return [];
  const { board, changed } = withRng(state, (rng) => reroll(state, rng));
  state.board = board;
  state.sketchUsed = true;
  return [{ type: 'redraw', changed }];
}

function clearStage(state: RunState, events: RunEvent[]): void {
  const bonus = STAGE_CLEAR_DEW + state.stage;
  state.dew += bonus;
  events.push({ type: 'stageClear', stage: state.stage, bonus });
  if (state.stage === NIGHT_STAGES && !state.endless) {
    state.phase = 'dawn';
    events.push({ type: 'dawn' });
    return;
  }
  openShop(state);
}

export function deposit(state: RunState): RunEvent[] {
  if (state.phase !== 'deposit') return [];
  const events: RunEvent[] = [];
  const amount = state.obsStarlight;
  const firefly = has(state, 'firefly_lamp') ? state.obsKinds.length : 0;
  const dew = Math.min(Math.floor(amount * dewRate(state)), dewCap(state)) + firefly;
  state.jar += amount;
  state.dew += dew;
  state.stats.totalStarlight += amount;
  state.obsStarlight = 0;
  state.observationsLeft -= 1;
  state.mode = null;
  state.locks = [];
  events.push({ type: 'deposit', amount, dew });
  if (state.jar >= state.target) {
    if (state.observationsLeft > 0) state.phase = 'sealOffer';
    else clearStage(state, events);
  } else if (state.observationsLeft > 0) {
    state.phase = nextLookPhase(state);
  } else {
    state.phase = 'lost';
    events.push({ type: 'lost', stage: state.stage });
  }
  return events;
}

export function sealBonus(state: RunState): number {
  return state.observationsLeft * (SEAL_DEW_PER_OBSERVATION + state.stage);
}

export function seal(state: RunState): RunEvent[] {
  if (state.phase !== 'sealOffer') return [];
  const events: RunEvent[] = [];
  const bonus = sealBonus(state);
  const skipped = state.observationsLeft;
  state.dew += bonus;
  state.observationsLeft = 0;
  state.stats.earlySeals += 1;
  if (has(state, 'dawn_clock')) state.bonusShakesNextStage = 2;
  events.push({ type: 'sealed', bonus, skipped });
  clearStage(state, events);
  return events;
}

export function keepObserving(state: RunState): RunEvent[] {
  if (state.phase !== 'sealOffer') return [];
  state.phase = nextLookPhase(state);
  return [];
}

function fillShop(state: RunState): ShopSlot[] {
  return drawThreads(state, shopSize(state), offerable(state)).map((id) => ({
    id,
    price: priceFor(id, state.stage),
    sold: false,
  }));
}

function openShop(state: RunState): void {
  state.phase = 'shop';
  state.shop = { slots: [], rerolls: 0 };
  state.shop.slots = fillShop(state);
}

export function rerollCost(state: RunState): number {
  if (!state.shop) return 0;
  if (has(state, 'quiet_scope') && state.shop.rerolls === 0) return 0;
  return REROLL_BASE + state.shop.rerolls;
}

export function rerollShop(state: RunState): boolean {
  if (state.phase !== 'shop' || !state.shop) return false;
  const cost = rerollCost(state);
  if (state.dew < cost) return false;
  state.dew -= cost;
  state.shop.slots = fillShop(state);
  state.shop.rerolls += 1;
  return true;
}

export function canBuy(state: RunState, slot: number): boolean {
  const s = state.shop?.slots[slot];
  return (
    state.phase === 'shop' &&
    !!s &&
    !s.sold &&
    state.dew >= s.price &&
    state.threads.length < MAX_EQUIPPED &&
    (THREADS[s.id].stackable || !has(state, s.id))
  );
}

export function buy(state: RunState, slot: number): RunEvent[] {
  if (!canBuy(state, slot)) return [];
  const s = state.shop?.slots[slot] as ShopSlot;
  state.dew -= s.price;
  s.sold = true;
  state.threads.push(s.id);
  return [{ type: 'bought', id: s.id }];
}

export function sell(state: RunState, index: number): RunEvent[] {
  if (state.phase !== 'shop') return [];
  const id = state.threads[index];
  if (!id) return [];
  state.threads.splice(index, 1);
  state.dew += sellValue(id);
  return [{ type: 'sold', id }];
}

export function leaveShop(state: RunState): RunEvent[] {
  if (state.phase !== 'shop') return [];
  const events: RunEvent[] = [];
  beginStage(state, events);
  return events;
}

export function continueEndless(state: RunState): RunEvent[] {
  if (state.phase !== 'dawn') return [];
  state.endless = true;
  openShop(state);
  return [];
}

export function kindsOnBoard(board: Board): StarKind[] {
  return STAR_KINDS.filter((k) => board.includes(k));
}
