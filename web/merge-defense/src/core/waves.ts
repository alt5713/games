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
