/**
 * 런 시뮬레이션 (렌더링과 분리된 순수 로직).
 * 고정 간격으로 step(dt) 을 호출하며, 렌더러는 이 상태를 읽어 그리기만 한다.
 * 적/투사체/보석은 모두 오브젝트 풀에서 꺼내 쓰므로 런 도중 할당이 거의 없다.
 */
import { Rng } from './rng';
import { Pool } from './pool';
import { SpatialGrid } from './spatial';
import { baseStats, xpToNext, type PlayerStats } from './stats';
import { ENEMIES, ENEMY_KINDS, PIPER, type EnemyKind } from '../data/enemies';
import { RUN_DURATION, hpScale, segmentAt } from '../data/waves';
import { STAGES, type StageDef, type StageId } from '../data/stages';
import { WEAPONS, WEAPON_IDS, type WeaponId } from '../data/weapons';
import { PASSIVES, PASSIVE_IDS, type PassiveId } from '../data/passives';
import { newWeaponState, refreshPersistent, stepProjectile, updateWeapons, type WeaponState } from './weapons';
import { rollChoices, type Choice, type Loadout } from './levelup';

export const MAX_ENEMIES = 400;
export const MAX_PROJECTILES = 300;
export const MAX_GEMS = 400;
export const MAX_ENEMY_SHOTS = 160;
/** 적의 무기별 재피격 대기 배열 크기 (무기 종류 수) */
export const WEAPON_SLOTS = WEAPON_IDS.length;
/** 화면(540x960) 반 대각선보다 조금 바깥 */
export const SPAWN_RADIUS = 620;
export const DESPAWN_RADIUS = 950;

export type RunState = 'playing' | 'levelup' | 'dead' | 'won';

export interface Enemy {
  poolIndex: number;
  uid: number;
  kind: EnemyKind;
  kindIndex: number;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  speed: number;
  radius: number;
  damage: number;
  xp: number;
  weight: number;
  boss: boolean;
  /** 피격 번쩍임 남은 시간 */
  flash: number;
  kx: number;
  ky: number;
  /** 무기 종류별 재피격 대기 시간 */
  immune: Float32Array;
  /** 보스 AI 용 */
  aiTimer: number;
  aiState: number;
  aiX: number;
  aiY: number;
}

export type ProjectileKind = 'bolt' | 'orbit' | 'ring' | 'comet' | 'beam' | 'ribbon' | 'aura' | 'mine' | 'slash' | 'homing';

export interface Projectile {
  poolIndex: number;
  kind: ProjectileKind;
  /** 무기 슬롯이 아닌 무기 종류 인덱스 (immune 배열 인덱스) */
  weapon: number;
  x: number;
  y: number;
  vx: number;
  vy: number;
  radius: number;
  damage: number;
  pierce: number;
  life: number;
  age: number;
  knock: number;
  /** 종류별 보조 값 (궤도 각도, 링 최대 반경 등) */
  a: number;
  b: number;
  hits: Int32Array;
  hitN: number;
}

export type GemKind = 'xp' | 'heal' | 'magnet' | 'chest';

export interface Gem {
  poolIndex: number;
  kind: GemKind;
  x: number;
  y: number;
  value: number;
  flying: boolean;
  speed: number;
}

export interface EnemyShot {
  poolIndex: number;
  x: number;
  y: number;
  vx: number;
  vy: number;
  radius: number;
  damage: number;
  life: number;
}

export type GameEventType =
  | 'hit'
  | 'kill'
  | 'pickup'
  | 'heal'
  | 'levelup'
  | 'hurt'
  | 'bossSpawn'
  | 'bossKill'
  | 'zap'
  | 'boom'
  | 'swarm'
  | 'chest'
  | 'revive'
  | 'evolve';

export interface GameEvent {
  type: GameEventType;
  x: number;
  y: number;
  x2?: number;
  y2?: number;
  v?: number;
}

export interface Player {
  x: number;
  y: number;
  hp: number;
  radius: number;
  invuln: number;
  faceX: number;
  faceY: number;
  moving: boolean;
}

export interface WorldOptions {
  seed?: number;
  stats?: PlayerStats;
  startWeapon?: WeaponId;
  /** 스테이지 (기본 'street') */
  stage?: StageId;
}

export type LevelSource = 'level' | 'chest';

/** 별조각 주머니 선택지 보상 */
export const SHARD_POUCH = 15;
export const HEAL_CHOICE = 30;

const MAX_EVENTS_PER_FRAME = 96;
const PIPER_INDEX = ENEMY_KINDS.indexOf('piper');
const SPLIT_INDEX = ENEMY_KINDS.indexOf('split');
const CROWN_INDEX = ENEMY_KINDS.indexOf('crown');

export class World {
  readonly rng: Rng;
  readonly stage: StageDef;
  /** 런 중 진화한 무기 수 (업적·미션용) */
  evolutions = 0;
  /** 이번 스텝에 쓰러진 갈라진 화음 위치 [x, y, ...] — 스텝 끝에서 날개 생성 */
  private pendingSplits: number[] = [];
  /** 튜토리얼 판정용: 이동 거리(px)·주운 경험치 보석 수·고른 레벨업 카드 수 */
  distance = 0;
  gemsCollected = 0;
  choicesMade = 0;
  time = 0;
  state: RunState = 'playing';
  readonly player: Player;
  stats: PlayerStats;
  /** 메타·캐릭터까지 반영된 런 시작 능력치 (패시브 재계산 기준) */
  readonly baseStats: PlayerStats;
  readonly enemies: Pool<Enemy>;
  readonly projectiles: Pool<Projectile>;
  readonly gems: Pool<Gem>;
  readonly shots: Pool<EnemyShot>;
  readonly grid: SpatialGrid<Enemy>;
  input = { x: 0, y: 0 };
  events: GameEvent[] = [];
  level = 1;
  xp = 0;
  xpNext = xpToNext(1);
  kills = 0;
  bossesSpawned = 0;
  bossesDefeated = 0;
  chestsOpened = 0;
  damageTaken = 0;
  revives = 0;
  private uidSeq = 1;
  private spawnAcc = 0;
  private swarmIdx = 0;
  private bossIdx = 0;
  readonly weapons: WeaponState[] = [];
  passives: Partial<Record<PassiveId, number>> = {};
  /** 레벨업/상자 대기열 */
  levelQueue: LevelSource[] = [];
  choices: Choice[] | null = null;
  choiceSource: LevelSource = 'level';
  rerollsLeft: number;
  /** 별조각 주머니 등 런 중 추가 보상 */
  bonusShards = 0;
  /** 디버그/성능 테스트용: 웨이브 스폰 끄기 */
  spawningEnabled = true;
  /**
   * 디버그용 무적. 개발 빌드(import.meta.env.DEV, Vitest 포함)에서만 효과가 있고
   * 배포 빌드에서는 검사 코드가 상수 false 로 접혀 사라진다. (declare: 필드 초기화 코드도 남기지 않음)
   */
  declare god?: boolean;

  constructor(opts: WorldOptions = {}) {
    this.rng = new Rng(opts.seed ?? 1);
    this.stage = STAGES[opts.stage ?? 'street'] ?? STAGES.street;
    this.baseStats = { ...(opts.stats ?? baseStats()) };
    this.stats = { ...this.baseStats };
    this.player = { x: 0, y: 0, hp: this.stats.maxHp, radius: 14, invuln: 0, faceX: 1, faceY: 0, moving: false };
    this.enemies = new Pool<Enemy>(MAX_ENEMIES, () => ({
      poolIndex: -1, uid: 0, kind: 'drop', kindIndex: 0, x: 0, y: 0, hp: 0, maxHp: 0, speed: 0, radius: 0, damage: 0, xp: 0,
      weight: 0, boss: false, flash: 0, kx: 0, ky: 0, immune: new Float32Array(WEAPON_SLOTS), aiTimer: 0, aiState: 0, aiX: 0, aiY: 0,
    }));
    this.projectiles = new Pool<Projectile>(MAX_PROJECTILES, () => ({
      poolIndex: -1, kind: 'bolt', weapon: 0, x: 0, y: 0, vx: 0, vy: 0, radius: 0, damage: 0, pierce: 0, life: 0, age: 0, knock: 0,
      a: 0, b: 0, hits: new Int32Array(16), hitN: 0,
    }));
    this.gems = new Pool<Gem>(MAX_GEMS, () => ({ poolIndex: -1, kind: 'xp', x: 0, y: 0, value: 0, flying: false, speed: 0 }));
    this.shots = new Pool<EnemyShot>(MAX_ENEMY_SHOTS, () => ({ poolIndex: -1, x: 0, y: 0, vx: 0, vy: 0, radius: 0, damage: 0, life: 0 }));
    this.grid = new SpatialGrid<Enemy>(64, MAX_ENEMIES);
    this.rerollsLeft = this.stats.rerolls;
    if (opts.startWeapon) this.addWeapon(opts.startWeapon);
  }

  // ---------------------------------------------------------------- 무기/패시브/레벨업

  get loadout(): Loadout {
    const weapons: Loadout['weapons'] = {};
    const evolved: WeaponId[] = [];
    for (const w of this.weapons) {
      weapons[w.id] = w.level;
      if (w.evolved) evolved.push(w.id);
    }
    return { weapons, passives: { ...this.passives }, evolved };
  }

  addWeapon(id: WeaponId): void {
    const have = this.weapons.find((w) => w.id === id);
    if (have) {
      have.level = Math.min(WEAPONS[id].levels.length, have.level + 1);
      refreshPersistent(this, have);
    } else {
      const w = newWeaponState(id);
      this.weapons.push(w);
      refreshPersistent(this, w);
    }
  }

  /** 진화: Lv5 무기 + 짝 패시브가 있으면 진화 무기로 바뀐다 (같은 슬롯) */
  evolveWeapon(id: WeaponId): boolean {
    const w = this.weapons.find((x) => x.id === id);
    const evo = WEAPONS[id].evolution;
    if (!w || !evo || w.evolved || w.level < WEAPONS[id].levels.length || !this.passives[evo.with]) return false;
    w.evolved = true;
    this.evolutions++;
    refreshPersistent(this, w);
    this.emit('evolve', this.player.x, this.player.y, w.slot);
    return true;
  }

  addPassive(id: PassiveId): void {
    this.passives[id] = Math.min(5, (this.passives[id] ?? 0) + 1);
    this.recomputeStats();
  }

  /** 기본 능력치 + 패시브로 다시 계산. 최대 체력이 늘면 그만큼 현재 체력도 는다. */
  recomputeStats(): void {
    const s: PlayerStats = { ...this.baseStats };
    for (const id of PASSIVE_IDS) {
      const lv = this.passives[id];
      if (lv) PASSIVES[id].apply(s, lv);
    }
    const gained = s.maxHp - this.stats.maxHp;
    this.stats = s;
    if (gained > 0) this.player.hp += gained;
    this.player.hp = Math.min(this.player.hp, s.maxHp);
    for (const w of this.weapons) refreshPersistent(this, w);
  }

  private processLevelUps(): void {
    if (this.state !== 'playing' || this.levelQueue.length === 0) return;
    this.choiceSource = this.levelQueue[0];
    this.choices = rollChoices(this.rng, this.loadout, this.stats.choices);
    this.state = 'levelup';
  }

  choose(index: number): boolean {
    if (this.state !== 'levelup' || !this.choices) return false;
    const c = this.choices[index];
    if (!c) return false;
    switch (c.type) {
      case 'weapon':
        this.addWeapon(c.id);
        break;
      case 'passive':
        this.addPassive(c.id);
        break;
      case 'heal':
        this.player.hp = Math.min(this.stats.maxHp, this.player.hp + HEAL_CHOICE);
        break;
      case 'shards':
        this.bonusShards += SHARD_POUCH;
        break;
      case 'evolve':
        this.evolveWeapon(c.id);
        break;
    }
    this.levelQueue.shift();
    this.choicesMade++;
    this.choices = null;
    this.state = 'playing';
    this.processLevelUps();
    return true;
  }

  reroll(): boolean {
    if (this.state !== 'levelup' || this.rerollsLeft <= 0) return false;
    this.rerollsLeft--;
    this.choices = rollChoices(this.rng, this.loadout, this.stats.choices);
    return true;
  }

  /** 이번 스테이지의 다음 보스 등장 시각 (없으면 null) */
  get nextBossAt(): number | null {
    return this.bossIdx < this.stage.bosses.length ? this.stage.bosses[this.bossIdx].at : null;
  }

  get remaining(): number {
    return Math.max(0, RUN_DURATION - this.time);
  }

  emit(type: GameEventType, x: number, y: number, v?: number, x2?: number, y2?: number): void {
    if (this.events.length >= MAX_EVENTS_PER_FRAME && (type === 'hit' || type === 'kill' || type === 'pickup')) return;
    this.events.push({ type, x, y, v, x2, y2 });
  }

  /** 렌더러가 매 프레임 가져가고 비운다 */
  drainEvents(): GameEvent[] {
    const e = this.events;
    this.events = [];
    return e;
  }

  private flushSplits(): void {
    const q = this.pendingSplits;
    for (let i = 0; i < q.length; i += 2) for (const side of [-1, 1]) this.spawnEnemy('wing', q[i] + side * 14, q[i + 1]);
    q.length = 0;
  }

  private isGod(): boolean {
    return import.meta.env.DEV && this.god === true;
  }

  // ---------------------------------------------------------------- 스텝

  step(dt: number): void {
    if (this.state !== 'playing') return;
    this.time += dt;
    this.updatePlayer(dt);
    this.updateDirector(dt);
    this.grid.rebuild(this.enemies.items, this.enemies.count);
    this.updateEnemies(dt);
    updateWeapons(this, dt);
    this.updateProjectiles(dt);
    this.updateShots(dt);
    this.updateGems(dt);
    this.flushSplits();
    this.processLevelUps();
    if (this.player.hp <= 0 && !this.isGod()) {
      this.player.hp = 0;
      this.state = 'dead';
    } else if (this.time >= RUN_DURATION && this.state === 'playing') {
      this.time = RUN_DURATION;
      this.state = 'won';
    }
  }

  private updatePlayer(dt: number): void {
    const p = this.player;
    let ix = this.input.x;
    let iy = this.input.y;
    const m = Math.sqrt(ix * ix + iy * iy);
    if (m > 1) {
      ix /= m;
      iy /= m;
    }
    p.moving = m > 0.01;
    if (p.moving) {
      p.x += ix * this.stats.speed * dt;
      p.y += iy * this.stats.speed * dt;
      this.distance += Math.sqrt(ix * ix + iy * iy) * this.stats.speed * dt;
      const fm = Math.sqrt(ix * ix + iy * iy);
      p.faceX = ix / fm;
      p.faceY = iy / fm;
    }
    if (p.invuln > 0) p.invuln -= dt;
    if (this.stats.regen > 0 && p.hp > 0) p.hp = Math.min(this.stats.maxHp, p.hp + this.stats.regen * dt);
  }

  // ---------------------------------------------------------------- 스폰

  private updateDirector(dt: number): void {
    // 보스는 스폰 토글과 무관하게 정해진 시각에 등장
    const st = this.stage;
    while (this.bossIdx < st.bosses.length && this.time >= st.bosses[this.bossIdx].at) {
      const b = st.bosses[this.bossIdx++];
      const a = this.rng.next() * Math.PI * 2;
      const e = this.spawnEnemy(b.kind, this.player.x + Math.cos(a) * 420, this.player.y + Math.sin(a) * 420);
      if (e) {
        this.bossesSpawned++;
        this.emit('bossSpawn', e.x, e.y, ENEMY_KINDS.indexOf(b.kind));
      }
    }
    if (!this.spawningEnabled) return;
    while (this.swarmIdx < st.swarms.length && this.time >= st.swarms[this.swarmIdx].at) {
      const s = st.swarms[this.swarmIdx++];
      for (let i = 0; i < s.count; i++) {
        const a = (i / s.count) * Math.PI * 2;
        this.spawnEnemy(s.kind, this.player.x + Math.cos(a) * 520, this.player.y + Math.sin(a) * 520);
      }
      this.emit('swarm', this.player.x, this.player.y, s.count);
    }
    const seg = segmentAt(this.time, st.waves);
    this.spawnAcc += seg.rate * dt;
    const kinds = Object.keys(seg.weights) as EnemyKind[];
    const weights = kinds.map((k) => seg.weights[k] ?? 0);
    while (this.spawnAcc >= 1) {
      this.spawnAcc -= 1;
      if (this.enemies.count >= seg.maxAlive) continue;
      const k = kinds[this.rng.weighted(weights)];
      const pos = this.spawnPoint();
      this.spawnEnemy(k, pos.x, pos.y);
    }
  }

  /** 화면 밖 원 위의 한 점. 이동 중이면 진행 방향 쪽에 더 자주 생긴다. */
  spawnPoint(): { x: number; y: number } {
    const p = this.player;
    let a = this.rng.next() * Math.PI * 2;
    if (p.moving && this.rng.next() < 0.5) a = Math.atan2(p.faceY, p.faceX) + this.rng.range(-1, 1);
    const r = SPAWN_RADIUS + this.rng.range(0, 60);
    return { x: p.x + Math.cos(a) * r, y: p.y + Math.sin(a) * r };
  }

  spawnEnemy(kind: EnemyKind, x: number, y: number): Enemy | null {
    const def = ENEMIES[kind];
    const e = this.enemies.acquire();
    if (!e) return null;
    const scale = def.boss ? 1 : hpScale(this.time);
    e.uid = this.uidSeq++;
    e.kind = kind;
    e.kindIndex = ENEMY_KINDS.indexOf(kind);
    e.x = x;
    e.y = y;
    e.maxHp = e.hp = def.hp * scale;
    e.speed = def.speed * (def.boss ? 1 : 1 + Math.min(0.25, this.time / 1200));
    e.radius = def.radius;
    e.damage = def.damage * (def.boss ? 1 : 1 + this.time / 400);
    e.xp = def.xp;
    e.weight = def.weight;
    e.boss = !!def.boss;
    e.flash = 0;
    e.kx = e.ky = 0;
    e.immune.fill(0);
    e.aiTimer = kind === 'piper' ? PIPER.shotEvery * (0.5 + this.rng.next()) : 2;
    e.aiState = 0;
    e.aiX = e.aiY = 0;
    return e;
  }

  // ---------------------------------------------------------------- 적

  private updateEnemies(dt: number): void {
    const p = this.player;
    const items = this.enemies.items;
    const n = this.enemies.count;
    for (let i = 0; i < n; i++) {
      const e = items[i];
      if (e.flash > 0) e.flash -= dt;
      for (let w = 0; w < WEAPON_SLOTS; w++) if (e.immune[w] > 0) e.immune[w] -= dt;
      let dx = p.x - e.x;
      let dy = p.y - e.y;
      const d = Math.sqrt(dx * dx + dy * dy) || 1;
      if (!e.boss && d > DESPAWN_RADIUS) {
        // 너무 멀어진 잡몹은 플레이어 앞쪽으로 재배치 (풀 재사용)
        const sp = this.spawnPoint();
        e.x = sp.x;
        e.y = sp.y;
        continue;
      }
      dx /= d;
      dy /= d;
      let speed = e.speed;
      if (e.boss) speed = this.bossAi(e, dt, dx, dy);
      else if (e.kindIndex === PIPER_INDEX) speed = this.piperAi(e, dt, d, dx, dy);
      if (e.kindIndex === CROWN_INDEX && e.aiState === 2) {
        e.x += e.aiX * dt;
        e.y += e.aiY * dt;
      } else {
        e.x += dx * speed * dt;
        e.y += dy * speed * dt;
      }
      // 넉백 감쇠
      if (e.kx !== 0 || e.ky !== 0) {
        e.x += e.kx * dt;
        e.y += e.ky * dt;
        e.kx *= 0.85;
        e.ky *= 0.85;
        if (Math.abs(e.kx) + Math.abs(e.ky) < 2) e.kx = e.ky = 0;
      }
    }
    // 겹침 밀어내기 (격자 이웃만)
    for (let i = 0; i < n; i++) {
      const e = items[i];
      const er = e.radius;
      this.grid.query(e.x, e.y, er + 24, (o) => {
        if (o === e) return;
        const ox = e.x - o.x;
        const oy = e.y - o.y;
        const min = er + o.radius;
        const d2 = ox * ox + oy * oy;
        if (d2 >= min * min || d2 === 0) return;
        const d = Math.sqrt(d2);
        const push = ((min - d) / d) * 0.25;
        // 무거운 쪽은 덜 밀린다
        const we = e.boss ? 0 : 1 - e.weight * 0.5;
        const wo = o.boss ? 0 : 1 - o.weight * 0.5;
        e.x += ox * push * we;
        e.y += oy * push * we;
        o.x -= ox * push * wo;
        o.y -= oy * push * wo;
      });
    }
    // 접촉 피해
    if (p.invuln <= 0) {
      let hitBy: Enemy | null = null;
      this.grid.query(p.x, p.y, p.radius + 50, (e) => {
        const min = p.radius + e.radius * 0.85;
        const ddx = e.x - p.x;
        const ddy = e.y - p.y;
        if (ddx * ddx + ddy * ddy < min * min) {
          if (!hitBy || e.damage > hitBy.damage) hitBy = e;
        }
      });
      if (hitBy) this.hurtPlayer((hitBy as Enemy).damage);
    }
  }

  /**
   * 보스 행동. 이번 프레임 추적 속도를 반환한다 (aiState 2 = 돌진은 aiX/aiY 속도로 따로 이동).
   * - 잡음 왕관: 추적 → 0.8초 예고(정지, 빨간 선) → 0.6초 돌진. 체력 절반 이하면 돌진 후 탄막 8발.
   * - 침묵 지휘자: 느린 추적, 3초마다 원형 탄막, 7초마다 엇박 날개 소환. 절반 이하면 탄막 강화.
   * - 폭주 메트로놈(스테이지 2): 진자처럼 흔들리며 접근, 4초마다 부채꼴 5발. 절반 이하면 나선 탄막 + 갈라진 화음 소환.
   */
  private bossAi(e: Enemy, dt: number, dx: number, dy: number): number {
    e.aiTimer -= dt;
    const enraged = e.hp < e.maxHp * 0.5;
    if (e.kind === 'crown') {
      if (e.aiState === 0) {
        if (e.aiTimer <= 0) {
          e.aiState = 1;
          e.aiTimer = 0.8;
          e.aiX = dx * 520;
          e.aiY = dy * 520;
        }
        return e.speed;
      }
      if (e.aiState === 1) {
        if (e.aiTimer <= 0) {
          e.aiState = 2;
          e.aiTimer = 0.6;
        }
        return 0;
      }
      if (e.aiTimer <= 0) {
        e.aiState = 0;
        e.aiTimer = enraged ? 2.4 : 3.4;
        if (enraged) this.radialShots(e, 8, 150, 0);
      }
      return 0;
    }
    if (e.kind === 'metronome') {
      // 좌우로 흔들리며 다가온다 (진자). 4초마다 플레이어 쪽 부채꼴 5발.
      // 분노: 2.5초마다 나선 탄막(0.15초 간격 12발) + 갈라진 화음 4마리 소환
      e.aiX += dt;
      const swing = Math.sin(e.aiX * 3) * 0.9;
      e.x += -dy * swing * e.speed * dt;
      e.y += dx * swing * e.speed * dt;
      if (e.aiState >= 100) {
        // 나선 진행 중: aiState = 100 + 남은 발 수
        if (e.aiTimer <= 0) {
          const left = e.aiState - 100;
          const a = e.aiY + left * 0.55;
          this.fireShot(e.x, e.y, Math.cos(a) * 165, Math.sin(a) * 165, e.damage * 0.55);
          this.fireShot(e.x, e.y, -Math.cos(a) * 165, -Math.sin(a) * 165, e.damage * 0.55);
          e.aiTimer = 0.15;
          e.aiState = left > 1 ? e.aiState - 1 : 0;
          if (e.aiState === 0) e.aiTimer = 2.5;
        }
        return e.speed * 0.3;
      }
      if (e.aiTimer <= 0) {
        if (enraged) {
          e.aiState = 112;
          e.aiY = this.rng.next() * Math.PI * 2;
          e.aiTimer = 0;
          for (let i = 0; i < 4; i++) {
            const a = (i / 4) * Math.PI * 2;
            this.spawnEnemy('split', e.x + Math.cos(a) * 80, e.y + Math.sin(a) * 80);
          }
        } else {
          const base = Math.atan2(dy, dx);
          for (let i = -2; i <= 2; i++) {
            const a = base + i * 0.22;
            this.fireShot(e.x, e.y, Math.cos(a) * 190, Math.sin(a) * 190, e.damage * 0.6);
          }
          e.aiTimer = 4;
        }
      }
      return e.speed;
    }
    if (e.kind === 'conductor') {
      if (e.aiTimer <= 0) {
        e.aiState++;
        e.aiTimer = enraged ? 2.2 : 3;
        this.radialShots(e, enraged ? 18 : 12, enraged ? 170 : 140, e.aiState * 0.3);
        if (e.aiState % 3 === 0) {
          for (let i = 0; i < 6; i++) {
            const a = (i / 6) * Math.PI * 2;
            this.spawnEnemy('wing', e.x + Math.cos(a) * 70, e.y + Math.sin(a) * 70);
          }
        }
      }
      return e.speed;
    }
    return e.speed;
  }

  /** 삑사리 피리: 일정 거리를 유지하며 맴돌고, 주기적으로 플레이어를 향해 느린 탄 */
  private piperAi(e: Enemy, dt: number, d: number, dx: number, dy: number): number {
    e.aiTimer -= dt;
    if (e.aiTimer <= 0) {
      e.aiTimer = PIPER.shotEvery;
      if (d < 520) this.fireShot(e.x, e.y, dx * PIPER.shotSpeed, dy * PIPER.shotSpeed, e.damage * PIPER.shotDamage, 7, 4);
    }
    if (d < PIPER.keepMin) return -e.speed; // 물러선다
    if (d > PIPER.keepMax) return e.speed;
    // 거리 안에서는 옆으로 돈다 (방향은 uid 로 고정)
    const side = e.uid % 2 === 0 ? 1 : -1;
    e.x += -dy * side * e.speed * 0.7 * dt;
    e.y += dx * side * e.speed * 0.7 * dt;
    return 0;
  }

  private radialShots(e: Enemy, n: number, speed: number, offset: number): void {
    for (let i = 0; i < n; i++) {
      const a = offset + (i / n) * Math.PI * 2;
      this.fireShot(e.x, e.y, Math.cos(a) * speed, Math.sin(a) * speed, e.damage * 0.6);
    }
  }

  /**
   * 부활 (보상형 광고 등). 런당 1회. 체력 50% + 3초 무적 + 주변 잡몹 정리.
   * 성공하면 true.
   */
  revive(): boolean {
    if (this.state !== 'dead' || this.revives >= 1) return false;
    this.revives++;
    const p = this.player;
    p.hp = Math.ceil(this.stats.maxHp * 0.5);
    p.invuln = 3;
    this.enemies.releaseWhere((e) => !e.boss && (e.x - p.x) ** 2 + (e.y - p.y) ** 2 < 260 * 260);
    this.shots.clear();
    this.state = 'playing';
    this.emit('revive', p.x, p.y);
    return true;
  }

  /** 포기 (일시정지 메뉴) */
  giveUp(): void {
    if (this.state === 'playing' || this.state === 'levelup') this.state = 'dead';
  }

  hurtPlayer(amount: number): void {
    const p = this.player;
    if (p.invuln > 0 || this.isGod() || this.state !== 'playing') return;
    const dmg = Math.max(1, amount - this.stats.armor);
    p.hp -= dmg;
    p.invuln = 0.5;
    this.damageTaken += dmg;
    this.emit('hurt', p.x, p.y, dmg);
  }

  /** 적에게 피해. 죽였으면 true. */
  damageEnemy(e: Enemy, amount: number, knock = 0, fromX = this.player.x, fromY = this.player.y): boolean {
    if (e.hp <= 0) return false;
    e.hp -= amount;
    e.flash = 0.08;
    if (knock > 0 && e.weight < 1) {
      const dx = e.x - fromX;
      const dy = e.y - fromY;
      const d = Math.sqrt(dx * dx + dy * dy) || 1;
      const k = knock * (1 - e.weight);
      e.kx += (dx / d) * k;
      e.ky += (dy / d) * k;
    }
    this.emit('hit', e.x, e.y, amount);
    if (e.hp <= 0) {
      this.killEnemy(e);
      return true;
    }
    return false;
  }

  private killEnemy(e: Enemy): void {
    this.kills++;
    if (e.boss) {
      this.bossesDefeated++;
      this.emit('bossKill', e.x, e.y, e.kindIndex);
      this.dropGem('chest', e.x, e.y, 1);
      for (let i = 0; i < 12; i++) this.dropGem('xp', e.x + this.rng.range(-50, 50), e.y + this.rng.range(-50, 50), Math.ceil(e.xp / 12));
    } else {
      this.emit('kill', e.x, e.y, e.kindIndex);
      const r = this.rng.next();
      const luck = this.stats.luck;
      if (r < 0.006 * luck) this.dropGem('heal', e.x, e.y, 25);
      else if (r < 0.009 * luck) this.dropGem('magnet', e.x, e.y, 0);
      else this.dropGem('xp', e.x, e.y, e.xp);
    }
    // 갈라진 화음: 엇박 날개 둘로 갈라진다. 방금 놓은 객체를 같은 스텝에 재사용하면 무기 판정(연쇄 스파크·격자)이
    // 옛 참조로 새 적을 건드리므로, 스텝 끝에서 생성한다.
    if (e.kindIndex === SPLIT_INDEX) this.pendingSplits.push(e.x, e.y);
    this.enemies.release(e);
  }

  // ---------------------------------------------------------------- 투사체

  private updateProjectiles(dt: number): void {
    const items = this.projectiles.items;
    for (let i = this.projectiles.count - 1; i >= 0; i--) {
      const pr = items[i];
      pr.age += dt;
      if (stepProjectile(this, pr, dt) === false || pr.age >= pr.life) {
        this.projectiles.release(pr);
      }
    }
  }


  // ---------------------------------------------------------------- 적 탄

  private updateShots(dt: number): void {
    const p = this.player;
    const items = this.shots.items;
    for (let i = this.shots.count - 1; i >= 0; i--) {
      const s = items[i];
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.life -= dt;
      const dx = s.x - p.x;
      const dy = s.y - p.y;
      const min = s.radius + p.radius * 0.8;
      if (dx * dx + dy * dy < min * min) {
        this.hurtPlayer(s.damage);
        this.shots.release(s);
      } else if (s.life <= 0) this.shots.release(s);
    }
  }

  fireShot(x: number, y: number, vx: number, vy: number, damage: number, radius = 8, life = 5): void {
    const s = this.shots.acquire();
    if (!s) return;
    s.x = x;
    s.y = y;
    s.vx = vx;
    s.vy = vy;
    s.damage = damage;
    s.radius = radius;
    s.life = life;
  }

  // ---------------------------------------------------------------- 보석/아이템

  dropGem(kind: GemKind, x: number, y: number, value: number): void {
    let g = this.gems.acquire();
    if (!g) {
      // 풀이 가득 차면 경험치를 기존 보석에 합친다 (손실 없음)
      if (kind === 'xp') {
        const other = this.gems.items[this.rng.int(0, this.gems.count - 1)];
        if (other.kind === 'xp') {
          other.value += value;
          return;
        }
      }
      // 경험치 보석 하나를 즉시 흡수시키고 자리를 빼앗는다 (상자·회복 아이템은 지우지 않는다)
      let victim = this.gems.items[0];
      for (let i = 0; i < this.gems.count; i++) {
        if (this.gems.items[i].kind === 'xp') {
          victim = this.gems.items[i];
          break;
        }
      }
      this.collectGem(victim);
      g = this.gems.acquire();
      if (!g) return;
    }
    g.kind = kind;
    g.x = x;
    g.y = y;
    g.value = value;
    g.flying = false;
    g.speed = 0;
  }

  private updateGems(dt: number): void {
    const p = this.player;
    const mag = this.stats.magnet;
    const mag2 = mag * mag;
    const pick = p.radius + 8;
    const items = this.gems.items;
    for (let i = this.gems.count - 1; i >= 0; i--) {
      const g = items[i];
      const dx = p.x - g.x;
      const dy = p.y - g.y;
      const d2 = dx * dx + dy * dy;
      if (!g.flying && d2 < mag2) g.flying = true;
      if (g.flying) {
        g.speed = Math.min(900, g.speed + 1400 * dt);
        const d = Math.sqrt(d2) || 1;
        const step = Math.min(d, g.speed * dt);
        g.x += (dx / d) * step;
        g.y += (dy / d) * step;
      }
      const ndx = p.x - g.x;
      const ndy = p.y - g.y;
      if (ndx * ndx + ndy * ndy <= pick * pick) this.collectGem(g);
    }
  }

  private collectGem(g: Gem): void {
    const p = this.player;
    switch (g.kind) {
      case 'xp':
        this.gemsCollected++;
        this.addXp(g.value);
        this.emit('pickup', g.x, g.y, g.value);
        break;
      case 'heal':
        p.hp = Math.min(this.stats.maxHp, p.hp + g.value);
        this.emit('heal', g.x, g.y, g.value);
        break;
      case 'magnet':
        for (let i = 0; i < this.gems.count; i++) if (this.gems.items[i].kind === 'xp') this.gems.items[i].flying = true;
        this.emit('pickup', g.x, g.y, 0);
        break;
      case 'chest':
        this.chestsOpened++;
        this.levelQueue.push('chest');
        this.emit('chest', g.x, g.y);
        break;
    }
    this.gems.release(g);
  }

  addXp(v: number): void {
    this.xp += v * this.stats.xpMult;
    while (this.xp >= this.xpNext) {
      this.xp -= this.xpNext;
      this.level++;
      this.xpNext = xpToNext(this.level);
      this.levelQueue.push('level');
      this.emit('levelup', this.player.x, this.player.y, this.level);
    }
  }

  // ---------------------------------------------------------------- 질의

  /** 가장 가까운 적 (최대 반경 maxR). 없으면 null. */
  nearestEnemy(x: number, y: number, maxR = 700, exclude?: (e: Enemy) => boolean): Enemy | null {
    let best: Enemy | null = null;
    let bestD = maxR * maxR;
    const items = this.enemies.items;
    for (let i = 0; i < this.enemies.count; i++) {
      const e = items[i];
      if (exclude && exclude(e)) continue;
      const dx = e.x - x;
      const dy = e.y - y;
      const d2 = dx * dx + dy * dy;
      if (d2 < bestD) {
        bestD = d2;
        best = e;
      }
    }
    return best;
  }
}
