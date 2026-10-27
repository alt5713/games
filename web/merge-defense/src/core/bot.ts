import { CARD_BY_ID } from './cards';
import type { ChapterDef } from './chapters';
import { cellKey, type Cell } from './grid';
import { metaEffects } from './meta';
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
}

const CARD_PRIORITY = [
  'powerChord', 'quickTempo', 'bossHunter', 'discount', 'luckyStar', 'encore', 'piercing', 'sharpNote',
  'beatUp', 'sparkUp', 'chordUp', 'echoUp', 'tempoUp', 'jackpot', 'tipJar', 'sponsor', 'wideStage',
  'harmonyBonus', 'bigSplash', 'secondWind',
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
      sim.chooseCard(pickCard(sim, o.skill, brain));
      continue;
    }
    if (sim.phase === 'prep') {
      act(sim, o.skill, brain, coverage);
      sim.startWave();
    }
    if (sim.tick % think === 0) act(sim, o.skill, brain, coverage);
    sim.step();
    if (sim.tick > maxTicks) break;
  }
  return {
    win: sim.phase === 'won', wavesCleared: sim.waveIndex, seconds: Math.round(sim.time), maxTier: sim.stats.maxTier,
    kills: sim.stats.kills, livesLeft: sim.lives, revived,
  };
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
