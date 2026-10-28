/**
 * 렌더링 + 입력 씬. 시뮬레이션(World)은 고정 간격으로 돌리고, 결과를 스프라이트 풀에 옮겨 그리기만 한다.
 */
import Phaser from 'phaser';
import { World, MAX_ENEMIES, MAX_GEMS, MAX_PROJECTILES, MAX_ENEMY_SHOTS, type GameEvent } from '../core/world';
import { StickController, VirtualStick, keysToVector } from '../core/joystick';
import { ENEMIES, ENEMY_KINDS } from '../data/enemies';
import { bakeTextures, charKey, enemyKey } from './textures';

export const VIEW_W = 540;
export const VIEW_H = 960;
const STEP = 1 / 60;
const MAX_STEPS_PER_FRAME = 5;
const MAX_PARTICLES = 140;
const CROWN = ENEMY_KINDS.indexOf('crown');
const METRONOME = ENEMY_KINDS.indexOf('metronome');

interface Particle {
  img: Phaser.GameObjects.Image;
  vx: number;
  vy: number;
  life: number;
}

interface Fx {
  kind: 'zap' | 'boom' | 'pulse';
  x: number;
  y: number;
  x2: number;
  y2: number;
  r: number;
  life: number;
  max: number;
  color: number;
}

export interface SceneHooks {
  onEvents?: (events: GameEvent[], world: World) => void;
  onFrame?: (world: World) => void;
}

export interface RenderOptions {
  lowFx: boolean;
  /** false 면 화면 흔들림·번쩍임 모두 끔 (접근성) */
  shake: boolean;
  /** 색약 모드: 적 탄·보스 표시를 고대비 색과 모양으로 */
  colorblind?: boolean;
}

export class GameScene extends Phaser.Scene {
  world: World | null = null;
  hooks: SceneHooks = {};
  opts: RenderOptions = { lowFx: false, shake: true, colorblind: false };
  paused = false;
  readonly stick = new VirtualStick(70, 0.12);
  readonly touches = new StickController(this.stick);
  /** 최근 프레임들의 로직(step 묶음) 비용 ms (지수 이동 평균) */
  logicMs = 0;
  /** step 1회 평균 비용 ms (지수 이동 평균). 60fps 에선 프레임당 1회 */
  stepMs = 0;
  /** 최근 실제 프레임 간격 ms (지수 이동 평균) */
  frameMs = 16.7;

  private acc = 0;
  private bg!: Phaser.GameObjects.TileSprite;
  private bg2!: Phaser.GameObjects.TileSprite;
  private playerImg!: Phaser.GameObjects.Image;
  private enemyImgs: Phaser.GameObjects.Image[] = [];
  private enemyImgKind: number[] = [];
  private projImgs: Phaser.GameObjects.Image[] = [];
  private gemImgs: Phaser.GameObjects.Image[] = [];
  private shotImgs: Phaser.GameObjects.Image[] = [];
  private particles: Particle[] = [];
  private freeParticles: Particle[] = [];
  private fx: Fx[] = [];
  private gfx!: Phaser.GameObjects.Graphics;
  private uiGfx!: Phaser.GameObjects.Graphics;
  private keys!: Record<'up' | 'down' | 'left' | 'right' | 'w' | 'a' | 's' | 'd', Phaser.Input.Keyboard.Key>;
  private prevCounts = { e: 0, p: 0, g: 0, s: 0 };
  ready = false;
  onReady?: () => void;

  constructor() {
    super('game');
  }

  create(): void {
    bakeTextures(this);
    this.bg2 = this.add.tileSprite(0, 0, VIEW_W, VIEW_H, 'stars_bg2').setOrigin(0).setScrollFactor(0).setDepth(-11);
    this.bg = this.add.tileSprite(0, 0, VIEW_W, VIEW_H, 'stars_bg').setOrigin(0).setScrollFactor(0).setDepth(-10);
    this.gfx = this.add.graphics().setDepth(2);
    this.uiGfx = this.add.graphics().setScrollFactor(0).setDepth(100);
    const mk = (n: number, tex: string, depth: number) =>
      Array.from({ length: n }, () => this.add.image(0, 0, tex).setVisible(false).setDepth(depth));
    this.gemImgs = mk(MAX_GEMS, 'gem0', 1);
    this.enemyImgs = mk(MAX_ENEMIES, enemyKey('drop'), 5);
    this.enemyImgKind = new Array(MAX_ENEMIES).fill(0);
    this.shotImgs = mk(MAX_ENEMY_SHOTS, 'shot', 7);
    this.projImgs = mk(MAX_PROJECTILES, 'p_bolt', 7);
    this.playerImg = this.add.image(0, 0, charKey('lumi', 0)).setDepth(6).setOrigin(0.5, 0.7).setVisible(false);
    for (let i = 0; i < MAX_PARTICLES; i++) {
      this.freeParticles.push({ img: this.add.image(0, 0, 'spark').setVisible(false).setDepth(8), vx: 0, vy: 0, life: 0 });
    }

    const kb = this.input.keyboard!;
    const K = Phaser.Input.Keyboard.KeyCodes;
    this.keys = {
      up: kb.addKey(K.UP, false), down: kb.addKey(K.DOWN, false), left: kb.addKey(K.LEFT, false), right: kb.addKey(K.RIGHT, false),
      w: kb.addKey(K.W, false), a: kb.addKey(K.A, false), s: kb.addKey(K.S, false), d: kb.addKey(K.D, false),
    };
    this.input.addPointer(2);
    // 멀티터치: 조이스틱은 한 손가락만, 그 손가락이 떨어지면 남은 손가락이 이어받는다 (StickController)
    this.input.on('pointerdown', (p: Phaser.Input.Pointer) => this.touches.pointerDown(p.id, p.x, p.y, this.canMove()));
    this.input.on('pointermove', (p: Phaser.Input.Pointer) => this.touches.pointerMove(p.id, p.x, p.y));
    // touchcancel 도 Phaser 에선 pointerup 으로 온다
    const end = (p: Phaser.Input.Pointer) => this.touches.pointerUp(p.id, this.canMove());
    this.input.on('pointerup', end);
    this.input.on('pointerupoutside', end);
    const cancel = () => this.touches.cancelAll();
    this.game.events.on(Phaser.Core.Events.BLUR, cancel);
    this.game.events.on(Phaser.Core.Events.HIDDEN, cancel);
    // 화면 회전·크기 변경: 좌표계가 바뀌므로 잡고 있던 조이스틱을 놓는다
    this.scale.on(Phaser.Scale.Events.RESIZE, cancel);
    this.scale.on(Phaser.Scale.Events.ORIENTATION_CHANGE, cancel);

    this.ready = true;
    this.onReady?.();
  }

  private canMove(): boolean {
    return !!this.world && !this.paused && this.world.state === 'playing';
  }

  /** 일시정지 해제 (누르고 있던 손가락이 있으면 바로 조이스틱으로) */
  resume(): void {
    this.paused = false;
    this.touches.resume();
  }

  startRun(world: World, character: string, costume: number): void {
    this.world = world;
    this.bg2.setTexture(world.stage.bgFar);
    this.cameras.main.setBackgroundColor(world.stage.bgColor);
    this.paused = false;
    this.acc = 0;
    this.touches.cancelAll();
    this.playerImg.setTexture(charKey(character, costume)).setVisible(true);
    this.cameras.main.setScroll(world.player.x - VIEW_W / 2, world.player.y - VIEW_H / 2);
    this.clearFx();
  }

  endRun(): void {
    this.world = null;
    this.bg2.setTexture('stars_bg2');
    this.cameras.main.setBackgroundColor(0x0f0c24);
    this.playerImg.setVisible(false);
    this.touches.cancelAll();
    for (const arr of [this.enemyImgs, this.projImgs, this.gemImgs, this.shotImgs]) for (const im of arr) im.setVisible(false);
    this.prevCounts = { e: 0, p: 0, g: 0, s: 0 };
    this.clearFx();
    this.gfx.clear();
    this.uiGfx.clear();
  }

  private clearFx(): void {
    for (const p of this.particles) {
      p.img.setVisible(false);
      this.freeParticles.push(p);
    }
    this.particles = [];
    this.fx = [];
  }

  override update(_time: number, smoothedMs: number): void {
    // Phaser 의 delta 는 '부드럽게' 보정되어, 창이 포커스를 잃었거나 시작 직후 120프레임 동안 목표(16.7ms)로 잘린다.
    // 그대로 쓰면 30fps 기기에서 게임 시간이 실제보다 느리게 흐르므로, 시뮬레이션은 실제 경과(rawDelta)로 돌린다.
    const raw = this.game.loop.rawDelta || smoothedMs;
    const dt = Math.min(raw / 1000, 0.1);
    this.frameMs = this.frameMs * 0.9 + Math.min(raw, 250) * 0.1;
    const cam = this.cameras.main;
    const w = this.world;
    if (!w) {
      // 로비: 배경만 천천히 흐른다
      cam.scrollY -= 12 * dt;
      this.drawBackground();
      return;
    }
    if (!this.paused && w.state === 'playing') {
      this.readInput(w);
      this.acc += dt;
      let steps = 0;
      const t0 = performance.now();
      while (this.acc >= STEP && steps < MAX_STEPS_PER_FRAME && w.state === 'playing') {
        w.step(STEP);
        this.acc -= STEP;
        steps++;
      }
      if (steps === MAX_STEPS_PER_FRAME) this.acc = 0; // 너무 밀리면 따라잡기 포기 (느린 기기 보호)
      const spent = performance.now() - t0;
      this.logicMs = this.logicMs * 0.9 + spent * 0.1;
      if (steps > 0) this.stepMs = this.stepMs * 0.9 + (spent / steps) * 0.1;
    }
    const events = w.drainEvents();
    if (events.length) {
      this.handleEvents(events, w);
      this.hooks.onEvents?.(events, w);
    }
    // 카메라는 부드럽게 따라간다
    const k = Math.min(1, dt * 8);
    cam.scrollX += (w.player.x - VIEW_W / 2 - cam.scrollX) * k;
    cam.scrollY += (w.player.y - VIEW_H / 2 - cam.scrollY) * k;
    this.drawBackground();
    this.syncSprites(w, dt);
    this.updateFx(dt);
    this.drawOverlay(w);
    this.hooks.onFrame?.(w);
  }

  private readInput(w: World): void {
    const k = this.keys;
    const kv = keysToVector(k.up.isDown || k.w.isDown, k.down.isDown || k.s.isDown, k.left.isDown || k.a.isDown, k.right.isDown || k.d.isDown);
    w.input = kv.x !== 0 || kv.y !== 0 ? kv : this.stick.vector();
  }

  private drawBackground(): void {
    const cam = this.cameras.main;
    this.bg.tilePositionX = cam.scrollX;
    this.bg.tilePositionY = cam.scrollY;
    this.bg2.tilePositionX = cam.scrollX * 0.4;
    this.bg2.tilePositionY = cam.scrollY * 0.4;
  }

  private syncSprites(w: World, dt: number): void {
    const p = w.player;
    const t = w.time;
    this.playerImg.setPosition(p.x, p.y);
    if (p.faceX !== 0) this.playerImg.setFlipX(p.faceX < 0);
    this.playerImg.setAlpha(p.invuln > 0 && Math.floor(t * 20) % 2 === 0 ? 0.45 : 1);
    this.playerImg.setScale(1, p.moving ? 1 + Math.sin(t * 18) * 0.05 : 1);

    // 적
    const ec = w.enemies.count;
    for (let i = 0; i < ec; i++) {
      const e = w.enemies.items[i];
      const im = this.enemyImgs[i];
      if (this.enemyImgKind[i] !== e.kindIndex || !im.visible) {
        im.setTexture(enemyKey(e.kind)).setRotation(0);
        this.enemyImgKind[i] = e.kindIndex;
        im.setVisible(true);
      }
      im.setPosition(e.x, e.y);
      im.setFlipX(e.x > p.x);
      const bob = 1 + Math.sin(t * 8 + e.uid) * 0.06;
      im.setScale(bob, 2 - bob);
      if (e.flash > 0) im.setTintFill(0xffffff);
      else if (im.isTinted) im.clearTint();
      if (e.kindIndex === CROWN && e.aiState === 1) im.setTint(0xff8a80); // 돌진 예고
      else if (e.kindIndex === METRONOME) im.setRotation(Math.sin(e.aiX * 3) * 0.25);
    }
    for (let i = ec; i < this.prevCounts.e; i++) this.enemyImgs[i].setVisible(false);
    this.prevCounts.e = ec;

    // 보석·아이템
    const gc = w.gems.count;
    for (let i = 0; i < gc; i++) {
      const g = w.gems.items[i];
      const im = this.gemImgs[i];
      const tex = g.kind === 'xp' ? (g.value >= 10 ? 'gem2' : g.value >= 3 ? 'gem1' : 'gem0') : `item_${g.kind}`;
      // 보석 단계는 색뿐 아니라 크기로도 구분 (색약 배려)
      if (im.texture.key !== tex) im.setTexture(tex).setScale(tex === 'gem2' ? 1.35 : tex === 'gem1' ? 1.15 : 1);
      im.setVisible(true).setPosition(g.x, g.y);
    }
    for (let i = gc; i < this.prevCounts.g; i++) this.gemImgs[i].setVisible(false);
    this.prevCounts.g = gc;

    // 적 탄
    const sc = w.shots.count;
    for (let i = 0; i < sc; i++) {
      const s = w.shots.items[i];
      const im = this.shotImgs[i];
      const key = this.opts.colorblind ? 'shot_cb' : 'shot';
      if (im.texture.key !== key) im.setTexture(key);
      im.setVisible(true).setPosition(s.x, s.y);
    }
    for (let i = sc; i < this.prevCounts.s; i++) this.shotImgs[i].setVisible(false);
    this.prevCounts.s = sc;

    // 투사체
    const g = this.gfx;
    g.clear();
    const pc = w.projectiles.count;
    for (let i = 0; i < pc; i++) {
      const pr = w.projectiles.items[i];
      const im = this.projImgs[i];
      switch (pr.kind) {
        case 'ring':
          im.setVisible(false);
          g.lineStyle(6, 0x84ffff, Math.max(0, 1 - pr.age / pr.life) * 0.8);
          g.strokeCircle(pr.x, pr.y, pr.radius);
          continue;
        case 'aura':
          im.setVisible(false);
          g.fillStyle(0xfff59d, 0.1 + Math.sin(t * 6) * 0.03);
          g.fillCircle(pr.x, pr.y, pr.radius);
          g.lineStyle(2, 0xfff59d, 0.35);
          g.strokeCircle(pr.x, pr.y, pr.radius);
          continue;
        case 'comet': {
          // a = 낙하 시간. 낙하 중에는 그림자 + 떨어지는 혜성
          const fall = Math.max(0, 1 - pr.age / pr.a);
          g.fillStyle(0xff7043, 0.25);
          g.fillCircle(pr.x, pr.y, pr.radius * (1 - fall * 0.5));
          im.setTexture('p_comet').setVisible(fall > 0).setPosition(pr.x + fall * 120, pr.y - fall * 380).setRotation(0).setScale(1).setAlpha(1);
          continue;
        }
        case 'mine': {
          if (im.texture.key !== 'p_mine') im.setTexture('p_mine');
          // 무장 전엔 흐리게, 무장 후엔 깜빡임
          const armed = pr.age >= 0.4;
          im.setVisible(true).setPosition(pr.x, pr.y).setRotation(0).setScale(1).setAlpha(armed ? 0.75 + Math.sin(pr.age * 12) * 0.25 : 0.45);
          continue;
        }
        case 'slash': {
          im.setVisible(false);
          const k = Math.max(0, 1 - pr.age / pr.life);
          g.fillStyle(0xe0f7fa, 0.35 * k);
          g.slice(pr.x, pr.y, pr.radius, pr.b - Math.PI / 2, pr.b + Math.PI / 2, false);
          g.fillPath();
          g.lineStyle(4, 0xffffff, 0.8 * k);
          g.beginPath();
          g.arc(pr.x, pr.y, pr.radius * (0.7 + 0.3 * (1 - k)), pr.b - Math.PI / 2, pr.b + Math.PI / 2, false);
          g.strokePath();
          continue;
        }
        case 'homing':
          if (im.texture.key !== 'p_note') im.setTexture('p_note');
          im.setVisible(true).setPosition(pr.x, pr.y).setRotation(Math.atan2(pr.vy, pr.vx) * 0.3).setScale(pr.radius / 9).setAlpha(1);
          continue;
        case 'beam':
          if (im.texture.key !== 'p_beam') im.setTexture('p_beam');
          im.setVisible(true).setPosition(pr.x, pr.y).setRotation(Math.atan2(pr.vy, pr.vx)).setScale(1.4, pr.radius / 6).setAlpha(1);
          continue;
        case 'orbit':
          if (im.texture.key !== 'p_orbit') im.setTexture('p_orbit');
          im.setVisible(true).setPosition(pr.x, pr.y).setRotation(t * 6).setScale(pr.radius / 11).setAlpha(1);
          continue;
        case 'ribbon':
          if (im.texture.key !== 'p_ribbon') im.setTexture('p_ribbon');
          im.setVisible(true).setPosition(pr.x, pr.y).setRotation(pr.age * 14).setScale(pr.radius / 13).setAlpha(1);
          continue;
        default:
          if (im.texture.key !== 'p_bolt') im.setTexture('p_bolt');
          im.setVisible(true).setPosition(pr.x, pr.y).setRotation(pr.age * 10).setScale(pr.radius / 8).setAlpha(1);
      }
    }
    for (let i = pc; i < this.prevCounts.p; i++) this.projImgs[i].setVisible(false);
    this.prevCounts.p = pc;

    // 보스 체력바
    for (let i = 0; i < ec; i++) {
      const e = w.enemies.items[i];
      if (!e.boss) continue;
      const bw = e.radius * 2.4;
      g.fillStyle(0x000000, 0.6);
      g.fillRect(e.x - bw / 2, e.y - e.radius - 30, bw, 7);
      g.fillStyle(0xff5252, 1);
      g.fillRect(e.x - bw / 2, e.y - e.radius - 30, (bw * Math.max(0, e.hp)) / e.maxHp, 7);
      if (e.kindIndex === CROWN && e.aiState === 1) {
        // 돌진 예고선
        g.lineStyle(this.opts.colorblind ? 5 : 3, this.opts.colorblind ? 0xffd400 : 0xff5252, this.opts.colorblind ? 0.85 : 0.5);
        g.lineBetween(e.x, e.y, e.x + e.aiX * 0.6, e.y + e.aiY * 0.6);
      }
    }

    // 파티클
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const pt = this.particles[i];
      pt.life -= dt;
      if (pt.life <= 0) {
        pt.img.setVisible(false);
        this.freeParticles.push(pt);
        this.particles[i] = this.particles[this.particles.length - 1];
        this.particles.pop();
        continue;
      }
      pt.img.x += pt.vx * dt;
      pt.img.y += pt.vy * dt;
      pt.img.setAlpha(Math.min(1, pt.life * 3));
    }
  }

  private burst(x: number, y: number, color: number, n: number, speed = 120): void {
    if (this.opts.lowFx) return;
    for (let i = 0; i < n; i++) {
      const pt = this.freeParticles.pop();
      if (!pt) return;
      const a = Math.random() * Math.PI * 2;
      const s = speed * (0.4 + Math.random() * 0.6);
      pt.vx = Math.cos(a) * s;
      pt.vy = Math.sin(a) * s;
      pt.life = 0.3 + Math.random() * 0.2;
      pt.img.setPosition(x, y).setTint(color).setVisible(true).setAlpha(1).setScale(0.6 + Math.random() * 0.6);
      this.particles.push(pt);
    }
  }

  private handleEvents(events: GameEvent[], w: World): void {
    const cam = this.cameras.main;
    let kills = 0;
    for (const ev of events) {
      switch (ev.type) {
        case 'kill':
          if (kills++ < 12) this.burst(ev.x, ev.y, ENEMIES[ENEMY_KINDS[ev.v ?? 0]].color, 4);
          break;
        case 'zap':
          this.fx.push({ kind: 'zap', x: ev.x, y: ev.y, x2: ev.x2 ?? ev.x, y2: ev.y2 ?? ev.y, r: 0, life: 0.15, max: 0.15, color: 0xb9f6ff });
          break;
        case 'boom':
          this.fx.push({ kind: 'boom', x: ev.x, y: ev.y, x2: 0, y2: 0, r: ev.v ?? 50, life: 0.3, max: 0.3, color: 0xffab40 });
          if (this.opts.shake && !this.opts.lowFx) cam.shake(60, 0.002);
          break;
        case 'hurt':
          if (this.opts.shake) {
            cam.shake(100, 0.006);
            cam.flash(80, 120, 20, 40);
          }
          break;
        case 'evolve':
          this.burst(w.player.x, w.player.y, 0xffd54f, 24, 220);
          this.fx.push({ kind: 'pulse', x: w.player.x, y: w.player.y, x2: 0, y2: 0, r: 220, life: 0.7, max: 0.7, color: 0xffd54f });
          break;
        case 'levelup':
        case 'chest':
        case 'revive':
          this.fx.push({ kind: 'pulse', x: w.player.x, y: w.player.y, x2: 0, y2: 0, r: 120, life: 0.45, max: 0.45, color: 0xfff59d });
          break;
        case 'bossSpawn':
          if (this.opts.shake) cam.shake(400, 0.01);
          break;
        case 'bossKill':
          this.burst(ev.x, ev.y, 0xffd54f, 30, 260);
          if (this.opts.shake) cam.shake(300, 0.012);
          break;
        case 'heal':
          this.burst(ev.x, ev.y, 0xff6f91, 8);
          break;
      }
    }
  }

  private updateFx(dt: number): void {
    const g = this.gfx;
    for (let i = this.fx.length - 1; i >= 0; i--) {
      const f = this.fx[i];
      f.life -= dt;
      if (f.life <= 0) {
        this.fx.splice(i, 1);
        continue;
      }
      const k = f.life / f.max;
      if (f.kind === 'zap') {
        g.lineStyle(3, f.color, k);
        // 지그재그 번개
        const mx = (f.x + f.x2) / 2 + (Math.random() - 0.5) * 16;
        const my = (f.y + f.y2) / 2 + (Math.random() - 0.5) * 16;
        g.lineBetween(f.x, f.y, mx, my);
        g.lineBetween(mx, my, f.x2, f.y2);
      } else if (f.kind === 'boom') {
        g.fillStyle(f.color, k * 0.5);
        g.fillCircle(f.x, f.y, f.r * (1.1 - k * 0.3));
      } else {
        g.lineStyle(4, f.color, k);
        g.strokeCircle(f.x, f.y, f.r * (1 - k) + 20);
      }
    }
  }

  private drawOverlay(w: World): void {
    const g = this.uiGfx;
    g.clear();
    if (this.stick.active && w.state === 'playing' && !this.paused) {
      g.fillStyle(0xffffff, 0.08);
      g.fillCircle(this.stick.originX, this.stick.originY, this.stick.radius);
      g.lineStyle(2, 0xffffff, 0.25);
      g.strokeCircle(this.stick.originX, this.stick.originY, this.stick.radius);
      g.fillStyle(0xfff59d, 0.55);
      g.fillCircle(this.stick.knobX, this.stick.knobY, 26);
    }
    // 화면 밖 보스 방향 표시
    const cam = this.cameras.main;
    for (let i = 0; i < w.enemies.count; i++) {
      const e = w.enemies.items[i];
      if (!e.boss) continue;
      const sx = e.x - cam.scrollX;
      const sy = e.y - cam.scrollY;
      if (sx > 0 && sx < VIEW_W && sy > 0 && sy < VIEW_H) continue;
      const cx = Phaser.Math.Clamp(sx, 24, VIEW_W - 24);
      const cy = Phaser.Math.Clamp(sy, 110, VIEW_H - 24);
      if (this.opts.colorblind) {
        // 색 대신 모양: 보스 쪽을 가리키는 노란 삼각형 + 검은 테두리
        const a = Math.atan2(sy - cy, sx - cx);
        const pts = [0, 2.4, -2.4].map((o) => new Phaser.Math.Vector2(cx + Math.cos(a + o) * 14, cy + Math.sin(a + o) * 14));
        g.fillStyle(0xffd400, 1);
        g.fillTriangle(pts[0].x, pts[0].y, pts[1].x, pts[1].y, pts[2].x, pts[2].y);
        g.lineStyle(2, 0x000000, 1);
        g.strokeTriangle(pts[0].x, pts[0].y, pts[1].x, pts[1].y, pts[2].x, pts[2].y);
      } else {
        g.fillStyle(0xff5252, 0.9);
        g.fillCircle(cx, cy, 10);
      }
    }
  }
}
