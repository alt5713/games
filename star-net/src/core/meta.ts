import { JOURNAL_IDS, THREAD_IDS, type JournalId, type ThreadId } from './types.ts';
import { THREADS } from './threads.ts';

export const SHELF_SIZE = 3;
export const BIG_SHAKE_UNLOCK = 300;

export interface MetaState {
  unlockedThreads: ThreadId[];
  unlockedJournals: JournalId[];
  shelf: ThreadId[];
  seenThreads: ThreadId[];
  bestStage: number;
  dawns: number;
  bestShake: number;
  runs: number;
  earlySeals: number;
  tutorialDone: boolean;
}

export type UnlockCondition =
  | { type: 'stage'; n: number }
  | { type: 'dawn' }
  | { type: 'seal' }
  | { type: 'shake'; n: number };

export type Unlockable = { kind: 'thread'; id: ThreadId } | { kind: 'journal'; id: JournalId };

export const UNLOCKS: { item: Unlockable; cond: UnlockCondition }[] = [
  { item: { kind: 'thread', id: 'polaris_pin' }, cond: { type: 'stage', n: 3 } },
  { item: { kind: 'journal', id: 'dew_rain' }, cond: { type: 'stage', n: 3 } },
  { item: { kind: 'thread', id: 'dawn_clock' }, cond: { type: 'seal' } },
  { item: { kind: 'journal', id: 'long_night' }, cond: { type: 'stage', n: 5 } },
  { item: { kind: 'thread', id: 'promise_star' }, cond: { type: 'stage', n: 6 } },
  { item: { kind: 'thread', id: 'quiet_scope' }, cond: { type: 'shake', n: BIG_SHAKE_UNLOCK } },
  { item: { kind: 'thread', id: 'firefly_lamp' }, cond: { type: 'dawn' } },
  { item: { kind: 'journal', id: 'one_needle' }, cond: { type: 'dawn' } },
];

export function defaultMeta(): MetaState {
  return {
    unlockedThreads: THREAD_IDS.filter((id) => THREADS[id].starter),
    unlockedJournals: ['calm'],
    shelf: [],
    seenThreads: [],
    bestStage: 0,
    dawns: 0,
    bestShake: 0,
    runs: 0,
    earlySeals: 0,
    tutorialDone: false,
  };
}

export function conditionFor(item: Unlockable): UnlockCondition | null {
  return UNLOCKS.find((u) => u.item.kind === item.kind && u.item.id === item.id)?.cond ?? null;
}

function met(meta: MetaState, cond: UnlockCondition): boolean {
  switch (cond.type) {
    case 'stage':
      return meta.bestStage >= cond.n;
    case 'dawn':
      return meta.dawns >= 1;
    case 'seal':
      return meta.earlySeals >= 1;
    case 'shake':
      return meta.bestShake >= cond.n;
  }
}

export interface Progress {
  stageReached?: number;
  dawn?: boolean;
  bestShake?: number;
  earlySeal?: boolean;
  bought?: ThreadId;
  runEnded?: boolean;
}

export function recordProgress(meta: MetaState, p: Progress): Unlockable[] {
  if (p.stageReached) meta.bestStage = Math.max(meta.bestStage, p.stageReached);
  if (p.dawn) meta.dawns += 1;
  if (p.bestShake) meta.bestShake = Math.max(meta.bestShake, p.bestShake);
  if (p.earlySeal) meta.earlySeals += 1;
  if (p.bought && !meta.seenThreads.includes(p.bought)) meta.seenThreads.push(p.bought);
  if (p.runEnded) meta.runs += 1;
  const fresh: Unlockable[] = [];
  for (const { item, cond } of UNLOCKS) {
    if (!met(meta, cond)) continue;
    const list: string[] = item.kind === 'thread' ? meta.unlockedThreads : meta.unlockedJournals;
    if (!list.includes(item.id)) {
      list.push(item.id);
      fresh.push(item);
    }
  }
  return fresh;
}

export function toggleShelf(meta: MetaState, id: ThreadId): boolean {
  const at = meta.shelf.indexOf(id);
  if (at >= 0) {
    meta.shelf.splice(at, 1);
    return true;
  }
  if (meta.shelf.length >= SHELF_SIZE || !meta.unlockedThreads.includes(id)) return false;
  meta.shelf.push(id);
  return true;
}

export function shopPool(meta: MetaState): ThreadId[] {
  return THREAD_IDS.filter((id) => meta.unlockedThreads.includes(id) && !meta.shelf.includes(id));
}

export function sanitizeMeta(raw: unknown): MetaState {
  const base = defaultMeta();
  if (!raw || typeof raw !== 'object') return base;
  const r = raw as Record<string, unknown>;
  const ids = <T extends string>(v: unknown, allowed: readonly T[]): T[] =>
    Array.isArray(v) ? [...new Set(v.filter((x): x is T => allowed.includes(x as T)))] : [];
  const n = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) && v >= 0 ? Math.floor(v) : 0);
  const unlockedThreads = [...new Set([...base.unlockedThreads, ...ids(r.unlockedThreads, THREAD_IDS)])];
  const unlockedJournals = [...new Set([...base.unlockedJournals, ...ids(r.unlockedJournals, JOURNAL_IDS)])];
  return {
    unlockedThreads,
    unlockedJournals,
    shelf: ids(r.shelf, THREAD_IDS).filter((id) => unlockedThreads.includes(id)).slice(0, SHELF_SIZE),
    seenThreads: ids(r.seenThreads, THREAD_IDS),
    bestStage: n(r.bestStage),
    dawns: n(r.dawns),
    bestShake: n(r.bestShake),
    runs: n(r.runs),
    earlySeals: n(r.earlySeals),
    tutorialDone: r.tutorialDone === true,
  };
}
