import type { UnitType } from './units';

/** Run-wide modifiers from roguelite cards and the permanent upgrade tree. */
export interface RunMods {
  typeDmg: Record<UnitType, number>;
  dmg: number;
  atkSpeed: number;
  range: number;
  critChance: number;
  critMult: number;
  summonCost: number;
  killGold: number;
  waveGold: number;
  luckySummon: number;
  pierce: number;
  splash: number;
  bossDmg: number;
  slow: number;
  chain: number;
  mergeGold: number;
  /** Extra damage multiplier for units of tier >= HIGH_TIER (0 = none). */
  highTierDmg: number;
  /** Wave clear pays this fraction of held gold (capped by INTEREST_CAP per 0.1). */
  interest: number;
}

export const HIGH_TIER = 4;
/** Interest cap: 30 gold per 0.1 of interest. */
export const INTEREST_CAP = 300;

export function defaultMods(): RunMods {
  return {
    typeDmg: { beat: 1, chord: 1, tempo: 1, spark: 1, echo: 1 },
    dmg: 1,
    atkSpeed: 1,
    range: 1,
    critChance: 0,
    critMult: 0,
    summonCost: 1,
    killGold: 1,
    waveGold: 0,
    luckySummon: 0,
    pierce: 0,
    splash: 1,
    bossDmg: 1,
    slow: 0,
    chain: 0,
    mergeGold: 0,
    highTierDmg: 0,
    interest: 0,
  };
}
