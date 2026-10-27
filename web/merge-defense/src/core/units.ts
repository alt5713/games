/** Guardian units. Same type + same tier merge into tier + 1 (max 7). */
export type UnitType = 'beat' | 'chord' | 'tempo' | 'spark' | 'echo';
export const UNIT_TYPES: readonly UnitType[] = ['beat', 'chord', 'tempo', 'spark', 'echo'];
export const MAX_TIER = 7;
/** Damage multiplier per tier step. A tier n unit costs 2^(n-1) summons, so growth > 2 rewards merging. */
export const DMG_GROWTH = 2.35;

export interface UnitDef {
  id: UnitType;
  color: number;
  damage: number;
  /** Seconds between attacks. */
  interval: number;
  /** Range in cells. */
  range: number;
  projSpeed: number;
  crit: number;
  critMult: number;
  pierce: number;
  splash?: { radius: number; pct: number };
  slow?: { factor: number; duration: number };
  chain?: { count: number; range: number; falloff: number };
}

export const UNITS: Record<UnitType, UnitDef> = {
  beat: { id: 'beat', color: 0xff5fa2, damage: 8, interval: 0.45, range: 2.3, projSpeed: 11, crit: 0.05, critMult: 2, pierce: 0 },
  chord: { id: 'chord', color: 0x7c8cff, damage: 10, interval: 1.1, range: 2.0, projSpeed: 8, crit: 0.05, critMult: 2, pierce: 0, splash: { radius: 0.9, pct: 0.6 } },
  tempo: { id: 'tempo', color: 0x4fe3c1, damage: 5, interval: 0.9, range: 2.2, projSpeed: 9, crit: 0.05, critMult: 2, pierce: 0, slow: { factor: 0.6, duration: 1.2 } },
  spark: { id: 'spark', color: 0xffc94a, damage: 22, interval: 1.4, range: 2.8, projSpeed: 14, crit: 0.25, critMult: 2.5, pierce: 3 },
  echo: { id: 'echo', color: 0xc77dff, damage: 9, interval: 0.9, range: 2.2, projSpeed: 10, crit: 0.05, critMult: 2, pierce: 0, chain: { count: 2, range: 1.6, falloff: 0.7 } },
};

export interface UnitStats {
  damage: number;
  interval: number;
  range: number;
  projSpeed: number;
  crit: number;
  critMult: number;
  pierce: number;
  splash?: { radius: number; pct: number };
  slow?: { factor: number; duration: number };
  chain?: { count: number; range: number; falloff: number };
}

export function canMergeUnits(a: { type: UnitType; tier: number }, b: { type: UnitType; tier: number }): boolean {
  return a.type === b.type && a.tier === b.tier && a.tier < MAX_TIER;
}

/** Base stats of a unit at a tier, before run modifiers. */
export function baseStats(type: UnitType, tier: number): UnitStats {
  if (tier < 1 || tier > MAX_TIER) throw new Error(`invalid tier ${tier}`);
  const d = UNITS[type];
  const t = tier - 1;
  const stats: UnitStats = {
    damage: d.damage * Math.pow(DMG_GROWTH, t),
    interval: d.interval * Math.pow(0.95, t),
    range: d.range + 0.15 * t,
    projSpeed: d.projSpeed,
    crit: d.crit,
    critMult: d.critMult,
    pierce: d.pierce + t,
  };
  if (d.splash) stats.splash = { radius: d.splash.radius + 0.08 * t, pct: d.splash.pct };
  if (d.slow) stats.slow = { factor: Math.max(0.3, d.slow.factor - 0.04 * t), duration: d.slow.duration + 0.1 * t };
  if (d.chain) stats.chain = { count: d.chain.count + Math.floor(t / 2), range: d.chain.range, falloff: d.chain.falloff };
  return stats;
}

export interface HitInput {
  raw: number;
  armor: number;
  pierce: number;
  crit: boolean;
  critMult: number;
  /** 0..1 damage reduction (e.g. boss shield). */
  shield: number;
  /** Multiplier vs bosses (1 for normal enemies). */
  bossMul: number;
}

/**
 * Damage calculation: crit and boss multipliers first, then flat armor
 * (reduced by pierce, never below 20% of the hit), then shield reduction.
 */
export function computeDamage(h: HitInput): number {
  let d = h.raw * (h.crit ? h.critMult : 1) * h.bossMul;
  const armor = Math.max(0, h.armor - h.pierce);
  d = Math.max(d * 0.2, d - armor);
  d *= 1 - Math.min(0.95, Math.max(0, h.shield));
  return d;
}
