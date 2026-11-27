import { describe, expect, it } from 'vitest';
import * as run from '../../src/core/run.ts';
import type { RunState } from '../../src/core/run.ts';
import { TARGETS, targetFor } from '../../src/core/goals.ts';
import { THREAD_IDS, type Board, type JournalId, type StarKind, type ThreadId } from '../../src/core/types.ts';
import { THREADS } from '../../src/core/threads.ts';
import { playBot } from '../../src/core/bot.ts';

const STARTERS = THREAD_IDS.filter((id) => THREADS[id].starter);
const K: Record<string, StarKind | null> = { d: 'dew', c: 'crescent', m: 'meteor', t: 'twin', p: 'polaris', '.': null };
const board = (rows: string): Board => rows.replace(/\s+/g, '').split('').map((ch) => K[ch] ?? null);

function started(threads: ThreadId[] = [], journal: JournalId = 'calm', seed = 7): RunState {
  const s = run.createRun({ seed, journal, pool: [...THREAD_IDS] });
  run.pickStartThread(s, null);
  s.threads = threads.slice();
  if (s.phase === 'choosePromise') run.choosePromise(s, 'crescent');
  return s;
}

function observing(threads: ThreadId[] = [], mode: 'wide' | 'deep' = 'wide', journal: JournalId = 'calm'): RunState {
  const s = started(threads, journal);
  if (threads.includes('promise_star')) {
    s.phase = 'choosePromise';
    run.choosePromise(s, 'crescent');
  }
  run.chooseMode(s, mode);
  return s;
}

function lockAllBut(s: RunState, free: number[]): void {
  s.locks = s.board.map((_, i) => i).filter((i) => !free.includes(i));
  s.extraLockNext = 99;
}

describe('run flow', () => {
  it('starts at stage 1 with the first target and 3 observations', () => {
    const s = started();
    expect(s.stage).toBe(1);
    expect(s.target).toBe(TARGETS[0]);
    expect(s.observationsLeft).toBe(3);
    expect(s.phase).toBe('chooseMode');
  });

  it('offers two different starting threads and equips the chosen one', () => {
    const s = run.createRun({ seed: 3, journal: 'calm', pool: STARTERS });
    expect(new Set(s.startOffer).size).toBe(2);
    const pick = s.startOffer[1] as ThreadId;
    run.pickStartThread(s, pick);
    expect(s.threads).toEqual([pick]);
  });

  it('wide gives 5 shakes and deep gives 3', () => {
    expect(observing([], 'wide').shakesLeft).toBe(5);
    expect(observing([], 'deep').shakesLeft).toBe(3);
  });

  it('allows one lock by default and refuses a second', () => {
    const s = observing();
    s.board = board('dddd cccc mmmm tttt');
    expect(run.toggleLock(s, 0)).toBe(true);
    expect(run.toggleLock(s, 1)).toBe(false);
    expect(run.toggleLock(s, 0)).toBe(true);
    expect(s.locks).toEqual([]);
  });

  it('a locked star stays put through a shake', () => {
    const s = observing();
    s.board[5] = 'polaris';
    run.toggleLock(s, 5);
    for (let i = 0; i < 5; i++) {
      run.shake(s);
      expect(s.board[5]).toBe('polaris');
    }
    expect(s.phase).toBe('deposit');
  });

  it('shaking adds the board score to this observation', () => {
    const s = observing();
    const ev = run.shake(s);
    const first = ev[0];
    expect(first?.type).toBe('shake');
    if (first?.type === 'shake') expect(s.obsStarlight).toBe(first.score.total);
  });

  it('deposit moves starlight into the jar and makes dew', () => {
    const s = observing([], 'deep');
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = 60;
    const dewBefore = s.dew;
    run.deposit(s);
    expect(s.jar).toBe(60);
    expect(s.dew - dewBefore).toBe(6);
    expect(s.observationsLeft).toBe(2);
  });

  it('dew per deposit is capped by stage', () => {
    const s = observing([], 'wide');
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = 10_000;
    const before = s.dew;
    run.deposit(s);
    expect(s.phase).toBe('sealOffer');
    expect(s.dew - before).toBe(run.DEW_CAP_BASE + run.DEW_CAP_PER_STAGE * 1);
  });

  it('offers early seal when the target is met with observations left, and seal pays dew', () => {
    const s = observing();
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = s.target;
    run.deposit(s);
    expect(s.phase).toBe('sealOffer');
    const dew = s.dew;
    const bonus = run.sealBonus(s);
    expect(bonus).toBe(2 * (run.SEAL_DEW_PER_OBSERVATION + 1));
    run.seal(s);
    expect(s.phase).toBe('shop');
    expect(s.dew).toBe(dew + bonus + run.STAGE_CLEAR_DEW + 1);
    expect(s.stats.earlySeals).toBe(1);
  });

  it('keep observing after the target goes back to view choice', () => {
    const s = observing();
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = s.target;
    run.deposit(s);
    run.keepObserving(s);
    expect(s.phase).toBe('chooseMode');
  });

  it('loses when the last observation ends below the target', () => {
    const s = started();
    for (let o = 0; o < 3; o++) {
      run.chooseMode(s, 'deep');
      while (s.shakesLeft) run.shake(s);
      s.obsStarlight = 1;
      run.deposit(s);
    }
    expect(s.phase).toBe('lost');
  });

  it('clearing on the last observation goes to the shop without a seal offer', () => {
    const s = started();
    for (let o = 0; o < 3; o++) {
      run.chooseMode(s, 'deep');
      while (s.shakesLeft) run.shake(s);
      s.obsStarlight = o === 2 ? s.target : 0;
      run.deposit(s);
    }
    expect(s.phase).toBe('shop');
  });

  it('stage 8 clear brings dawn, then endless continues to stage 9', () => {
    const s = started();
    s.stage = 7;
    s.phase = 'shop';
    s.shop = { slots: [], rerolls: 0 };
    run.leaveShop(s);
    expect(s.stage).toBe(8);
    run.chooseMode(s, 'deep');
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = s.target;
    run.deposit(s);
    run.seal(s);
    expect(s.phase).toBe('dawn');
    run.continueEndless(s);
    expect(s.phase).toBe('shop');
    run.leaveShop(s);
    expect(s.stage).toBe(9);
    expect(s.endless).toBe(true);
    expect(s.target).toBeGreaterThan(TARGETS[7]);
  });

  it('targets rise every stage', () => {
    for (let st = 1; st < 12; st++) expect(targetFor(st + 1)).toBeGreaterThan(targetFor(st));
  });
});

describe('journals', () => {
  it('long night: 5 observations and 1.5x target', () => {
    const s = started([], 'long_night');
    expect(s.observationsLeft).toBe(5);
    expect(s.target).toBe(targetFor(1, 1.5));
  });

  it('dew rain: +8 start dew and one fewer shake', () => {
    const s = run.createRun({ seed: 1, journal: 'dew_rain', pool: STARTERS });
    expect(s.dew).toBe(12);
    run.pickStartThread(s, null);
    run.chooseMode(s, 'wide');
    expect(s.shakesLeft).toBe(4);
  });

  it('one needle: no locks, pattern multiplier +1', () => {
    const s = observing([], 'wide', 'one_needle');
    s.board = board('dddd cccc mmmm tttt');
    expect(run.toggleLock(s, 0)).toBe(false);
    expect(run.scoreContext(s).patternBonus).toBe(1);
  });
});

describe('balance guard', () => {
  it('the simple bot clears stage 1 in at least 97% of 300 seeded runs', () => {
    let cleared = 0;
    for (let seed = 1; seed <= 300; seed++) {
      const s = playBot(run.createRun({ seed, journal: 'calm', pool: STARTERS }));
      if (s.stage > 1 || s.phase === 'dawn') cleared++;
    }
    expect(cleared / 300).toBeGreaterThanOrEqual(0.97);
  });

  it('the simple bot reaches dawn in some but not most starter runs', () => {
    let dawns = 0;
    for (let seed = 1; seed <= 300; seed++) {
      if (playBot(run.createRun({ seed, journal: 'calm', pool: STARTERS }), { mode: 'wide' }).phase === 'dawn') dawns++;
    }
    expect(dawns).toBeGreaterThan(15);
    expect(dawns).toBeLessThan(150);
  });
});


describe('star threads', () => {
  it('polaris pin turns a rerolled star into polaris', () => {
    const s = observing(['polaris_pin']);
    s.board = board('dcmt dcmt dcmt dcmt');
    lockAllBut(s, [3]);
    run.shake(s);
    expect(s.board[3]).toBe('polaris');
  });

  it('yarn makes diagonal lines score', () => {
    const plain = observing([]);
    const yarn = observing(['yarn']);
    const b = board('pcmt dpmc cdpm tcdt');
    expect(run.scoreContext(plain).diagonal).toBe(false);
    expect(run.scoreContext(yarn).diagonal).toBe(true);
    for (const s of [plain, yarn]) {
      s.board = b.slice();
      lockAllBut(s, []);
    }
    run.shake(plain);
    run.shake(yarn);
    expect(plain.lastShake?.total).toBe(0);
    expect(yarn.lastShake?.total).toBe(3 + 21);
  });

  it('dew jar adds 3%p per copy', () => {
    const s = observing(['dew_jar', 'dew_jar'], 'deep');
    expect(run.dewRate(s)).toBeCloseTo(0.16);
  });

  it('meteor needle allows a second lock', () => {
    const s = observing(['meteor_needle']);
    s.board = board('dddd cccc mmmm tttt');
    expect(run.toggleLock(s, 0)).toBe(true);
    expect(run.toggleLock(s, 1)).toBe(true);
    expect(run.toggleLock(s, 2)).toBe(false);
  });

  it('fog eraser fills an empty rerolled cell with a dew star', () => {
    const s = observing(['fog_eraser']);
    let filled = 0;
    for (let i = 0; i < 40; i++) {
      s.phase = 'observe';
      s.shakesLeft = 5;
      s.board = board('dcmt dcmt dcmt dcm.');
      lockAllBut(s, [15]);
      const ev = run.shake(s)[0];
      if (ev?.type === 'shake' && ev.transformed.includes(15)) filled++;
      expect(s.board[15]).not.toBe(null);
    }
    expect(filled).toBeGreaterThan(0);
  });

  it('twin mirror scores twin patterns twice', () => {
    const s = observing(['twin_mirror']);
    s.board = board('tttd cmcm mcmc dcdc');
    lockAllBut(s, []);
    run.shake(s);
    expect(s.lastShake?.total).toBe(12 * 2);
  });

  it('crescent scythe: +2 per crescent and an extra lock after 3+ crescents', () => {
    const s = observing(['crescent_scythe']);
    s.board = board('cccd dmdm mtmt tdtd');
    lockAllBut(s, []);
    run.shake(s);
    expect(s.lastShake?.total).toBe(12);
    expect(s.extraLockNext).toBe(1);
    s.locks = [];
    s.extraLockNext = 1;
    expect(run.maxLocks(s)).toBe(2);
  });

  it('sketch redraws once per stage without spending a shake or scoring', () => {
    const s = observing(['sketch']);
    const shakes = s.shakesLeft;
    expect(run.canRedraw(s)).toBe(true);
    expect(run.redraw(s)[0]?.type).toBe('redraw');
    expect(s.shakesLeft).toBe(shakes);
    expect(s.obsStarlight).toBe(0);
    expect(run.canRedraw(s)).toBe(false);
  });

  it('firefly lamp gives 1 dew per scoring star kind on deposit', () => {
    const s = observing(['firefly_lamp'], 'deep');
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = 0;
    s.obsKinds = ['dew', 'meteor', 'twin'];
    const before = s.dew;
    run.deposit(s);
    expect(s.dew - before).toBe(3);
  });

  it('milky ribbon: each line of 4+ adds +1 pattern multiplier for the run', () => {
    const s = observing(['milky_ribbon']);
    s.board = board('dddd cmcm mcmc tptp');
    lockAllBut(s, []);
    run.shake(s);
    expect(s.patternBonus).toBe(1);
    expect(run.scoreContext(s).patternBonus).toBe(1);
  });

  it('dawn clock: early seal gives +2 shakes at the next stage start', () => {
    const s = observing(['dawn_clock'], 'deep');
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = s.target;
    run.deposit(s);
    run.seal(s);
    run.leaveShop(s);
    run.chooseMode(s, 'deep');
    expect(s.shakesLeft).toBe(5);
    while (s.shakesLeft) run.shake(s);
    run.deposit(s);
    if (s.phase === 'chooseMode') {
      run.chooseMode(s, 'deep');
      expect(s.shakesLeft).toBe(3);
    }
  });

  it('stardust pouch: dew stars gain +1 point each time they score', () => {
    const s = observing(['stardust_pouch']);
    s.board = board('dddc cmcm mcmc tptp');
    lockAllBut(s, []);
    run.shake(s);
    expect(s.lastShake?.total).toBe(3);
    expect(s.dewStarBonus).toBe(1);
    s.locks = s.board.map((_, i) => i);
    run.shake(s);
    expect(s.lastShake?.total).toBe(6);
  });

  it('ring compass doubles ring scores', () => {
    const s = observing(['ring_compass']);
    s.board = board('mmdc mmcd dctp cdpt');
    lockAllBut(s, []);
    run.shake(s);
    expect(s.lastShake?.total).toBe(12 * 2 + 12 * 2 * 2);
  });

  it('quiet scope: 4 shop slots and the first reroll is free', () => {
    const s = started(['quiet_scope']);
    s.dew = 0;
    s.phase = 'deposit';
    s.obsStarlight = s.target;
    s.mode = 'wide';
    s.observationsLeft = 1;
    run.deposit(s);
    expect(s.phase).toBe('shop');
    expect(s.shop?.slots).toHaveLength(4);
    s.dew = 0;
    expect(run.rerollCost(s)).toBe(0);
    expect(run.rerollShop(s)).toBe(true);
    expect(run.rerollCost(s)).toBe(run.REROLL_BASE + 1);
  });

  it('promise star asks once per watch, not every observation', () => {
    const s = started(['promise_star']);
    s.phase = 'choosePromise';
    s.promiseKind = null;
    run.choosePromise(s, 'twin');
    run.chooseMode(s, 'deep');
    while (s.shakesLeft) run.shake(s);
    s.obsStarlight = 0;
    run.deposit(s);
    expect(s.phase).toBe('chooseMode');
    expect(s.promiseKind).toBe('twin');
  });

  it('promise star guarantees at least 2 of the chosen kind after every shake', () => {
    const s = observing(['promise_star']);
    for (let i = 0; i < 5; i++) {
      run.shake(s);
      expect(s.board.filter((c) => c === 'crescent').length).toBeGreaterThanOrEqual(2);
    }
  });
});

describe('shop', () => {
  function shopState(): RunState {
    const s = started();
    s.phase = 'deposit';
    s.mode = 'wide';
    s.observationsLeft = 1;
    s.obsStarlight = s.target;
    run.deposit(s);
    return s;
  }

  it('shows 3 slots, buys with dew and refuses when poor', () => {
    const s = shopState();
    expect(s.shop?.slots).toHaveLength(3);
    s.dew = 100;
    const price = s.shop?.slots[0]?.price ?? 0;
    run.buy(s, 0);
    expect(s.threads).toHaveLength(1);
    expect(s.dew).toBe(100 - price);
    expect(run.canBuy(s, 0)).toBe(false);
    s.dew = 0;
    expect(run.canBuy(s, 1)).toBe(false);
  });

  it('never offers a thread already equipped unless it stacks', () => {
    const s = shopState();
    s.threads = ['yarn', 'ring_compass', 'sketch'];
    s.dew = 500;
    for (let i = 0; i < 30; i++) {
      run.rerollShop(s);
      for (const slot of s.shop?.slots ?? []) expect(['yarn', 'ring_compass', 'sketch']).not.toContain(slot.id);
    }
  });

  it('caps equipped threads at 5 and selling frees a slot for half price', () => {
    const s = shopState();
    s.threads = ['yarn', 'ring_compass', 'sketch', 'fog_eraser', 'twin_mirror'];
    s.dew = 500;
    const slot = s.shop?.slots.findIndex((x) => !s.threads.includes(x.id)) ?? 0;
    expect(run.canBuy(s, slot)).toBe(false);
    run.sell(s, 0);
    expect(s.dew).toBe(500 + Math.floor(THREADS.yarn.price / 2));
    expect(run.canBuy(s, slot)).toBe(true);
  });

  it('reroll cost climbs within a visit', () => {
    const s = shopState();
    s.dew = 100;
    expect(run.rerollCost(s)).toBe(2);
    run.rerollShop(s);
    expect(run.rerollCost(s)).toBe(3);
    expect(s.dew).toBe(98);
  });

  it('prices rise a little with the stage', () => {
    const s = shopState();
    const early = s.shop?.slots[0];
    s.stage = 7;
    s.dew = 999;
    run.rerollShop(s);
    const late = s.shop?.slots.find((x) => x.id === early?.id);
    if (late && early) expect(late.price).toBeGreaterThan(early.price);
  });
});
