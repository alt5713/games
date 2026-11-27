import type { RunState } from './run.ts';
import * as run from './run.ts';
import { BASE_POINTS } from './stars.ts';
import type { StarKind, ThreadId, ViewMode } from './types.ts';
import { findPatterns } from './patterns.ts';

const PREFERENCE: ThreadId[] = [
  'milky_ribbon',
  'promise_star',
  'yarn',
  'ring_compass',
  'crescent_scythe',
  'polaris_pin',
  'stardust_pouch',
  'twin_mirror',
  'meteor_needle',
  'fog_eraser',
  'dawn_clock',
  'firefly_lamp',
  'dew_jar',
  'sketch',
  'quiet_scope',
];

function rank(id: ThreadId): number {
  const i = PREFERENCE.indexOf(id);
  return i < 0 ? 99 : i;
}

export interface BotOptions {
  mode?: ViewMode | 'mixed';
}

function chooseLocks(state: RunState): void {
  state.locks = [];
  const max = run.maxLocks(state);
  if (max === 0) return;
  const inPattern = new Set(findPatterns(state.board, { diagonal: run.has(state, 'yarn') }).flatMap((p) => p.cells));
  const order = state.board
    .map((kind, i) => ({ kind, i, v: kind ? BASE_POINTS[kind] + (inPattern.has(i) ? 10 : 0) : -1 }))
    .filter((c) => c.kind)
    .sort((a, b) => b.v - a.v);
  for (const c of order.slice(0, max)) run.toggleLock(state, c.i);
}

export function playBot(state: RunState, options: BotOptions = {}): RunState {
  let guard = 0;
  while (guard++ < 5000) {
    switch (state.phase) {
      case 'pickStart': {
        const best = state.startOffer.slice().sort((a, b) => rank(a) - rank(b))[0] ?? null;
        run.pickStartThread(state, best);
        break;
      }
      case 'choosePromise':
        run.choosePromise(state, 'crescent' as StarKind);
        break;
      case 'chooseMode': {
        const m = options.mode ?? 'mixed';
        const pick: ViewMode = m === 'mixed' ? (state.observation % 2 === 0 ? 'wide' : 'deep') : m;
        run.chooseMode(state, pick);
        break;
      }
      case 'observe':
        chooseLocks(state);
        run.shake(state);
        break;
      case 'deposit':
        run.deposit(state);
        break;
      case 'sealOffer':
        run.seal(state);
        break;
      case 'shop': {
        const shop = state.shop;
        if (!shop) return state;
        let rerolls = 0;
        while (rerolls < 4 && state.dew > 24 && !shop.slots.some((x) => !x.sold && rank(x.id) < 6)) {
          run.rerollShop(state);
          rerolls++;
        }
        const order = shop.slots.map((s, i) => ({ s, i })).sort((a, b) => rank(a.s.id) - rank(b.s.id));
        for (const { s, i } of order) if (s.id !== 'dew_jar' || !run.has(state, 'dew_jar')) run.buy(state, i);
        if (state.threads.length >= 5) {
          const worst = state.threads.map((t, i) => ({ t, i })).sort((a, b) => rank(b.t) - rank(a.t))[0];
          const better = shop.slots.find((s) => !s.sold && worst && rank(s.id) < rank(worst.t) - 1);
          if (worst && better && state.dew + 2 >= better.price) {
            run.sell(state, worst.i);
            run.buy(state, shop.slots.indexOf(better));
          }
        }
        run.leaveShop(state);
        break;
      }
      case 'dawn':
      case 'lost':
        return state;
    }
  }
  return state;
}
