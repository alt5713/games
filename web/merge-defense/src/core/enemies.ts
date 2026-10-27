/** Original "noise monster" roster. Speeds are cells/second. */
export type EnemyId = 'buzz' | 'screech' | 'thud' | 'static' | 'bossRoar' | 'bossGlitch' | 'bossDiscord';

export interface EnemyDef {
  id: EnemyId;
  hp: number;
  speed: number;
  armor: number;
  gold: number;
  livesCost: number;
  /** 0..1; fraction of slow that is ignored. */
  slowResist: number;
  radius: number;
  color: number;
  boss?: boolean;
  /** Boss ability. */
  ability?: { kind: 'spawn'; every: number; spawn: EnemyId; count: number } | { kind: 'shield'; every: number; duration: number; reduction: number };
}

export const ENEMIES: Record<EnemyId, EnemyDef> = {
  buzz: { id: 'buzz', hp: 30, speed: 1.1, armor: 0, gold: 3, livesCost: 1, slowResist: 0, radius: 0.28, color: 0xff6b8b },
  screech: { id: 'screech', hp: 18, speed: 2.0, armor: 0, gold: 2, livesCost: 1, slowResist: 0, radius: 0.22, color: 0xffd166 },
  thud: { id: 'thud', hp: 95, speed: 0.75, armor: 3, gold: 6, livesCost: 2, slowResist: 0.2, radius: 0.36, color: 0x8d6bff },
  static: { id: 'static', hp: 50, speed: 1.3, armor: 1, gold: 4, livesCost: 1, slowResist: 0.6, radius: 0.27, color: 0x5ce1e6 },
  bossRoar: { id: 'bossRoar', hp: 1500, speed: 0.55, armor: 4, gold: 60, livesCost: 10, slowResist: 0.5, radius: 0.48, color: 0xff3d6e, boss: true },
  bossGlitch: {
    id: 'bossGlitch', hp: 3200, speed: 0.6, armor: 6, gold: 90, livesCost: 10, slowResist: 0.5, radius: 0.48, color: 0x3dffb0, boss: true,
    ability: { kind: 'spawn', every: 4, spawn: 'screech', count: 2 },
  },
  bossDiscord: {
    id: 'bossDiscord', hp: 7000, speed: 0.5, armor: 8, gold: 140, livesCost: 20, slowResist: 0.6, radius: 0.5, color: 0xffa13d, boss: true,
    ability: { kind: 'shield', every: 6, duration: 2, reduction: 0.7 },
  },
};
