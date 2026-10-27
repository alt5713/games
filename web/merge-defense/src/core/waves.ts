import type { EnemyId } from './enemies';

export interface SpawnGroup {
  enemy: EnemyId;
  count: number;
  /** Seconds between spawns in this group. */
  interval: number;
  /** Seconds after wave start before this group begins. */
  delay: number;
}

export interface WaveDef {
  groups: SpawnGroup[];
  /** HP multiplier applied to every enemy in the wave. */
  hpMul: number;
  /** Gold granted on clearing the wave. */
  bonus: number;
}

export interface SpawnEvent {
  at: number;
  enemy: EnemyId;
}

/** Flatten a wave into a time-sorted spawn list. Stable for equal times. */
export function spawnSchedule(wave: WaveDef): SpawnEvent[] {
  const out: SpawnEvent[] = [];
  for (const g of wave.groups) {
    for (let i = 0; i < g.count; i++) out.push({ at: g.delay + i * g.interval, enemy: g.enemy });
  }
  return out.map((e, i) => ({ e, i })).sort((a, b) => a.e.at - b.e.at || a.i - b.i).map((x) => x.e);
}

const g = (enemy: EnemyId, count: number, interval: number, delay = 0): SpawnGroup => ({ enemy, count, interval, delay });
const w = (hpMul: number, bonus: number, ...groups: SpawnGroup[]): WaveDef => ({ hpMul, bonus, groups });

/**
 * Example wave data (30 waves = 3 chapters x 10). Every 10th wave is a boss wave.
 * Values are tuning placeholders validated by scripts/balance-sim.ts.
 */
export const WAVES: WaveDef[] = [
  // Chapter 1 — dawn alley
  w(1.0, 20, g('buzz', 8, 1.0)),
  w(1.1, 22, g('buzz', 10, 0.9)),
  w(1.2, 24, g('buzz', 8, 0.8), g('screech', 6, 0.6, 4)),
  w(1.35, 26, g('buzz', 12, 0.7), g('thud', 2, 2, 6)),
  w(1.5, 28, g('screech', 14, 0.4), g('thud', 3, 1.5, 5)),
  w(1.7, 30, g('buzz', 14, 0.6), g('static', 6, 0.8, 4)),
  w(1.9, 32, g('thud', 6, 1.2), g('screech', 12, 0.4, 3)),
  w(2.1, 34, g('buzz', 16, 0.5), g('static', 8, 0.7, 3), g('thud', 4, 1.5, 8)),
  w(2.4, 36, g('screech', 20, 0.3), g('thud', 6, 1.0, 4), g('static', 8, 0.6, 9)),
  w(1.0, 60, g('bossRoar', 1, 1, 3), g('buzz', 12, 0.8, 0)),
  // Chapter 2 — neon street
  w(1.2, 22, g('buzz', 10, 0.8), g('screech', 4, 0.5, 3)),
  w(1.35, 24, g('static', 8, 0.8), g('buzz', 6, 0.7, 2)),
  w(1.5, 26, g('screech', 16, 0.35), g('thud', 2, 2, 4)),
  w(1.7, 28, g('thud', 5, 1.3), g('static', 8, 0.6, 3)),
  w(1.95, 30, g('buzz', 18, 0.45), g('screech', 10, 0.35, 5)),
  w(2.2, 32, g('static', 14, 0.5), g('thud', 5, 1.2, 4)),
  w(2.5, 34, g('thud', 8, 1.0), g('screech', 16, 0.3, 4)),
  w(2.8, 36, g('buzz', 20, 0.4), g('static', 10, 0.5, 4), g('thud', 6, 1.0, 8)),
  w(3.2, 40, g('screech', 24, 0.25), g('thud', 8, 0.9, 4), g('static', 10, 0.5, 9)),
  w(1.0, 90, g('bossGlitch', 1, 1, 3), g('static', 10, 0.9, 0)),
  // Chapter 3 — storm stage
  w(1.4, 24, g('buzz', 12, 0.7), g('static', 6, 0.7, 3)),
  w(1.6, 26, g('thud', 4, 1.4), g('screech', 10, 0.4, 2)),
  w(1.85, 28, g('static', 14, 0.5), g('buzz', 8, 0.6, 4)),
  w(2.1, 30, g('thud', 8, 1.0), g('static', 8, 0.6, 3)),
  w(2.4, 32, g('screech', 24, 0.28), g('thud', 4, 1.2, 5)),
  w(2.75, 34, g('buzz', 20, 0.4), g('static', 12, 0.5, 3), g('thud', 4, 1.2, 7)),
  w(3.1, 36, g('thud', 10, 0.9), g('screech', 18, 0.3, 4)),
  w(3.5, 40, g('static', 18, 0.4), g('thud', 8, 0.9, 5), g('buzz', 12, 0.4, 9)),
  w(4.0, 44, g('screech', 28, 0.22), g('thud', 10, 0.8, 4), g('static', 14, 0.4, 9)),
  w(1.0, 140, g('bossDiscord', 1, 1, 3), g('thud', 6, 1.5, 0), g('screech', 12, 0.5, 6)),
];
