import { CARD_BY_ID, offerCards } from './cards';
import { ENEMIES, type EnemyId } from './enemies';
import { cellKey, positionAt, type Cell, type Layout } from './grid';
import { defaultMods, HIGH_TIER, INTEREST_CAP, type RunMods } from './mods';
import { Rng } from './rng';
import { baseStats, canMergeUnits, computeDamage, MAX_TIER, UNIT_TYPES, type UnitStats, type UnitType } from './units';
import { spawnSchedule, type SpawnEvent, type WaveDef } from './waves';

/** Fixed simulation step. Rendering never changes simulation results. */
export const TICK_RATE = 60;
export const DT = 1 / TICK_RATE;
export const SUMMON_BASE = 10;
export const SUMMON_STEP = 1;
/** Kill gold grows with the wave number so later merges stay affordable. */
export const KILL_GOLD_WAVE_GROWTH = 0.15;
export const REVIVE_LIVES = 10;
export const REVIVE_PUSHBACK = 4;
/** Revive shockwave: fraction of max HP removed from every enemy on the board. */
export const REVIVE_SHOCK = 0.25;
/** Bosses take a smaller shock so a revive ad does not decide boss fights on its own (balance phase 4). */
export const REVIVE_SHOCK_BOSS = 0.08;
/** Rewarded "double wave bonus" uses per run (limits ad fatigue and ad dependence). */
export const MAX_DOUBLE_BONUS = 3;

export type Phase = 'prep' | 'wave' | 'cardPick' | 'won' | 'lost';
export type DropResult = 'merge' | 'move' | 'same' | 'mismatch' | 'invalid' | 'blocked';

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
  hasteUntil: number;
  alive: boolean;
}

export interface Unit {
  id: number;
  type: UnitType;
  tier: number;
  col: number;
  row: number;
  cooldown: number;
  stats: UnitStats;
}

export interface Projectile {
  id: number;
  unitId: number;
  type: UnitType;
  x: number;
  y: number;
  targetId: number;
  speed: number;
  damage: number;
  crit: boolean;
  pierce: number;
  alive: boolean;
}

export type SimEvent =
  | { type: 'spawn'; enemyId: number }
  | { type: 'leak'; enemyId: number; lives: number }
  | { type: 'waveStart'; wave: number }
  | { type: 'waveClear'; wave: number; bonus: number; interest: number }
  | { type: 'summon'; unitId: number }
  | { type: 'merge'; unitId: number; tier: number }
  | { type: 'shoot'; unitId: number; projId: number }
  | { type: 'hit'; enemyId: number; x: number; y: number; damage: number; crit: boolean; unitType: UnitType }
  | { type: 'chain'; fromX: number; fromY: number; toX: number; toY: number }
  | { type: 'kill'; enemyId: number; def: EnemyId; x: number; y: number; gold: number; boss: boolean }
  | { type: 'bossAbility'; enemyId: number; kind: string }
  | { type: 'cards'; offers: string[] }
  | { type: 'cardPicked'; id: string }
  | { type: 'revive' }
  | { type: 'won' }
  | { type: 'lost' };

export interface SimConfig {
  seed: number;
  layout: Layout;
  waves: WaveDef[];
  startLives?: number;
  startGold?: number;
  mods?: RunMods;
}

export interface RunStats {
  kills: number;
  leaks: number;
  summons: number;
  merges: number;
  maxTier: number;
  damage: number;
  goldEarned: number;
  bossKills: number;
}

export class GameSim {
  readonly rng: Rng;
  readonly layout: Layout;
  readonly waves: WaveDef[];
  mods: RunMods;
  tick = 0;
  phase: Phase = 'prep';
  /** Index of the current (or next) wave. */
  waveIndex = 0;
  waveTime = 0;
  lives: number;
  maxLives: number;
  gold: number;
  enemies: Enemy[] = [];
  units: Unit[] = [];
  projectiles: Projectile[] = [];
  events: SimEvent[] = [];
  stats: RunStats = { kills: 0, leaks: 0, summons: 0, merges: 0, maxTier: 0, damage: 0, goldEarned: 0, bossKills: 0 };
  /** Unit types the next summons must use (first-play tutorial). */
  forcedSummons: UnitType[] = [];
  /** Cards taken this run, by id -> stack count. */
  cards: Record<string, number> = {};
  offers: string[] = [];
  /** Number of choices offered after each wave. */
  cardChoices = 3;
  rerolls = 0;
  revives = 0;
  lastWaveBonus = 0;
  bonusDoubled = false;
  doubleBonusUses = 0;
  /** Speed multiplier of the active haste (set by the boss that cast it). */
  private hasteFactor = 1;
  private pendingSpawns: { def: EnemyId; dist: number }[] = [];
  private schedule: SpawnEvent[] = [];
  private nextSpawn = 0;
  private nextId = 1;

  constructor(cfg: SimConfig) {
    this.rng = new Rng(cfg.seed);
    this.layout = cfg.layout;
    this.waves = cfg.waves;
    this.lives = cfg.startLives ?? 20;
    this.maxLives = this.lives;
    this.gold = cfg.startGold ?? 0;
    this.mods = cfg.mods ?? defaultMods();
  }

  get time(): number {
    return this.tick * DT;
  }

  get over(): boolean {
    return this.phase === 'won' || this.phase === 'lost';
  }

  // ---------------------------------------------------------------- waves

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
      armor: d.armor, slowFactor: 1, slowUntil: 0, abilityTimer: 0, shieldUntil: 0, hasteUntil: 0, alive: true,
    };
    this.enemies.push(e);
    this.events.push({ type: 'spawn', enemyId: e.id });
    return e;
  }

  // ---------------------------------------------------------------- units

  summonCost(): number {
    return Math.max(1, Math.round((SUMMON_BASE + SUMMON_STEP * this.stats.summons) * this.mods.summonCost));
  }

  emptySlots(): Cell[] {
    const used = new Set(this.units.map((u) => cellKey(u)));
    return this.layout.slots.filter((s) => !used.has(cellKey(s)));
  }

  unitAt(cell: Cell): Unit | undefined {
    return this.units.find((u) => u.col === cell.col && u.row === cell.row);
  }

  /** Pay gold and place a random tier-1 unit (tier 2 on a lucky roll) on a random empty slot. */
  summon(): Unit | null {
    if (this.over) return null;
    const cost = this.summonCost();
    const empty = this.emptySlots();
    if (this.gold < cost || empty.length === 0) return null;
    this.gold -= cost;
    this.stats.summons++;
    const cell = this.rng.pick(empty);
    const forced = this.forcedSummons.shift();
    const type = forced ?? this.rng.pick(UNIT_TYPES);
    const tier = !forced && this.rng.chance(this.mods.luckySummon) ? 2 : 1;
    const u = this.placeUnit(type, tier, cell);
    this.events.push({ type: 'summon', unitId: u.id });
    return u;
  }

  /** Place a unit directly (starter units, tests). Throws if the cell is not a free slot. */
  placeUnit(type: UnitType, tier: number, cell: Cell): Unit {
    if (!this.layout.slots.some((s) => s.col === cell.col && s.row === cell.row)) throw new Error('not a slot');
    if (this.unitAt(cell)) throw new Error('slot occupied');
    const u: Unit = { id: this.nextId++, type, tier, col: cell.col, row: cell.row, cooldown: 0, stats: this.statsFor(type, tier) };
    this.units.push(u);
    this.stats.maxTier = Math.max(this.stats.maxTier, tier);
    return u;
  }

  canMerge(fromId: number, toId: number): boolean {
    if (fromId === toId) return false;
    const a = this.units.find((u) => u.id === fromId);
    const b = this.units.find((u) => u.id === toId);
    return !!a && !!b && canMergeUnits(a, b);
  }

  /** Merge unit `fromId` into `toId`. The result keeps `toId`'s slot. */
  merge(fromId: number, toId: number): Unit | null {
    if (this.over || !this.canMerge(fromId, toId)) return null;
    const b = this.units.find((u) => u.id === toId)!;
    this.units = this.units.filter((u) => u.id !== fromId);
    b.tier = Math.min(MAX_TIER, b.tier + 1);
    b.stats = this.statsFor(b.type, b.tier);
    b.cooldown = Math.min(b.cooldown, b.stats.interval);
    this.stats.merges++;
    this.stats.maxTier = Math.max(this.stats.maxTier, b.tier);
    if (this.mods.mergeGold > 0) this.addGold(this.mods.mergeGold);
    this.events.push({ type: 'merge', unitId: b.id, tier: b.tier });
    return b;
  }

  /**
   * Resolve a drag-and-drop of a unit onto a board cell:
   * same unit/cell -> nothing, matching unit -> merge, other unit -> rejected,
   * empty slot -> move, path/outside -> rejected.
   */
  dropUnit(unitId: number, cell: Cell): DropResult {
    const u = this.units.find((x) => x.id === unitId);
    if (!u || this.over) return 'blocked';
    const target = this.unitAt(cell);
    if (target?.id === unitId) return 'same';
    if (target) return this.merge(unitId, target.id) ? 'merge' : 'mismatch';
    return this.moveUnit(unitId, cell) ? 'move' : 'invalid';
  }

  /** Move a unit to an empty slot. */
  moveUnit(id: number, cell: Cell): boolean {
    const u = this.units.find((x) => x.id === id);
    if (!u || this.over || this.unitAt(cell)) return false;
    if (!this.layout.slots.some((s) => s.col === cell.col && s.row === cell.row)) return false;
    u.col = cell.col;
    u.row = cell.row;
    return true;
  }

  /** Effective stats with run modifiers applied. */
  statsFor(type: UnitType, tier: number): UnitStats {
    const m = this.mods;
    const s = baseStats(type, tier);
    s.damage *= m.dmg * m.typeDmg[type] * (tier >= HIGH_TIER ? 1 + m.highTierDmg : 1);
    s.interval /= m.atkSpeed;
    s.range *= m.range;
    s.crit = Math.min(1, s.crit + m.critChance);
    s.critMult += m.critMult;
    s.pierce += m.pierce;
    if (s.splash) s.splash.radius *= m.splash;
    if (s.slow) s.slow.factor = Math.max(0.25, s.slow.factor - m.slow);
    if (s.chain) s.chain.count += m.chain;
    return s;
  }

  /** Recompute cached unit stats after modifiers change. */
  refreshStats(): void {
    for (const u of this.units) u.stats = this.statsFor(u.type, u.tier);
  }

  addGold(n: number): void {
    this.gold += n;
    this.stats.goldEarned += n;
  }

  // ---------------------------------------------------------------- tick

  step(): void {
    if (this.over) return;
    this.tick++;
    if (this.phase === 'wave') {
      this.waveTime += DT;
      this.spawnDue();
    }
    this.moveEnemies();
    if (this.over) return;
    this.unitsAttack();
    this.moveProjectiles();
    this.enemies = this.enemies.filter((e) => e.alive);
    this.projectiles = this.projectiles.filter((p) => p.alive);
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
    const count = this.enemies.length;
    for (let i = 0; i < count; i++) {
      const e = this.enemies[i];
      if (!e.alive) continue;
      const def = ENEMIES[e.def];
      if (def.ability) this.bossAbility(e);
      const slow = now < e.slowUntil ? 1 - (1 - e.slowFactor) * (1 - def.slowResist) : 1;
      const haste = now < e.hasteUntil && def.ability?.kind !== 'haste' ? this.hasteFactor : 1;
      e.dist += def.speed * slow * haste * DT;
      if (e.dist >= this.layout.length) {
        this.stats.leaks++;
        this.lives = Math.max(0, this.lives - def.livesCost);
        this.events.push({ type: 'leak', enemyId: e.id, lives: this.lives });
        if (this.lives <= 0) {
          // The enemy that ended the run stays on the board, so a revive has to deal with it.
          e.dist = this.layout.length - 0.01;
          this.phase = 'lost';
          this.events.push({ type: 'lost' });
          return;
        }
        e.alive = false;
        continue;
      }
      const p = positionAt(this.layout, e.dist);
      e.x = p.x;
      e.y = p.y;
    }
  }

  private bossAbility(e: Enemy): void {
    const ab = ENEMIES[e.def].ability!;
    e.abilityTimer += DT;
    if (e.abilityTimer < ab.every) return;
    e.abilityTimer -= ab.every;
    if (ab.kind === 'spawn') {
      const hpMul = this.waves[Math.min(this.waveIndex, this.waves.length - 1)].hpMul;
      for (let i = 0; i < ab.count; i++) this.spawnEnemy(ab.spawn, hpMul, Math.max(0, e.dist - 0.3 * (i + 1)));
    } else if (ab.kind === 'haste') {
      this.hasteFactor = ab.factor;
      for (const o of this.enemies) if (o.alive) o.hasteUntil = this.time + ab.duration;
    } else {
      e.shieldUntil = this.time + ab.duration;
    }
    this.events.push({ type: 'bossAbility', enemyId: e.id, kind: ab.kind });
  }

  private findTarget(u: Unit): Enemy | undefined {
    const cx = u.col + 0.5;
    const cy = u.row + 0.5;
    const r2 = u.stats.range * u.stats.range;
    let best: Enemy | undefined;
    for (const e of this.enemies) {
      if (!e.alive) continue;
      const dx = e.x - cx;
      const dy = e.y - cy;
      if (dx * dx + dy * dy > r2) continue;
      if (!best || e.dist > best.dist) best = e;
    }
    return best;
  }

  private unitsAttack(): void {
    for (const u of this.units) {
      u.cooldown -= DT;
      if (u.cooldown > 0) continue;
      const target = this.findTarget(u);
      if (!target) {
        u.cooldown = 0;
        continue;
      }
      u.cooldown += u.stats.interval;
      const crit = this.rng.chance(u.stats.crit);
      const p: Projectile = {
        id: this.nextId++, unitId: u.id, type: u.type, x: u.col + 0.5, y: u.row + 0.5, targetId: target.id,
        speed: u.stats.projSpeed, damage: u.stats.damage, crit, pierce: u.stats.pierce, alive: true,
      };
      this.projectiles.push(p);
      this.events.push({ type: 'shoot', unitId: u.id, projId: p.id });
    }
  }

  private moveProjectiles(): void {
    for (const p of this.projectiles) {
      if (!p.alive) continue;
      const t = this.enemies.find((e) => e.id === p.targetId);
      if (!t || !t.alive) {
        p.alive = false;
        continue;
      }
      const dx = t.x - p.x;
      const dy = t.y - p.y;
      const d = Math.hypot(dx, dy);
      const stepLen = p.speed * DT;
      if (d <= stepLen + 0.1) {
        p.alive = false;
        this.resolveHit(p, t);
        this.flushPendingSpawns();
      } else {
        p.x += (dx / d) * stepLen;
        p.y += (dy / d) * stepLen;
      }
    }
  }

  private resolveHit(p: Projectile, target: Enemy): void {
    const unit = this.units.find((u) => u.id === p.unitId);
    const stats = unit ? unit.stats : this.statsFor(p.type, 1);
    this.damageEnemy(target, p.damage, p, stats.critMult);
    if (stats.splash) {
      const r2 = stats.splash.radius * stats.splash.radius;
      for (const e of this.enemies) {
        if (e === target || !e.alive) continue;
        const dx = e.x - target.x;
        const dy = e.y - target.y;
        if (dx * dx + dy * dy <= r2) this.damageEnemy(e, p.damage * stats.splash.pct, p, stats.critMult);
      }
    }
    if (stats.slow && target.alive) {
      const active = this.time < target.slowUntil;
      target.slowFactor = active ? Math.min(target.slowFactor, stats.slow.factor) : stats.slow.factor;
      target.slowUntil = this.time + stats.slow.duration;
    }
    if (stats.chain) {
      const hit = new Set<number>([target.id]);
      let from = target;
      let dmg = p.damage;
      const r2 = stats.chain.range * stats.chain.range;
      for (let i = 0; i < stats.chain.count; i++) {
        dmg *= stats.chain.falloff;
        let next: Enemy | undefined;
        let bestD = Infinity;
        for (const e of this.enemies) {
          if (!e.alive || hit.has(e.id)) continue;
          const dd = (e.x - from.x) ** 2 + (e.y - from.y) ** 2;
          if (dd <= r2 && dd < bestD) {
            bestD = dd;
            next = e;
          }
        }
        if (!next) break;
        hit.add(next.id);
        this.events.push({ type: 'chain', fromX: from.x, fromY: from.y, toX: next.x, toY: next.y });
        this.damageEnemy(next, dmg, p, stats.critMult);
        from = next;
      }
    }
  }

  private flushPendingSpawns(): void {
    if (this.pendingSpawns.length === 0) return;
    const hpMul = this.waves[Math.min(this.waveIndex, this.waves.length - 1)].hpMul;
    for (const s of this.pendingSpawns) this.spawnEnemy(s.def, hpMul, s.dist);
    this.pendingSpawns = [];
  }

  private damageEnemy(e: Enemy, raw: number, p: Projectile, critMult: number): void {
    if (!e.alive) return;
    const def = ENEMIES[e.def];
    const dmg = computeDamage({
      raw, armor: e.armor, pierce: p.pierce, crit: p.crit, critMult,
      shield: this.time < e.shieldUntil && def.ability?.kind === 'shield' ? def.ability.reduction : 0,
      bossMul: def.boss ? this.mods.bossDmg : 1,
    });
    e.hp -= dmg;
    this.stats.damage += dmg;
    this.events.push({ type: 'hit', enemyId: e.id, x: e.x, y: e.y, damage: dmg, crit: p.crit, unitType: p.type });
    if (e.hp <= 0) {
      e.alive = false;
      this.stats.kills++;
      if (def.boss) this.stats.bossKills++;
      const gold = Math.round(def.gold * this.mods.killGold * (1 + KILL_GOLD_WAVE_GROWTH * this.waveIndex));
      this.addGold(gold);
      this.events.push({ type: 'kill', enemyId: e.id, def: e.def, x: e.x, y: e.y, gold, boss: !!def.boss });
      // Split children appear after the current hit resolves, so the splash/chain that
      // killed the parent cannot also damage them on the frame they spawn.
      if (def.onDeath) for (let i = 0; i < def.onDeath.count; i++) this.pendingSpawns.push({ def: def.onDeath.spawn, dist: Math.max(0, e.dist - 0.25 * i) });
    }
  }

  private checkWaveEnd(): void {
    if (this.nextSpawn < this.schedule.length || this.enemies.length > 0) return;
    const wave = this.waves[this.waveIndex];
    const bonus = wave.bonus + this.mods.waveGold;
    const interest = Math.floor(Math.min(this.gold * this.mods.interest, INTEREST_CAP * this.mods.interest));
    this.addGold(bonus + interest);
    this.events.push({ type: 'waveClear', wave: this.waveIndex + 1, bonus, interest });
    this.lastWaveBonus = bonus;
    this.bonusDoubled = false;
    this.waveIndex++;
    if (this.waveIndex >= this.waves.length) {
      this.phase = 'won';
      this.events.push({ type: 'won' });
    } else {
      this.offers = offerCards(this.rng, this.cards, this.cardChoices);
      if (this.offers.length === 0) {
        this.phase = 'prep';
      } else {
        this.phase = 'cardPick';
        this.events.push({ type: 'cards', offers: [...this.offers] });
      }
    }
  }

  // ---------------------------------------------------------------- roguelite

  chooseCard(id: string): boolean {
    if (this.phase !== 'cardPick' || !this.offers.includes(id)) return false;
    this.applyCard(id);
    this.offers = [];
    this.phase = 'prep';
    this.events.push({ type: 'cardPicked', id });
    return true;
  }

  /** Apply a card's effect immediately (also used by tests/tools). */
  applyCard(id: string): void {
    const card = CARD_BY_ID[id];
    if (!card) throw new Error(`unknown card ${id}`);
    const t = { mods: this.mods, gold: this.gold, lives: this.lives, maxLives: this.maxLives };
    card.apply(t);
    if (t.gold > this.gold) this.addGold(t.gold - this.gold);
    this.lives = t.lives;
    this.maxLives = t.maxLives;
    this.cards[id] = (this.cards[id] ?? 0) + 1;
    this.refreshStats();
  }

  /** Spend a reroll (granted by meta upgrades or a rewarded ad) to re-draw offers. */
  rerollCards(): boolean {
    if (this.phase !== 'cardPick' || this.rerolls <= 0) return false;
    this.rerolls--;
    this.offers = offerCards(this.rng, this.cards, this.cardChoices);
    this.events.push({ type: 'cards', offers: [...this.offers] });
    return true;
  }

  /** Continue after losing: restore lives, push enemies back and weaken them. One use per run. */
  revive(): boolean {
    if (this.phase !== 'lost' || this.revives > 0) return false;
    this.revives++;
    this.lives = Math.max(1, Math.min(this.maxLives, REVIVE_LIVES));
    for (const e of this.enemies) {
      e.dist = Math.max(0, e.dist - REVIVE_PUSHBACK);
      e.hp = Math.max(1, e.hp - e.maxHp * (ENEMIES[e.def].boss ? REVIVE_SHOCK_BOSS : REVIVE_SHOCK));
    }
    this.phase = 'wave';
    this.events.push({ type: 'revive' });
    return true;
  }

  canDoubleWaveBonus(): boolean {
    return !this.bonusDoubled && this.lastWaveBonus > 0 && !this.over && this.doubleBonusUses < MAX_DOUBLE_BONUS;
  }

  /** Grant the last wave bonus again (rewarded ad). Once per cleared wave, MAX_DOUBLE_BONUS per run. */
  doubleWaveBonus(): boolean {
    if (!this.canDoubleWaveBonus()) return false;
    this.bonusDoubled = true;
    this.doubleBonusUses++;
    this.addGold(this.lastWaveBonus);
    return true;
  }

  drainEvents(): SimEvent[] {
    const ev = this.events;
    this.events = [];
    return ev;
  }
}
