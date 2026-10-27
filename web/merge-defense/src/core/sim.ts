import { ENEMIES, type EnemyId } from './enemies';
import { positionAt, type Layout } from './grid';
import { Rng } from './rng';
import { spawnSchedule, type SpawnEvent, type WaveDef } from './waves';

/** Fixed simulation step. Rendering never changes simulation results. */
export const TICK_RATE = 60;
export const DT = 1 / TICK_RATE;

export type Phase = 'prep' | 'wave' | 'won' | 'lost';

export interface Enemy {
  id: number;
  def: EnemyId;
  hp: number;
  maxHp: number;
  dist: number;
  x: number;
  y: number;
  armor: number;
  slowFactor: number;
  slowUntil: number;
  abilityTimer: number;
  shieldUntil: number;
  alive: boolean;
}

export type SimEvent =
  | { type: 'spawn'; enemyId: number }
  | { type: 'leak'; enemyId: number; lives: number }
  | { type: 'waveStart'; wave: number }
  | { type: 'waveClear'; wave: number; bonus: number }
  | { type: 'won' }
  | { type: 'lost' };

export interface SimConfig {
  seed: number;
  layout: Layout;
  waves: WaveDef[];
  startLives?: number;
  startGold?: number;
}

export class GameSim {
  readonly rng: Rng;
  readonly layout: Layout;
  readonly waves: WaveDef[];
  tick = 0;
  phase: Phase = 'prep';
  /** Index of the current (or next) wave. */
  waveIndex = 0;
  waveTime = 0;
  lives: number;
  gold: number;
  enemies: Enemy[] = [];
  events: SimEvent[] = [];
  private schedule: SpawnEvent[] = [];
  private nextSpawn = 0;
  private nextId = 1;

  constructor(cfg: SimConfig) {
    this.rng = new Rng(cfg.seed);
    this.layout = cfg.layout;
    this.waves = cfg.waves;
    this.lives = cfg.startLives ?? 20;
    this.gold = cfg.startGold ?? 0;
  }

  get time(): number {
    return this.tick * DT;
  }

  startWave(): boolean {
    if (this.phase !== 'prep' || this.waveIndex >= this.waves.length) return false;
    this.phase = 'wave';
    this.waveTime = 0;
    this.schedule = spawnSchedule(this.waves[this.waveIndex]);
    this.nextSpawn = 0;
    this.events.push({ type: 'waveStart', wave: this.waveIndex + 1 });
    return true;
  }

  spawnEnemy(def: EnemyId, hpMul: number, dist = 0): Enemy {
    const d = ENEMIES[def];
    const p = positionAt(this.layout, dist);
    const e: Enemy = {
      id: this.nextId++, def, hp: d.hp * hpMul, maxHp: d.hp * hpMul, dist, x: p.x, y: p.y,
      armor: d.armor, slowFactor: 1, slowUntil: 0, abilityTimer: 0, shieldUntil: 0, alive: true,
    };
    this.enemies.push(e);
    this.events.push({ type: 'spawn', enemyId: e.id });
    return e;
  }

  step(): void {
    if (this.phase === 'won' || this.phase === 'lost') return;
    this.tick++;
    if (this.phase === 'wave') {
      this.waveTime += DT;
      this.spawnDue();
    }
    this.moveEnemies();
    this.enemies = this.enemies.filter((e) => e.alive);
    if (this.phase === 'wave') this.checkWaveEnd();
  }

  private spawnDue(): void {
    const wave = this.waves[this.waveIndex];
    while (this.nextSpawn < this.schedule.length && this.schedule[this.nextSpawn].at <= this.waveTime) {
      this.spawnEnemy(this.schedule[this.nextSpawn].enemy, wave.hpMul);
      this.nextSpawn++;
    }
  }

  private moveEnemies(): void {
    const now = this.time;
    for (const e of this.enemies) {
      if (!e.alive) continue;
      const def = ENEMIES[e.def];
      const slow = now < e.slowUntil ? e.slowFactor : 1;
      e.dist += def.speed * slow * DT;
      if (e.dist >= this.layout.length) {
        e.alive = false;
        this.lives = Math.max(0, this.lives - def.livesCost);
        this.events.push({ type: 'leak', enemyId: e.id, lives: this.lives });
        if (this.lives <= 0) {
          this.phase = 'lost';
          this.events.push({ type: 'lost' });
          return;
        }
        continue;
      }
      const p = positionAt(this.layout, e.dist);
      e.x = p.x;
      e.y = p.y;
    }
  }

  private checkWaveEnd(): void {
    if (this.nextSpawn < this.schedule.length || this.enemies.length > 0) return;
    const wave = this.waves[this.waveIndex];
    this.gold += wave.bonus;
    this.events.push({ type: 'waveClear', wave: this.waveIndex + 1, bonus: wave.bonus });
    this.waveIndex++;
    if (this.waveIndex >= this.waves.length) {
      this.phase = 'won';
      this.events.push({ type: 'won' });
    } else {
      this.phase = 'prep';
    }
  }

  drainEvents(): SimEvent[] {
    const ev = this.events;
    this.events = [];
    return ev;
  }
}
