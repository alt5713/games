import { awardAchievements } from './achievements';
import { CARD_BY_ID } from './cards';
import { claimDaily } from './daily';
import type { ChapterDef } from './chapters';
import { cellKey, type Cell } from './grid';
import { buyMeta, canBuyMeta, META_NODES, metaCost, metaEffects, recordRun, runShards } from './meta';
import { PREP_FIRST, PREP_NEXT } from './clock';
import { Rng } from './rng';
import { defaultSave, type SaveData } from './save';
import { GameSim, TICK_RATE } from './sim';
import { UNITS, type UnitType } from './units';

/** Headless auto-player used by the balance script and tests. */
export type BotSkill = 'expert' | 'casual';

export interface BotRunOptions {
  chapter: ChapterDef;
  seed: number;
  skill: BotSkill;
  save?: SaveData;
  /** Use the rewarded-ad revive when lost. */
  useRevive?: boolean;
  /** Use the rewarded-ad double bonus after every wave. */
  useDoubleBonus?: boolean;
  /** Bot thinks every N ticks (human-ish reaction time). */
  thinkEvery?: number;
}

export interface BotRunResult {
  win: boolean;
  wavesCleared: number;
  seconds: number;
  maxTier: number;
  kills: number;
  livesLeft: number;
  revived: boolean;
  /** Sim seconds at which each wave was cleared. */
  waveTimes: number[];
  shards: number;
  cardsPicked: number;
}

const CARD_PRIORITY = [
  'goldenMic', 'powerChord', 'quickTempo', 'headliner', 'bossHunter', 'discount', 'luckyStar', 'encore', 'piercing', 'sharpNote',
  'beatUp', 'sparkUp', 'chordUp', 'echoUp', 'tempoUp', 'chainReaction', 'jackpot', 'tipJar', 'savings', 'sponsor', 'wideStage',
  'harmonyBonus', 'bigSplash', 'longNote', 'secondWind',
];

export function runBot(o: BotRunOptions): BotRunResult {
  const save = o.save ?? defaultSave();
  const fx = metaEffects(save, o.chapter.startGold, o.chapter.startLives);
  const sim = new GameSim({ seed: o.seed, layout: o.chapter.layout, waves: o.chapter.waves, startGold: fx.startGold, startLives: fx.startLives, mods: fx.mods });
  sim.rerolls = fx.rerolls;
  sim.cardChoices = fx.cardChoices;
  const brain = new Rng(o.seed ^ 0x5eed);
  const coverage = slotCoverage(sim);
  const think = o.thinkEvery ?? (o.skill === 'expert' ? 15 : 45);
  let revived = false;
  let cardsPicked = 0;
  const waveTimes: number[] = [];
  const maxTicks = TICK_RATE * 60 * 30;

  while (!sim.over || (o.useRevive && sim.phase === 'lost' && !revived)) {
    if (sim.phase === 'lost') {
      if (o.useRevive && !revived && sim.revive()) {
        revived = true;
        continue;
      }
      break;
    }
    if (sim.phase === 'cardPick') {
      if (o.useDoubleBonus && sim.waveIndex >= 4) sim.doubleWaveBonus();
      if (sim.chooseCard(pickCard(sim, o.skill, brain))) cardsPicked++;
      continue;
    }
    if (sim.phase === 'prep') {
      act(sim, o.skill, brain, coverage);
      sim.startWave();
    }
    if (sim.tick % think === 0) act(sim, o.skill, brain, coverage);
    const before = sim.waveIndex;
    sim.step();
    if (sim.waveIndex > before) waveTimes.push(sim.time);
    if (sim.tick > maxTicks) break;
  }
  return {
    win: sim.phase === 'won', wavesCleared: sim.waveIndex, seconds: Math.round(sim.time), maxTier: sim.stats.maxTier,
    kills: sim.stats.kills, livesLeft: sim.lives, revived, waveTimes, cardsPicked,
    shards: runShards(o.chapter.index, sim.waveIndex, sim.phase === 'won', o.chapter.clearShards, sim.phase === 'won' && !save.chapters[o.chapter.index]?.cleared),
  };
}

// ---------------------------------------------------------------- first-session model

/** Real-time overheads a human adds on top of simulated combat time (seconds). */
export const HUMAN_TIME = {
  /** Fraction of each prep countdown a player waits before starting the wave. */
  prepWait: { expert: 0.4, casual: 0.9 } as Record<BotSkill, number>,
  cardPick: 4,
  /** Menu + result screens between runs. */
  betweenRuns: 12,
};

export interface SessionSample {
  minute: number;
  runs: number;
  wins: number;
  chapter: number;
  wavesCleared: number;
  shards: number;
  metaLevels: number;
}

/**
 * Model a new player's first minutes: play the highest unlocked chapter again
 * and again, spend shards on the cheapest available upgrade after each run.
 * Samples cumulative progress once per real-time minute.
 */
export function runSession(o: { skill: BotSkill; seed: number; minutes: number; chapters: ChapterDef[] }): SessionSample[] {
  const save = defaultSave();
  const samples: SessionSample[] = [];
  let clock = 0;
  let runs = 0;
  let wins = 0;
  let waves = 0;
  let metaLevels = 0;
  const end = o.minutes * 60;
  save.shards += claimDaily(save.daily, '2026-01-01'); // day-1 login reward
  const sample = (upTo: number, partial: { chapter: number; waves: number }) => {
    while (samples.length < o.minutes && (samples.length + 1) * 60 <= upTo) {
      samples.push({ minute: samples.length + 1, runs, wins, chapter: partial.chapter + 1, wavesCleared: waves + partial.waves, shards: save.shards, metaLevels });
    }
  };
  for (let r = 0; clock < end && r < 50; r++) {
    let chapter = 0;
    while (chapter + 1 < o.chapters.length && save.chapters[chapter]?.cleared) chapter++;
    const ch = o.chapters[chapter];
    const res = runBot({ chapter: ch, seed: o.seed + r * 104729, skill: o.skill, save });
    // convert sim time to real time wave by wave
    const prep = (i: number) => (i === 0 ? PREP_FIRST : PREP_NEXT) * HUMAN_TIME.prepWait[o.skill];
    let t = clock;
    let prevSim = 0;
    res.waveTimes.forEach((wt, i) => {
      t += prep(i) + (wt - prevSim) + (i < res.waveTimes.length - 1 || !res.win ? HUMAN_TIME.cardPick : 0);
      prevSim = wt;
      sample(t, { chapter, waves: i + 1 });
    });
    t += Math.max(0, res.seconds - prevSim) + HUMAN_TIME.betweenRuns;
    runs++;
    if (res.win) wins++;
    waves += res.wavesCleared;
    recordRun(save, { chapter, wavesCleared: res.wavesCleared, win: res.win, kills: res.kills, clearShards: ch.clearShards });
    awardAchievements(save);
    metaLevels += buyCheapest(save);
    clock = t;
    sample(clock, { chapter, waves: 0 });
  }
  return samples;
}

/** Spend shards on the cheapest purchasable upgrade until nothing is affordable. Returns levels bought. */
export function buyCheapest(save: SaveData): number {
  let bought = 0;
  for (;;) {
    let best: string | null = null;
    let bestCost = Infinity;
    for (const n of META_NODES) {
      const c = metaCost(save, n.id);
      if (c !== null && c < bestCost && canBuyMeta(save, n.id)) {
        best = n.id;
        bestCost = c;
      }
    }
    if (!best || !buyMeta(save, best)) return bought;
    bought++;
  }
}

/** How many path cells each slot can reach with a typical range. */
function slotCoverage(sim: GameSim): Map<string, number> {
  const path = [...sim.layout.pathCells].map((k) => k.split(',').map(Number));
  const m = new Map<string, number>();
  for (const s of sim.layout.slots) {
    let n = 0;
    for (const [c, r] of path) if ((c - s.col) ** 2 + (r - s.row) ** 2 <= 2.3 * 2.3) n++;
    m.set(cellKey(s), n);
  }
  return m;
}

function act(sim: GameSim, skill: BotSkill, brain: Rng, coverage: Map<string, number>): void {
  // merge first (frees slots), then summon with all gold
  for (let guard = 0; guard < 40; guard++) {
    if (skill === 'casual' && !brain.chance(0.5)) break;
    const pair = findMerge(sim, coverage);
    if (!pair) break;
    sim.merge(pair[0], pair[1]);
  }
  while (sim.gold >= sim.summonCost() && sim.emptySlots().length > 0) {
    const u = sim.summon();
    if (!u) break;
    if (skill === 'expert') relocate(sim, u.id, coverage);
  }
}

function findMerge(sim: GameSim, coverage: Map<string, number>): [number, number] | null {
  const groups = new Map<string, typeof sim.units>();
  for (const u of sim.units) {
    const k = `${u.type}:${u.tier}`;
    const g = groups.get(k) ?? [];
    g.push(u);
    groups.set(k, g);
  }
  let best: [number, number] | null = null;
  let bestTier = Infinity;
  for (const g of groups.values()) {
    if (g.length < 2 || !sim.canMerge(g[0].id, g[1].id)) continue;
    if (g[0].tier >= bestTier) continue;
    g.sort((a, b) => (coverage.get(cellKey(b)) ?? 0) - (coverage.get(cellKey(a)) ?? 0));
    best = [g[g.length - 1].id, g[0].id];
    bestTier = g[0].tier;
  }
  return best;
}

/** Expert bot moves a fresh unit to the best free slot. */
function relocate(sim: GameSim, id: number, coverage: Map<string, number>): void {
  const empty = sim.emptySlots();
  if (empty.length === 0) return;
  let best: Cell = empty[0];
  for (const c of empty) if ((coverage.get(cellKey(c)) ?? 0) > (coverage.get(cellKey(best)) ?? 0)) best = c;
  const u = sim.units.find((x) => x.id === id)!;
  if ((coverage.get(cellKey(best)) ?? 0) > (coverage.get(cellKey(u)) ?? 0)) sim.moveUnit(id, best);
}

function pickCard(sim: GameSim, skill: BotSkill, brain: Rng): string {
  if (skill === 'casual') return brain.pick(sim.offers);
  const counts = new Map<UnitType, number>();
  for (const u of sim.units) counts.set(u.type, (counts.get(u.type) ?? 0) + Math.pow(2, u.tier));
  const top = [...counts.entries()].sort((a, b) => b[1] - a[1])[0]?.[0];
  if (top && sim.offers.includes(`${top}Up`)) return `${top}Up`;
  let best = sim.offers[0];
  for (const id of sim.offers) if (CARD_PRIORITY.indexOf(id) < CARD_PRIORITY.indexOf(best)) best = id;
  return CARD_BY_ID[best] ? best : sim.offers[0];
}

/** Units are defined for every type used by the bot. */
export const BOT_TYPES = Object.keys(UNITS) as UnitType[];
