import { defaultMods, type RunMods } from './mods';
import type { SaveData } from './save';

/** Permanent upgrade tree ("constellation"). Paid only with star shards earned by playing. */
export interface MetaEffects {
  mods: RunMods;
  startGold: number;
  startLives: number;
  rerolls: number;
  cardChoices: number;
}

export interface MetaNode {
  id: string;
  maxLevel: number;
  baseCost: number;
  costStep: number;
  requires?: string;
  /** Layout position on the 540x960 meta screen. */
  x: number;
  y: number;
  apply: (level: number, fx: MetaEffects) => void;
}

export const META_NODES: MetaNode[] = [
  { id: 'startGold', maxLevel: 5, baseCost: 10, costStep: 10, x: 170, y: 230, apply: (l, f) => void (f.startGold += 10 * l) },
  { id: 'startLives', maxLevel: 3, baseCost: 10, costStep: 10, x: 370, y: 230, apply: (l, f) => void (f.startLives += 2 * l) },
  { id: 'dmg', maxLevel: 5, baseCost: 20, costStep: 15, requires: 'startGold', x: 90, y: 360, apply: (l, f) => void (f.mods.dmg += 0.03 * l) },
  { id: 'summonCost', maxLevel: 3, baseCost: 20, costStep: 15, requires: 'startGold', x: 250, y: 360, apply: (l, f) => void (f.mods.summonCost *= 1 - 0.03 * l) },
  { id: 'killGold', maxLevel: 3, baseCost: 20, costStep: 15, requires: 'startLives', x: 420, y: 360, apply: (l, f) => void (f.mods.killGold += 0.04 * l) },
  { id: 'atkSpeed', maxLevel: 5, baseCost: 30, costStep: 20, requires: 'dmg', x: 90, y: 490, apply: (l, f) => void (f.mods.atkSpeed += 0.02 * l) },
  { id: 'crit', maxLevel: 3, baseCost: 30, costStep: 20, requires: 'dmg', x: 250, y: 490, apply: (l, f) => void (f.mods.critChance += 0.02 * l) },
  { id: 'reroll', maxLevel: 2, baseCost: 40, costStep: 40, requires: 'killGold', x: 420, y: 490, apply: (l, f) => void (f.rerolls += l) },
  { id: 'bossDmg', maxLevel: 3, baseCost: 40, costStep: 25, requires: 'atkSpeed', x: 90, y: 620, apply: (l, f) => void (f.mods.bossDmg += 0.06 * l) },
  { id: 'lucky', maxLevel: 3, baseCost: 40, costStep: 25, requires: 'crit', x: 250, y: 620, apply: (l, f) => void (f.mods.luckySummon += 0.03 * l) },
  { id: 'fourthCard', maxLevel: 1, baseCost: 120, costStep: 0, requires: 'reroll', x: 420, y: 620, apply: (l, f) => void (f.cardChoices += l) },
];

export const META_BY_ID: Record<string, MetaNode> = Object.fromEntries(META_NODES.map((n) => [n.id, n]));

export function metaLevel(save: SaveData, id: string): number {
  return Math.max(0, Math.min(META_BY_ID[id]?.maxLevel ?? 0, save.meta[id] ?? 0));
}

/** Shard cost for the next level, or null when maxed. */
export function metaCost(save: SaveData, id: string): number | null {
  const n = META_BY_ID[id];
  const lvl = metaLevel(save, id);
  if (!n || lvl >= n.maxLevel) return null;
  return n.baseCost + n.costStep * lvl;
}

export function canBuyMeta(save: SaveData, id: string): boolean {
  const n = META_BY_ID[id];
  const cost = metaCost(save, id);
  if (!n || cost === null) return false;
  if (n.requires && metaLevel(save, n.requires) < 1) return false;
  return save.shards >= cost;
}

export function buyMeta(save: SaveData, id: string): boolean {
  if (!canBuyMeta(save, id)) return false;
  save.shards -= metaCost(save, id)!;
  save.meta[id] = metaLevel(save, id) + 1;
  return true;
}

export function metaEffects(save: SaveData, startGold: number, startLives: number): MetaEffects {
  const fx: MetaEffects = { mods: defaultMods(), startGold, startLives, rerolls: 0, cardChoices: 3 };
  for (const n of META_NODES) {
    const l = metaLevel(save, n.id);
    if (l > 0) n.apply(l, fx);
  }
  return fx;
}

/** Shards awarded for a run. Every cleared wave pays; a first clear pays a bonus. */
export function runShards(chapterIndex: number, wavesCleared: number, win: boolean, clearShards: number, firstClear: boolean): number {
  let s = wavesCleared * (2 + chapterIndex);
  if (win) s += clearShards;
  if (win && firstClear) s += 20;
  return s;
}

export interface RunRecord {
  chapter: number;
  wavesCleared: number;
  win: boolean;
  kills: number;
  clearShards: number;
  merges?: number;
  maxTier?: number;
  bossKills?: number;
  leaks?: number;
}

/** Apply a finished run to the save. Returns shards earned (achievement rewards are separate). */
export function recordRun(save: SaveData, r: RunRecord): number {
  const ch = save.chapters[r.chapter];
  const firstClear = r.win && !ch.cleared;
  const shards = runShards(r.chapter, r.wavesCleared, r.win, r.clearShards, firstClear);
  save.shards += shards;
  ch.bestWave = Math.max(ch.bestWave, r.wavesCleared);
  if (r.win) ch.cleared = true;
  save.stats.runs++;
  if (r.win) save.stats.wins++;
  save.stats.kills += r.kills;
  save.stats.merges += r.merges ?? 0;
  save.stats.maxTier = Math.max(save.stats.maxTier, r.maxTier ?? 0);
  save.stats.bossKills += r.bossKills ?? 0;
  if (r.win && r.leaks === 0) save.stats.perfectClears++;
  return shards;
}
