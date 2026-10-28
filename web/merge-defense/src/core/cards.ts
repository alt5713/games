import type { RunMods } from './mods';
import type { Rng } from './rng';

export type Rarity = 'common' | 'rare' | 'epic';

/** What a card may change: modifiers plus instant gold/lives. */
export interface CardTarget {
  mods: RunMods;
  gold: number;
  lives: number;
  maxLives: number;
}

export interface CardDef {
  id: string;
  rarity: Rarity;
  maxStacks: number;
  apply: (t: CardTarget) => void;
}

export const RARITY_WEIGHT: Record<Rarity, number> = { common: 60, rare: 30, epic: 10 };

/** 25 roguelite upgrade cards (20 MVP + 5 added with chapter 4). Names/descriptions live in the string table (card.<id>.name/desc). */
export const CARDS: CardDef[] = [
  { id: 'beatUp', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.typeDmg.beat += 0.35) },
  { id: 'chordUp', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.typeDmg.chord += 0.35) },
  { id: 'tempoUp', rarity: 'common', maxStacks: 3, apply: (t) => { t.mods.typeDmg.tempo += 0.35; t.mods.slow += 0.05; } },
  { id: 'sparkUp', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.typeDmg.spark += 0.35) },
  { id: 'echoUp', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.typeDmg.echo += 0.35) },
  { id: 'powerChord', rarity: 'rare', maxStacks: 3, apply: (t) => void (t.mods.dmg += 0.15) },
  { id: 'quickTempo', rarity: 'rare', maxStacks: 3, apply: (t) => void (t.mods.atkSpeed += 0.12) },
  { id: 'wideStage', rarity: 'common', maxStacks: 2, apply: (t) => void (t.mods.range += 0.1) },
  { id: 'sharpNote', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.critChance += 0.08) },
  { id: 'encore', rarity: 'rare', maxStacks: 2, apply: (t) => void (t.mods.critMult += 0.5) },
  { id: 'discount', rarity: 'rare', maxStacks: 2, apply: (t) => void (t.mods.summonCost *= 0.85) },
  { id: 'tipJar', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.killGold += 0.25) },
  { id: 'sponsor', rarity: 'common', maxStacks: 3, apply: (t) => void (t.mods.waveGold += 15) },
  { id: 'jackpot', rarity: 'common', maxStacks: 5, apply: (t) => void (t.gold += 120) },
  { id: 'secondWind', rarity: 'common', maxStacks: 3, apply: (t) => { t.maxLives += 5; t.lives += 5; } },
  { id: 'luckyStar', rarity: 'rare', maxStacks: 2, apply: (t) => void (t.mods.luckySummon += 0.12) },
  { id: 'harmonyBonus', rarity: 'common', maxStacks: 2, apply: (t) => void (t.mods.mergeGold += 4) },
  { id: 'piercing', rarity: 'rare', maxStacks: 2, apply: (t) => void (t.mods.pierce += 3) },
  { id: 'bigSplash', rarity: 'common', maxStacks: 2, apply: (t) => void (t.mods.splash += 0.3) },
  { id: 'bossHunter', rarity: 'epic', maxStacks: 2, apply: (t) => void (t.mods.bossDmg += 0.4) },
  { id: 'chainReaction', rarity: 'rare', maxStacks: 2, apply: (t) => void (t.mods.chain += 1) },
  { id: 'longNote', rarity: 'common', maxStacks: 2, apply: (t) => void (t.mods.slow += 0.1) },
  { id: 'headliner', rarity: 'rare', maxStacks: 2, apply: (t) => void (t.mods.highTierDmg += 0.3) },
  { id: 'savings', rarity: 'common', maxStacks: 2, apply: (t) => void (t.mods.interest += 0.1) },
  { id: 'goldenMic', rarity: 'epic', maxStacks: 1, apply: (t) => { t.mods.dmg += 0.1; t.mods.critMult += 0.25; } },
];

export const CARD_BY_ID: Record<string, CardDef> = Object.fromEntries(CARDS.map((c) => [c.id, c]));

/** Pick `n` distinct cards (weighted by rarity) that have not hit their stack limit. */
export function offerCards(rng: Rng, taken: Record<string, number>, n = 3): string[] {
  const pool = CARDS.filter((c) => (taken[c.id] ?? 0) < c.maxStacks);
  const out: string[] = [];
  while (out.length < n && pool.length > 0) {
    const total = pool.reduce((s, c) => s + RARITY_WEIGHT[c.rarity], 0);
    let roll = rng.next() * total;
    let idx = 0;
    for (; idx < pool.length - 1; idx++) {
      roll -= RARITY_WEIGHT[pool[idx].rarity];
      if (roll < 0) break;
    }
    out.push(pool[idx].id);
    pool.splice(idx, 1);
  }
  return out;
}
