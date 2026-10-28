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
 * Example wave data (40 waves = 4 chapters x 10). Every 10th wave is a boss wave.
 * Values are tuning placeholders validated by scripts/balance-sim.ts.
 */
export const WAVES: WaveDef[] = [
  // Chapter 1 — dawn alley
  w(3.0, 20, g('buzz', 8, 1.0)),
  w(3.96, 22, g('buzz', 10, 0.9)),
  w(5.18, 24, g('buzz', 8, 0.8), g('screech', 6, 0.6, 4)),
  w(7.0, 26, g('buzz', 12, 0.7), g('thud', 2, 2, 6)),
  w(9.33, 28, g('screech', 14, 0.4), g('thud', 3, 1.5, 5)),
  w(12.69, 30, g('buzz', 14, 0.6), g('static', 6, 0.8, 4)),
  w(17.02, 32, g('thud', 6, 1.2), g('screech', 12, 0.4, 3)),
  w(20, 34, g('buzz', 16, 0.5), g('static', 8, 0.7, 3), g('thud', 4, 1.5, 8)),
  w(27, 36, g('screech', 20, 0.3), g('thud', 6, 1.0, 4), g('static', 8, 0.6, 9)),
  w(23, 60, g('bossRoar', 1, 1, 3), g('buzz', 12, 0.8, 0)),
  // Chapter 2 — neon street
  w(2.25, 22, g('buzz', 10, 0.8), g('screech', 4, 0.5, 3)),
  w(3.0, 24, g('static', 8, 0.8), g('buzz', 6, 0.7, 2)),
  w(3.9, 26, g('screech', 16, 0.35), g('thud', 2, 2, 4)),
  w(5.25, 28, g('thud', 5, 1.3), g('static', 8, 0.6, 3)),
  w(8.5, 30, g('buzz', 18, 0.45), g('screech', 10, 0.35, 5)),
  w(11.5, 32, g('static', 14, 0.5), g('thud', 5, 1.2, 4)),
  w(16, 34, g('thud', 8, 1.0), g('screech', 16, 0.3, 4)),
  w(22, 36, g('buzz', 20, 0.4), g('static', 10, 0.5, 4), g('thud', 6, 1.0, 8)),
  w(30.5, 40, g('screech', 24, 0.25), g('thud', 8, 0.9, 4), g('static', 10, 0.5, 9)),
  w(22, 90, g('bossGlitch', 1, 1, 3), g('static', 10, 0.9, 0)),
  // Chapter 3 — storm stage
  w(2.38, 24, g('buzz', 12, 0.7), g('static', 6, 0.7, 3)),
  w(3.13, 26, g('thud', 4, 1.4), g('screech', 10, 0.4, 2)),
  w(4.16, 28, g('static', 14, 0.5), g('buzz', 8, 0.6, 4)),
  w(5.43, 30, g('thud', 8, 1.0), g('static', 8, 0.6, 3)),
  w(7.7, 32, g('screech', 24, 0.28), g('thud', 4, 1.2, 5)),
  w(10.1, 34, g('buzz', 20, 0.4), g('static', 12, 0.5, 3), g('thud', 4, 1.2, 7)),
  w(13.2, 36, g('thud', 10, 0.9), g('screech', 18, 0.3, 4)),
  w(17.1, 40, g('static', 18, 0.4), g('thud', 8, 0.9, 5), g('buzz', 12, 0.4, 9)),
  w(22.5, 44, g('screech', 28, 0.22), g('thud', 10, 0.8, 4), g('static', 14, 0.4, 9)),
  w(6.5, 140, g('bossDiscord', 1, 1, 3), g('thud', 6, 1.5, 0), g('screech', 12, 0.5, 6)),
  // Chapter 4 — aurora rooftop (adds clang: armored, hiss: splits into two screechies)
  w(2.2, 26, g('buzz', 12, 0.6), g('hiss', 4, 1.2, 3)),
  w(2.9, 28, g('clang', 4, 1.6), g('screech', 12, 0.4, 2)),
  w(2.9, 30, g('hiss', 10, 0.7), g('static', 8, 0.6, 4)),
  w(4.6, 32, g('clang', 8, 1.0), g('buzz', 14, 0.45, 3)),
  w(5.9, 34, g('hiss', 14, 0.5), g('thud', 4, 1.3, 5)),
  w(8.7, 36, g('clang', 10, 0.8), g('static', 12, 0.45, 4)),
  w(10.4, 38, g('hiss', 16, 0.45), g('clang', 8, 0.8, 5), g('screech', 10, 0.35, 9)),
  w(13.6, 42, g('thud', 8, 0.9), g('hiss', 14, 0.4, 4), g('clang', 8, 0.7, 9)),
  w(17.8, 46, g('clang', 14, 0.55), g('hiss', 16, 0.35, 4), g('static', 12, 0.4, 10)),
  w(6.8, 180, g('bossHowl', 1, 1, 3), g('clang', 6, 1.4, 0), g('hiss', 10, 0.6, 6)),
];
