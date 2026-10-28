import Phaser from 'phaser';
import { beatPhase, perceivedT0, RhythmTracker, type BeatGrid, type JudgedTap } from '../core/beat';
import { pathCell, pathPoint } from '../core/conveyor';
import { GameEngine, type BoosterKind, type GameEvent, type LaunchResult, type LaunchSource, type Robot } from '../core/engine';
import type { StringKey } from '../core/i18n';
import type { LevelData } from '../core/level';
import { PauseState, type PauseReason } from '../core/pause';
import { PALETTE } from '../core/palette';
import { suggestLaunch } from '../core/solver';
import { sound } from './audio';
import { computeLayout, laneSlot, pathToScreen, type Layout, type Rect } from './layout';
import { buildTextures } from './textures';

export interface SceneHooks {
  onWin(engine: GameEngine, rhythm: RhythmTracker): void;
  onLose(engine: GameEngine): void;
  onChange(engine: GameEngine): void;
  onToast(key: StringKey): void;
  /** 출발 탭의 박자 판정 */
  onJudge?(tap: JudgedTap): void;
  /** 엔진 이벤트 (튜토리얼 진행용) */
  onGameEvent?(ev: GameEvent): void;
}

export interface StartOptions {
  hint: boolean;
  colorGlyphs: boolean;
  /** 사용자 오디오 지연 보정(ms) */
  audioOffsetMs?: number;
  /** 화면 흔들림·번쩍임 줄이기 */
  reduceMotion?: boolean;
  /** 로봇 꾸미기 스킨 (얼굴 텍스처만 바뀜) */
  skin?: string;
}

/** 레벨을 새로 시작해도 유지되는 '환경' 일시정지 사유 (탭 숨김·가로 화면) */
const ENV_PAUSES: PauseReason[] = ['hidden', 'rotate'];

type Mode = 'lane' | 'slot' | 'belt';

interface RobotView {
  id: number;
  c: number;
  mode: Mode;
  box: Phaser.GameObjects.Container;
  label: Phaser.GameObjects.Text;
  tx: number;
  ty: number;
  tr: number;
  r: number;
  launchAt: number;
  fromX: number;
  fromY: number;
}

interface Beam {
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  color: number;
  life: number;
}

const BG = 0x14112b;
const LAUNCH_BLEND_MS = 140;

export class GameScene extends Phaser.Scene {
  engine: GameEngine | null = null;
  private hooks: SceneHooks | null = null;
  private opts: StartOptions = { hint: false, colorGlyphs: false };
  private layout!: Layout;
  private root!: Phaser.GameObjects.Container;
  private blockLayer!: Phaser.GameObjects.Container;
  private robotLayer!: Phaser.GameObjects.Container;
  private blocks: (Phaser.GameObjects.Image | null)[] = [];
  /** 앰프 블록(2타) 덮개 */
  private ampCovers = new Map<number, Phaser.GameObjects.Image>();
  /** 색 기호 (설정에서 켰을 때 블록 위) */
  private glyphs = new Map<number, Phaser.GameObjects.Image>();
  private gTunnel!: Phaser.GameObjects.Graphics;
  private views = new Map<number, RobotView>();
  private gStatic!: Phaser.GameObjects.Graphics;
  private gSlots!: Phaser.GameObjects.Graphics;
  private lightLayer!: Phaser.GameObjects.Container;
  private beltLights: Phaser.GameObjects.Image[] = [];
  private pathPts: { x: number; y: number }[] = [];
  private gBeams!: Phaser.GameObjects.Graphics;
  private gHint!: Phaser.GameObjects.Graphics;
  private laneMore: Phaser.GameObjects.Text[] = [];
  private emitter!: Phaser.GameObjects.Particles.ParticleEmitter;
  private beams: Beam[] = [];
  private acc = 0;
  /** 일시정지 사유 집합: 모든 사유가 풀려야 진행 */
  readonly pauses = new PauseState();
  /** 이번 판의 박자 판정 */
  rhythm = new RhythmTracker();
  private gBeat!: Phaser.GameObjects.Graphics;
  private judgeText!: Phaser.GameObjects.Text;
  /** 음악이 없을 때 쓰는 자체 박자 격자 (소리를 꺼도 박자 표시·판정이 동작) */
  private freeGrid: BeatGrid = { bpm: 112, t0: 0 };
  private lastBeatNo = 0;
  private pending: LaunchSource | null = null;
  private idleMs = 0;
  private beatFlash = 0;
  private lightPhase = 0;
  private reveal: { t: number; order: number[] } | null = null;
  private ended = false;
  private loseTimer: Phaser.Time.TimerEvent | null = null;
  private nowMs = 0;

  constructor() {
    super('game');
  }

  create(): void {
    buildTextures(this);
    this.cameras.main.setBackgroundColor(BG);
    this.root = this.add.container(0, 0);
    this.gStatic = this.add.graphics();
    this.gSlots = this.add.graphics();
    this.blockLayer = this.add.container(0, 0);
    this.lightLayer = this.add.container(0, 0);
    this.robotLayer = this.add.container(0, 0);
    this.gBeams = this.add.graphics();
    this.gTunnel = this.add.graphics();
    this.gHint = this.add.graphics();
    this.gBeat = this.add.graphics();
    this.judgeText = this.add
      .text(0, 0, '', { fontFamily: 'sans-serif', fontSize: '40px', color: '#ffffff', fontStyle: 'bold', stroke: '#1b1733', strokeThickness: 8 })
      .setOrigin(0.5)
      .setResolution(2)
      .setDepth(20)
      .setVisible(false);
    this.root.add([this.gStatic, this.gSlots, this.blockLayer, this.lightLayer, this.robotLayer, this.gTunnel, this.gBeams, this.gBeat, this.gHint]);
    this.emitter = this.add.particles(0, 0, 'spark', {
      speed: { min: 80, max: 260 },
      lifespan: { min: 250, max: 520 },
      scale: { start: 0.55, end: 0 },
      alpha: { start: 1, end: 0 },
      gravityY: 380,
      blendMode: Phaser.BlendModes.ADD,
      emitting: false,
    });
    this.emitter.setDepth(10);
    // 판정은 프레임 시각이 아니라 입력 이벤트 시각(event.timeStamp)으로 한다 (프레임 지연만큼 늦게 판정되던 문제)
    this.input.on('pointerdown', (p: Phaser.Input.Pointer) => this.onPointer(p.x, p.y, p.event?.timeStamp || performance.now()));
    this.freeGrid = { bpm: sound.bpm, t0: performance.now() };
    this.game.events.emit('scene-ready', this);
  }

  // ---------------------------------------------------------------- level lifecycle

  startLevel(level: LevelData, hooks: SceneHooks, opts: StartOptions): void {
    this.clearLevel();
    this.engine = new GameEngine(level);
    this.hooks = hooks;
    this.opts = opts;
    this.acc = 0;
    // 메뉴·광고·팝업 사유는 새 판에서 지우고, 탭 숨김·가로 화면처럼 아직 유효한 환경 사유는 유지
    for (const r of this.pauses.list()) if (!ENV_PAUSES.includes(r)) this.pauses.remove(r);
    this.rhythm = new RhythmTracker();
    // 레벨(월드)별 배경 트랙. 음악이 꺼져 있어도 자체 박자 격자는 그 트랙 BPM 을 따른다
    sound.setTrack(level.track);
    if (this.freeGrid.bpm !== sound.bpm) this.setBpm(sound.bpm);
    this.pending = null;
    this.idleMs = 0;
    this.reveal = null;
    this.ended = false;
    this.hintLeftMs = 0;
    this.relayout();
    this.buildBlocks();
    this.sync(true);
    hooks.onChange(this.engine);
  }

  clearLevel(): void {
    // 재시작/나가기 시 이전 판의 트윈·파티클이 새 판(또는 파괴된 오브젝트)을 건드리지 않도록 정리
    this.tweens.killAll();
    this.emitter.killAll();
    this.judgeText.setVisible(false);
    this.gBeat.clear();
    this.loseTimer?.remove();
    this.loseTimer = null;
    this.reveal = null;
    this.pending = null;
    this.blockLayer.removeAll(true);
    this.robotLayer.removeAll(true);
    for (const t of this.laneMore) t.destroy();
    this.laneMore = [];
    this.blocks = [];
    this.ampCovers.clear();
    this.glyphs.clear();
    this.gTunnel.clear();
    this.views.clear();
    this.beams = [];
    this.gBeams.clear();
    this.gHint.clear();
    this.lightLayer.removeAll(true);
    this.beltLights = [];
    this.gSlots.clear();
    this.gStatic.clear();
    this.engine = null;
  }

  /** 진행 속도 배율 (항상 1. 개발 빌드의 디버그 훅만 바꾼다) */
  private speed = 1;

  get paused(): boolean {
    return this.pauses.paused;
  }

  isBusy(): boolean {
    return !this.engine || this.ended || this.paused;
  }

  /** 지금 기준 박자 격자: 음악이 나오면 오디오 시계, 아니면 자체 격자 */
  beatGrid(): BeatGrid {
    return sound.anchor() ?? this.freeGrid;
  }

  /** 판정·표시에 쓰는 '들리는' 박자 격자 (지연 보정 포함). 음악이 없으면 보정하지 않는다. */
  perceivedGrid(): BeatGrid {
    const a = sound.anchor();
    if (!a) return this.freeGrid;
    return { bpm: a.bpm, t0: perceivedT0(a, sound.systemLatencyMs(), this.opts.audioOffsetMs ?? 0) };
  }

  setBpm(bpm: number): void {
    this.freeGrid = { bpm, t0: performance.now() };
  }

  useBooster(kind: BoosterKind): boolean {
    const e = this.engine;
    if (!e || this.ended) return false;
    const ok = e.useBooster(kind);
    if (ok) {
      this.pending = null; // 리믹스 등으로 줄이 바뀌면 예약된 출발은 취소
      sound.booster();
      if (kind === 'extraSlot') this.relayout();
      this.sync(false);
      this.hooks?.onChange(e);
    }
    return ok;
  }

  continueGame(): boolean {
    const e = this.engine;
    if (!e || !e.continueGame()) return false;
    this.ended = false;
    this.relayout();
    e.drainEvents();
    this.sync(false);
    this.hooks?.onChange(e);
    return true;
  }

  // ---------------------------------------------------------------- layout & static drawing

  private relayout(): void {
    const e = this.engine!;
    const lvl = e.level;
    this.layout = computeLayout(lvl.width, lvl.height, e.lanes.length, e.slots.length);
    this.buildPath();
    const L = this.layout;
    const g = this.gStatic;
    g.clear();
    // 컨베이어 링
    g.fillStyle(0x0c0a1c, 1);
    g.fillRoundedRect(L.belt.x - 6, L.belt.y - 6, L.belt.w + 12, L.belt.h + 12, 26);
    g.fillStyle(0x2b2557, 1);
    g.fillRoundedRect(L.belt.x, L.belt.y, L.belt.w, L.belt.h, 22);
    g.lineStyle(2, 0x5a4fa8, 1);
    g.strokeRoundedRect(L.belt.x + 4, L.belt.y + 4, L.belt.w - 8, L.belt.h - 8, 18);
    // 보드 바탕 + 은은한 격자
    g.fillStyle(0x191535, 1);
    g.fillRect(L.bx - 2, L.by - 2, L.boardW + 4, L.boardH + 4);
    g.lineStyle(1, 0x241f48, 1);
    for (let x = 1; x < lvl.width; x++) g.lineBetween(L.bx + x * L.cell, L.by, L.bx + x * L.cell, L.by + L.boardH);
    for (let y = 1; y < lvl.height; y++) g.lineBetween(L.bx, L.by + y * L.cell, L.bx + L.boardW, L.by + y * L.cell);
    // 투입구 표시
    const entry = this.pathXY(0);
    g.fillStyle(0xffd93d, 0.9);
    g.fillTriangle(entry.x - 10, entry.y + L.ring / 2 + 16, entry.x + 10, entry.y + L.ring / 2 + 16, entry.x, entry.y + L.ring / 2 + 4);
    // 레인 바탕
    for (const lane of L.lanes) {
      g.fillStyle(0x221d45, 1);
      g.fillRoundedRect(lane.x, lane.y, lane.w, lane.h, 18);
      g.fillStyle(0x2f2860, 1);
      g.fillRoundedRect(lane.x + 6, lane.y + 6, lane.w - 12, 100, 14);
    }
    for (const t of this.laneMore) t.destroy();
    this.laneMore = L.lanes.map((lane) =>
      this.add
        .text(lane.x + lane.w / 2, lane.y + lane.h - 16, '', { fontFamily: 'sans-serif', fontSize: '20px', color: '#a9a3d9', fontStyle: 'bold' })
        .setOrigin(0.5)
        .setResolution(2),
    );
    this.root.add(this.laneMore);
    this.drawSlots();
    this.drawTunnels();
  }

  private drawSlots(): void {
    const e = this.engine!;
    const g = this.gSlots;
    g.clear();
    const danger = e.slotsUsed >= e.slots.length - 1;
    this.layout.slots.forEach((s, i) => {
      const filled = !!e.slots[i];
      g.fillStyle(filled ? 0x2f2860 : 0x1d1940, 1);
      g.fillRoundedRect(s.x, s.y, s.w, s.h, 14);
      g.lineStyle(3, danger ? 0xff5a6e : 0x4a418f, danger ? 0.95 : 0.8);
      g.strokeRoundedRect(s.x, s.y, s.w, s.h, 14);
    });
  }

  private buildBlocks(): void {
    const e = this.engine!;
    const L = this.layout;
    const { width, height } = e.board;
    const scale = (L.cell - 1) / 64;
    this.blocks = new Array(width * height).fill(null);
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const c = e.board.get(x, y);
        if (c < 0) continue;
        const img = this.add.image(L.bx + x * L.cell + L.cell / 2, L.by + y * L.cell + L.cell / 2, 'block').setScale(scale).setTint(PALETTE[c].hex);
        this.blockLayer.add(img);
        this.blocks[y * width + x] = img;
        if (e.board.hpAt(x, y) > 1) {
          const cover = this.add.image(img.x, img.y, 'amp').setScale(scale);
          this.blockLayer.add(cover);
          this.ampCovers.set(y * width + x, cover);
        }
        if (this.opts.colorGlyphs && this.textures.exists(`glyph-${c}`)) {
          const gl = this.add.image(img.x, img.y, `glyph-${c}`).setScale(scale).setTint(e.board.hpAt(x, y) > 1 ? 0xffffff : 0x1b1733).setAlpha(0.8); // 앰프 덮개(어두움) 위에서는 흰 기호
          this.blockLayer.add(gl);
          this.glyphs.set(y * width + x, gl);
        }
      }
    }
  }

  /** 방음 터널(월드 2): 사격 불가 구간을 어두운 덮개 + 빗금으로 표시 (로봇 위에 그려 '가려진' 느낌) */
  private drawTunnels(): void {
    const e = this.engine!;
    const g = this.gTunnel;
    g.clear();
    const { ring, cell } = this.layout;
    for (let i = 0; i < e.pathLen; i++) {
      if (!e.noFire[i]) continue;
      const p = this.pathXY(i);
      const side = pathCell(i, e.board.width, e.board.height).side;
      // 링 폭 × 칸 너비 상자를 이어 붙여 하나의 어두운 터널 + 빗금
      const horizontal = side === 'bottom' || side === 'top';
      const hw = (horizontal ? cell + 1 : ring) / 2;
      const hh = (horizontal ? ring : cell + 1) / 2;
      g.fillStyle(0x05030f, 0.72);
      g.fillRect(p.x - hw, p.y - hh, hw * 2, hh * 2);
      g.lineStyle(3, 0xa9a3d9, 0.7);
      g.lineBetween(p.x - hw * 0.6, p.y + hh * 0.6, p.x + hw * 0.6, p.y - hh * 0.6);
    }
  }

  private pathXY(i: number): { x: number; y: number } {
    const n = this.pathPts.length;
    return this.pathPts[((i % n) + n) % n];
  }

  /** 레이아웃이 바뀔 때마다 경로 화면 좌표와 조명 스프라이트를 다시 만든다. */
  private buildPath(): void {
    const e = this.engine!;
    const { width, height } = e.board;
    this.pathPts = Array.from({ length: e.pathLen }, (_, i) => {
      const p = pathPoint(i, width, height);
      return pathToScreen(this.layout, p.x, p.y, width, height);
    });
    this.lightLayer.removeAll(true);
    const scale = Math.max(2, this.layout.ring * 0.07) / 8;
    this.beltLights = this.pathPts.map((p) => this.add.image(p.x, p.y, 'spark').setScale(scale).setTint(0xffd93d));
    this.lightLayer.add(this.beltLights);
  }

  // ---------------------------------------------------------------- robots

  private makeView(r: Robot): RobotView {
    const body = this.add.image(0, 0, 'robot').setTint(PALETTE[r.c].hex);
    const skin = this.opts.skin && this.opts.skin !== 'classic' ? `face-${this.opts.skin}` : 'face';
    const face = this.add.image(0, 0, this.textures.exists(skin) ? skin : 'face');
    const label = this.add
      .text(0, 16, this.ammoText(r), { fontFamily: 'sans-serif', fontSize: '22px', color: '#ffffff', fontStyle: 'bold', stroke: '#1b1733', strokeThickness: 5 })
      .setOrigin(0.5)
      .setResolution(2);
    const box = this.add.container(0, 0, [body, face, label]);
    this.robotLayer.add(box);
    return { id: r.id, c: r.c, mode: 'lane', box, label, tx: 0, ty: 0, tr: 20, r: 0, launchAt: 0, fromX: 0, fromY: 0 };
  }

  private ammoText(r: Robot): string {
    return this.opts.colorGlyphs ? `${PALETTE[r.c].glyph}${r.ammo}` : String(r.ammo);
  }

  /** 엔진 상태에 맞춰 로봇 뷰의 목표 위치를 다시 잡는다. */
  private sync(snap: boolean): void {
    const e = this.engine!;
    const L = this.layout;
    const alive = new Set<number>();
    const place = (r: Robot, mode: Mode, x: number, y: number, rad: number, visible: boolean) => {
      alive.add(r.id);
      let v = this.views.get(r.id);
      let jump = snap;
      if (!v) {
        v = this.makeView(r);
        this.views.set(r.id, v);
        jump = true;
      }
      v.mode = mode;
      v.tx = x;
      v.ty = y;
      v.tr = rad;
      v.box.setVisible(visible);
      v.label.setText(this.ammoText(r));
      if (jump) {
        v.box.setPosition(x, y);
        v.r = rad;
      }
    };
    e.lanes.forEach((lane, li) => {
      lane.forEach((r, depth) => {
        const s = laneSlot(L.lanes[li], depth);
        place(r, 'lane', s.x, s.y, s.r, s.visible);
      });
      const hidden = lane.length - 3;
      this.laneMore[li]?.setText(hidden > 0 ? `+${hidden}` : '');
    });
    e.slots.forEach((r, i) => {
      if (!r) return;
      const s = L.slots[i];
      place(r, 'slot', s.x + s.w / 2, s.y + s.h / 2, Math.min(34, s.w * 0.42), true);
    });
    for (const r of e.belt) {
      alive.add(r.id);
      const v = this.views.get(r.id);
      if (v) {
        if (v.mode !== 'belt') {
          v.mode = 'belt';
          v.launchAt = this.nowMs;
          v.fromX = v.box.x;
          v.fromY = v.box.y;
        }
        v.tr = L.robotR;
        v.label.setText(this.ammoText(r));
      }
    }
    for (const [id, v] of this.views) {
      if (!alive.has(id)) {
        v.box.destroy();
        this.views.delete(id);
      }
    }
    this.drawSlots();
  }

  // ---------------------------------------------------------------- input

  private onPointer(x: number, y: number, timeStamp: number): void {
    sound.unlock();
    const e = this.engine;
    if (!e || this.ended || this.paused || e.status !== 'playing') return;
    this.idleMs = 0;
    this.gHint.clear();
    const L = this.layout;
    const inside = (r: Rect, pad = 6) => x >= r.x - pad && x <= r.x + r.w + pad && y >= r.y - pad && y <= r.y + r.h + pad;
    const slot = L.slotHits.findIndex((s) => inside(s, 0));
    if (slot >= 0) {
      if (e.slots[slot]) this.judgeLaunch(this.tryLaunch({ kind: 'slot', slot }), timeStamp, L.slots[slot].x + L.slots[slot].w / 2, L.slots[slot].y);
      return;
    }
    const lane = L.lanes.findIndex((l) => inside(l));
    if (lane < 0) return;
    let depth = 0;
    if (e.scoutArmed) {
      let best = Infinity;
      e.lanes[lane].forEach((_, d) => {
        const s = laneSlot(L.lanes[lane], d);
        const dist = Math.abs(s.y - y);
        if (s.visible && dist < best) {
          best = dist;
          depth = d;
        }
      });
    }
    this.judgeLaunch(this.tryLaunch({ kind: 'lane', lane, depth }), timeStamp, L.lanes[lane].x + L.lanes[lane].w / 2, L.lanes[lane].y);
  }

  /** 출발에 성공(또는 투입구 대기 예약)한 탭만 박자 판정 */
  private judgeLaunch(res: LaunchResult, timeStamp: number, x: number, y: number): void {
    if (res !== 'ok' && res !== 'entryBusy') return;
    const a = sound.anchor();
    const tap = a
      ? this.rhythm.judgeTap(a, timeStamp, sound.systemLatencyMs(), this.opts.audioOffsetMs ?? 0)
      : this.rhythm.judgeTap(this.freeGrid, timeStamp);
    this.showJudgement(tap, x, y);
    this.hooks?.onJudge?.(tap);
  }

  private showJudgement(tap: JudgedTap, x: number, y: number): void {
    const colors = { perfect: '#ffd93d', great: '#4cc9f0', good: '#8be04e', miss: '#a9a3d9' };
    const label = { perfect: 'PERFECT', great: 'GREAT', good: 'GOOD', miss: 'MISS' }[tap.judgement];
    const t = this.judgeText;
    this.tweens.killTweensOf(t);
    t.setText(tap.combo >= 2 ? `${label} ×${tap.combo}` : label)
      .setColor(colors[tap.judgement])
      .setPosition(x, y - 10)
      .setAlpha(1)
      .setScale(this.opts.reduceMotion ? 1 : 1.25)
      .setVisible(true);
    this.tweens.add({ targets: t, y: y - 50, scale: 1, alpha: 0, delay: 250, duration: 450, onComplete: () => t.setVisible(false) });
    if (tap.judgement === 'perfect') sound.tap();
  }

  tryLaunch(from: LaunchSource): LaunchResult {
    const e = this.engine!;
    const res = e.launch(from);
    if (res === 'ok') {
      sound.launch();
      this.afterEngineChange();
    } else if (res === 'entryBusy') {
      // 다음 칸 이동 후 자동 출발. 이미 예약이 있으면 덮어쓰지 않고 이 탭은 판정하지 않는다
      if (this.pending) return 'empty';
      this.pending = from;
    } else if (res === 'beltFull') {
      sound.error();
      this.hooks?.onToast('hud.beltFull');
      if (!this.opts.reduceMotion) this.cameras.main.shake(90, 0.004);
    } else if (res === 'locked') {
      sound.error();
      this.hooks?.onToast('hud.locked');
    }
    return res;
  }

  private afterEngineChange(): void {
    const e = this.engine!;
    this.handleEvents(e.drainEvents());
    this.sync(false);
    this.hooks?.onChange(e);
  }

  // ---------------------------------------------------------------- simulation & effects

  override update(time: number, delta: number): void {
    if (import.meta.env.DEV) {
      // 개발 빌드: 갱신 비용 측정 (디버그 훅/성능 테스트용). 배포 빌드에서는 제거된다.
      const t0 = performance.now();
      this.step(time, delta);
      this.events.emit('dev-cost', performance.now() - t0);
    } else this.step(time, delta);
  }

  private step(_time: number, delta: number): void {
    this.nowMs += delta;
    const e = this.engine;
    if (!e) return;
    const dt = Math.min(delta, 100);

    if (this.reveal) this.updateReveal(dt);
    if (!this.paused && !this.ended && e.status === 'playing') {
      this.acc += dt * this.speed;
      this.idleMs += dt;
      if (this.hintLeftMs > 0) this.hintLeftMs = Math.max(0, this.hintLeftMs - dt);
      const step = e.level.stepMs;
      while (this.acc >= step && e.status === 'playing') {
        this.acc -= step;
        e.tick();
        if (this.pending) {
          const p = this.pending;
          this.pending = null;
          if (e.launch(p) === 'ok') sound.launch();
        }
        this.afterEngineChange();
      }
    }
    this.updateRobots(dt);
    this.drawBeat();
    this.drawLights(dt);
    this.drawBeams(dt);
    if (this.opts.hint || this.hintActive()) this.drawHint();
    else this.gHint.clear();
  }

  private handleEvents(events: GameEvent[]): void {
    for (const ev of events) {
      this.hooks?.onGameEvent?.(ev);
      switch (ev.type) {
        case 'shot': {
          const L = this.layout;
          const e = this.engine!;
          const img = this.blocks[ev.y * e.board.width + ev.x];
          const bx = L.bx + ev.x * L.cell + L.cell / 2;
          const by = L.by + ev.y * L.cell + L.cell / 2;
          const cover = this.ampCovers.get(ev.y * e.board.width + ev.x);
          if (!ev.destroyed) {
            // 앰프 블록 첫 명중: 덮개만 벗겨진다
            if (cover) {
              this.ampCovers.delete(ev.y * e.board.width + ev.x);
              this.tweens.add({ targets: cover, scale: cover.scale * 1.5, alpha: 0, duration: 200, onComplete: () => cover.destroy() });
            }
            if (img) this.tweens.add({ targets: img, alpha: 0.55, yoyo: true, duration: 90 });
          } else if (img) {
            img.setVisible(false);
            this.glyphs.get(ev.y * e.board.width + ev.x)?.setVisible(false);
          }
          const v = this.views.get(ev.robotId);
          if (v) this.beams.push({ x1: v.box.x, y1: v.box.y, x2: bx, y2: by, color: PALETTE[ev.color].hex, life: 1 });
          this.emitter.setParticleTint(PALETTE[ev.color].hex);
          this.emitter.explode(6, bx, by);
          sound.shot(ev.color);
          break;
        }
        case 'depleted': {
          const v = this.views.get(ev.robotId);
          if (v) {
            this.views.delete(ev.robotId);
            this.emitter.setParticleTint(PALETTE[v.c].hex);
            this.emitter.explode(10, v.box.x, v.box.y);
            this.tweens.add({ targets: v.box, scale: v.box.scale * 1.6, alpha: 0, duration: 220, onComplete: () => v.box.destroy() });
          }
          sound.depleted();
          break;
        }
        case 'toSlot':
          sound.toSlot();
          break;
        case 'won':
          this.onWon();
          break;
        case 'lost':
          this.onLost();
          break;
        default:
          break;
      }
    }
  }

  private onWon(): void {
    this.ended = true;
    sound.win();
    for (const v of this.views.values()) {
      if (v.mode === 'belt') this.tweens.add({ targets: v.box, alpha: 0, scale: 0, duration: 300 });
    }
    // 원본 픽셀아트를 중앙부터 퍼지듯 다시 채워 '완성' 연출
    const e = this.engine!;
    const { width, height } = e.board;
    const cx = (width - 1) / 2;
    const cy = (height - 1) / 2;
    const order = this.blocks
      .map((img, i) => ({ img, i }))
      .filter((o) => o.img)
      .sort((a, b) => {
        const da = Math.hypot((a.i % width) - cx, Math.floor(a.i / width) - cy);
        const db = Math.hypot((b.i % width) - cx, Math.floor(b.i / width) - cy);
        return da - db;
      })
      .map((o) => o.i);
    this.reveal = { t: 0, order };
    void height;
  }

  private updateReveal(dt: number): void {
    const r = this.reveal!;
    const DURATION = 900;
    const prev = Math.floor((r.t / DURATION) * r.order.length);
    r.t += dt;
    const now = Math.min(r.order.length, Math.floor((r.t / DURATION) * r.order.length));
    const L = this.layout;
    const w = this.engine!.board.width;
    for (let k = prev; k < now; k++) {
      const i = r.order[k];
      const img = this.blocks[i];
      if (!img) continue;
      img.setVisible(true).setAlpha(0.2);
      this.glyphs.get(i)?.setVisible(true);
      this.tweens.add({ targets: img, alpha: 1, duration: 200 });
      if (k % 7 === 0) {
        this.emitter.setParticleTint(0xffffff);
        this.emitter.explode(2, L.bx + (i % w) * L.cell + L.cell / 2, L.by + Math.floor(i / w) * L.cell + L.cell / 2);
      }
    }
    if (r.t >= DURATION + 500) {
      this.reveal = null;
      this.hooks?.onWin(this.engine!, this.rhythm);
    }
  }

  private onLost(): void {
    this.ended = true;
    sound.lose();
    if (!this.opts.reduceMotion) this.cameras.main.shake(240, 0.008);
    const e = this.engine;
    this.loseTimer = this.time.delayedCall(650, () => {
      this.loseTimer = null;
      if (e && this.engine === e) this.hooks?.onLose(e);
    });
  }

  private updateRobots(dt: number): void {
    const e = this.engine!;
    const k = Math.min(1, dt * 0.018);
    const t = Math.min(1, this.acc / e.level.stepMs);
    const beltById = new Map(e.belt.map((r) => [r.id, r]));
    for (const v of this.views.values()) {
      const br = beltById.get(v.id);
      if (br && v.mode === 'belt') {
        let x: number;
        let y: number;
        if (br.pos === 0) {
          const p = this.pathXY(0);
          const lt = Math.min(1, (this.nowMs - v.launchAt) / LAUNCH_BLEND_MS);
          x = v.fromX + (p.x - v.fromX) * lt;
          y = v.fromY + (p.y - v.fromY) * lt;
        } else {
          const a = this.pathXY(br.pos - 1);
          const b = this.pathXY(br.pos);
          x = a.x + (b.x - a.x) * t;
          y = a.y + (b.y - a.y) * t;
        }
        v.box.setPosition(x, y);
      } else {
        v.box.x += (v.tx - v.box.x) * k;
        v.box.y += (v.ty - v.box.y) * k;
      }
      v.r += (v.tr - v.r) * Math.min(1, dt * 0.02);
      v.box.setScale(v.r / 32);
    }
  }

  /**
   * 박자 시각 표시 (소리를 꺼도 플레이 가능하도록): 레인 맨 앞 로봇 둘레로 줄어드는 '접근 링'이
   * 로봇 크기와 겹치는 순간이 박자. 박자마다 컨베이어 조명도 번쩍인다.
   */
  private drawBeat(): void {
    const g = this.gBeat;
    g.clear();
    const e = this.engine;
    if (!e || this.ended) return;
    const grid = this.perceivedGrid();
    const now = performance.now();
    const phase = beatPhase(grid, now);
    const beatNo = Math.floor((now - grid.t0) / (60_000 / grid.bpm));
    if (beatNo !== this.lastBeatNo) {
      this.lastBeatNo = beatNo;
      this.beatFlash = this.opts.reduceMotion ? 0.5 : 1;
    }
    if (this.paused) return;
    const L = this.layout;
    const near = phase > 0.88 || phase < 0.12;
    // 대기 슬롯 로봇도 탭할 수 있으므로 작은 링으로 박자 표시
    e.slots.forEach((r, i) => {
      if (!r) return;
      const sl = L.slots[i];
      const cx = sl.x + sl.w / 2;
      const cy = sl.y + sl.h / 2;
      const rr = Math.min(34, sl.w * 0.42) + 4;
      g.lineStyle(3, 0xffffff, 0.2 + phase * 0.5);
      g.strokeCircle(cx, cy, rr + (1 - phase) * rr * 0.6);
    });
    e.lanes.forEach((lane, li) => {
      if (!lane[0]) return;
      const s = laneSlot(L.lanes[li], 0);
      const r = s.r + 6;
      g.lineStyle(4, 0xffffff, 0.25 + phase * 0.6);
      g.strokeCircle(s.x, s.y, r + (1 - phase) * r * 0.9);
      g.lineStyle(near ? 6 : 3, near ? 0xffd93d : 0x8f86d9, near ? 0.95 : 0.6);
      g.strokeCircle(s.x, s.y, r);
    });
  }

  private drawLights(dt: number): void {
    this.beatFlash = Math.max(0, this.beatFlash - dt * 0.004);
    this.lightPhase += dt * 0.012;
    const base = 0.12 + this.beatFlash * 0.3;
    for (let i = 0; i < this.beltLights.length; i++) {
      const wave = (Math.sin((i - this.lightPhase) * 0.8) + 1) / 2;
      this.beltLights[i].setAlpha(base + wave * 0.25);
    }
  }

  private drawBeams(dt: number): void {
    const g = this.gBeams;
    g.clear();
    for (let i = this.beams.length - 1; i >= 0; i--) {
      const b = this.beams[i];
      b.life -= dt / 140;
      if (b.life <= 0) {
        this.beams.splice(i, 1);
        continue;
      }
      g.lineStyle(6 * b.life, b.color, 0.5 * b.life);
      g.lineBetween(b.x1, b.y1, b.x2, b.y2);
      g.lineStyle(2, 0xffffff, 0.9 * b.life);
      g.lineBetween(b.x1, b.y1, b.x2, b.y2);
    }
  }

  /** 보상형 광고 힌트: 지정 시간 동안 대기 없이 추천 로봇 표시 */
  /** 남은 힌트 시간(ms). 일시정지 중에는 줄지 않는다 (광고를 보고 받은 시간이 메뉴/회전 중에 사라지지 않도록) */
  private hintLeftMs = 0;

  showHintFor(ms: number): void {
    this.hintLeftMs = ms;
  }

  hintActive(): boolean {
    return this.hintLeftMs > 0;
  }

  private drawHint(): void {
    const g = this.gHint;
    g.clear();
    const e = this.engine!;
    const forced = this.hintActive();
    if ((!forced && this.idleMs < 2200) || this.ended || this.paused || e.status !== 'playing') return;
    const pos = this.suggestedPoint();
    if (!pos) return;
    const pulse = (Math.sin(this.nowMs * 0.008) + 1) / 2;
    g.lineStyle(5, 0xffffff, 0.5 + pulse * 0.5);
    g.strokeCircle(pos.x, pos.y, 52 + pulse * 8);
  }

  /** 솔버가 추천하는 탭 위치 (힌트 & 자동 플레이용). */
  suggestedPoint(): { x: number; y: number } | null {
    const e = this.engine;
    if (!e) return null;
    const s = suggestLaunch(e, true);
    if (!s) return null;
    if (s.from.kind === 'slot') {
      const r = this.layout.slots[s.from.slot];
      return { x: r.x + r.w / 2, y: r.y + r.h / 2 };
    }
    const p = laneSlot(this.layout.lanes[s.from.lane], 0);
    return { x: p.x, y: p.y };
  }
}
