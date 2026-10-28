import Phaser from 'phaser';
import { app, applySettings, persist } from '../app';
import { sfx } from '../audio/sfx';
import { CARD_BY_ID } from '../core/cards';
import { CHAPTERS, type ChapterDef } from '../core/chapters';
import { ENEMIES } from '../core/enemies';
import { COLS, positionAt, ROWS } from '../core/grid';
import { t, tk } from '../core/i18n';
import { awardAchievements } from '../core/achievements';
import { metaEffects, recordRun } from '../core/meta';
import { Tutorial, TUTORIAL_UNIT } from '../core/tutorial';
import { RunClock } from '../core/clock';
import { DragTracker } from '../core/drag';
import { GameSim, type SimEvent, type Unit } from '../core/sim';
import { UNITS } from '../core/units';
import { services } from '../platform/services';
import { playAd } from '../ui/adModal';
import { Button, onTap } from '../ui/button';
import { cellToPx, pxToCell, simToPx } from '../ui/layout';
import { BOARD_X, BOARD_Y, BTN, CELL, COLORS, H, hexColor, hpColor, MIN_TOUCH, rarityColor, textStyle, tierColor, W } from '../ui/theme';

export interface GameData {
  chapter: number;
  seed?: number;
}


interface UnitView {
  c: Phaser.GameObjects.Container;
  img: Phaser.GameObjects.Image;
  ring: Phaser.GameObjects.Graphics;
  label: Phaser.GameObjects.Text;
  tier: number;
  pulse: number;
}


export class GameScene extends Phaser.Scene {
  sim!: GameSim;
  chapter!: ChapterDef;
  clock = new RunClock();
  tutorial = new Tutorial(false);
  private tutorialUI: Phaser.GameObjects.Container | null = null;
  private tutorialArrow: Phaser.GameObjects.Text | null = null;
  private ended = false;
  private restarting = false;
  private overlay: Phaser.GameObjects.Container | null = null;
  private unitViews = new Map<number, UnitView>();
  private enemyViews = new Map<number, Phaser.GameObjects.Image>();
  private projViews = new Map<number, Phaser.GameObjects.Image>();
  private projPool: Phaser.GameObjects.Image[] = [];
  private floatPool: Phaser.GameObjects.Text[] = [];
  private chainLines: { x1: number; y1: number; x2: number; y2: number; ttl: number }[] = [];
  private flowDots: Phaser.GameObjects.Image[] = [];
  private drag = new DragTracker();
  private infoTimer = 0;
  private infoUnit: number | null = null;
  private hitFxBudget = 0;
  private hpBars!: Phaser.GameObjects.Graphics;
  private fx!: Phaser.GameObjects.Graphics;
  private dragHL!: Phaser.GameObjects.Graphics;
  private burst!: Phaser.GameObjects.Particles.ParticleEmitter;
  private waveText!: Phaser.GameObjects.Text;
  private livesText!: Phaser.GameObjects.Text;
  private goldText!: Phaser.GameObjects.Text;
  private infoText!: Phaser.GameObjects.Text;
  private bannerText!: Phaser.GameObjects.Text;
  private summonBtn!: Button;
  private waveBtn!: Button;
  private speedBtn!: Button;

  constructor() {
    super('Game');
  }

  get speed(): number {
    return this.clock.speed;
  }

  /** True while the pause menu is open (other pause reasons are internal). */
  get paused(): boolean {
    return this.clock.has('user');
  }

  init(data: GameData): void {
    this.chapter = CHAPTERS[data.chapter ?? 0];
    const seed = data.seed ?? (Date.now() & 0x7fffffff);
    this.sim = this.createSim(seed);
    this.clock = new RunClock();
    this.tutorial = new Tutorial(!app.save.tutorialDone);
    this.tutorialUI = null;
    this.tutorialArrow = null;
    if (this.tutorial.active) {
      this.sim.forcedSummons = [TUTORIAL_UNIT, TUTORIAL_UNIT];
      this.clock.pause('tutorial'); // the prep countdown waits while the player learns
    }
    this.ended = false;
    this.restarting = false;
    this.overlay = null;
    this.unitViews = new Map();
    this.enemyViews = new Map();
    this.projViews = new Map();
    this.projPool = [];
    this.floatPool = [];
    this.chainLines = [];
    this.flowDots = [];
    this.drag = new DragTracker();
    this.infoUnit = null;
    this.infoTimer = 0;
    this.enemyViewDefs = new Map();
  }

  /** Builds the run simulation with permanent (meta) upgrades applied. */
  protected createSim(seed: number): GameSim {
    const ch = this.chapter;
    const fx = metaEffects(app.save, ch.startGold, ch.startLives);
    const sim = new GameSim({ seed, layout: ch.layout, waves: ch.waves, startGold: fx.startGold, startLives: fx.startLives, mods: fx.mods });
    sim.rerolls = fx.rerolls;
    sim.cardChoices = fx.cardChoices;
    return sim;
  }

  create(): void {
    this.cameras.main.setBackgroundColor(COLORS.bg);
    this.drawBackground();
    this.drawBoard();
    this.fx = this.add.graphics().setDepth(40);
    this.dragHL = this.add.graphics().setDepth(5);
    this.hpBars = this.add.graphics().setDepth(30);
    this.burst = this.add.particles(0, 0, 'dot', {
      speed: { min: 60, max: 220 }, lifespan: 450, scale: { start: 0.8, end: 0 }, alpha: { start: 1, end: 0 },
      emitting: false, blendMode: 'ADD',
    }).setDepth(45);
    this.createHud();
    this.setupInput();
    this.setupKeys();
    // Tab switch / app backgrounded: stop the run and the music, show the pause menu.
    const onHidden = () => {
      this.cancelDrag();
      sfx.suspend();
      this.openPause();
    };
    const onVisible = () => sfx.resume();
    // Phone rotated to landscape: hold the run until it is upright again (see main.ts).
    const onRotate = (needsRotate: boolean) => {
      if (needsRotate) {
        this.cancelDrag();
        this.clock.pause('rotate');
        this.openPause();
      } else this.clock.resume('rotate');
    };
    this.game.events.on(Phaser.Core.Events.HIDDEN, onHidden);
    this.game.events.on(Phaser.Core.Events.VISIBLE, onVisible);
    this.game.events.on('orientation', onRotate);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => {
      this.game.events.off(Phaser.Core.Events.HIDDEN, onHidden);
      this.game.events.off(Phaser.Core.Events.VISIBLE, onVisible);
      this.game.events.off('orientation', onRotate);
      this.drag.cancel();
    });
    if (this.game.registry.get('needsRotate')) onRotate(true);
    if (import.meta.env.DEV && app.debug) void import('../debug').then((m) => m.exposeGameScene(this));
    this.showInfo(t('hud.dragHint'));
    if (this.tutorial.active) this.drawTutorial();
  }

  // ------------------------------------------------------------------ tutorial

  /** Non-modal hint bubble + bouncing arrow for the current tutorial step. */
  private drawTutorial(): void {
    this.tutorialUI?.destroy(true);
    this.tutorialUI = null;
    if (!this.tutorial.active) return;
    const step = this.tutorial.step as 'summon' | 'merge' | 'wave';
    // keep the bubble away from the units the player has to drag
    const top = step === 'merge' && this.sim.units.some((u) => u.row <= 2) ? 662 : 150;
    const c = this.add.container(0, top - 150).setDepth(90);
    const bg = this.add.graphics();
    bg.fillStyle(0x0b0920, 0.92).fillRoundedRect(30, 150, W - 60, 128, 16);
    bg.lineStyle(3, COLORS.accent, 0.9).strokeRoundedRect(30, 150, W - 60, 128, 16);
    c.add(bg);
    c.add(this.add.text(50, 176, t('tutorial.step', { n: this.tutorial.index }), textStyle(16, '#ffd166', true)).setOrigin(0, 0.5));
    c.add(this.add.text(W / 2, 246, t(`tutorial.${step}`), { ...textStyle(21, COLORS.text, true), wordWrap: { width: W - 100 }, align: 'center' }).setOrigin(0.5));
    c.add(new Button(this, W - 98, 184, 120, MIN_TOUCH, t('tutorial.skip'), () => this.endTutorial(), { fontSize: 16, name: 'tutorial-skip' }));
    // the arrow lives outside the container so it can point anywhere on screen
    this.tutorialArrow?.destroy();
    this.tutorialArrow = this.add.text(0, 0, '▼', textStyle(40, '#ffd166', true)).setOrigin(0.5).setStroke('#2a0f4a', 6).setDepth(91);
    this.tutorialUI = c;
    this.dragHL.clear();
  }

  private onTutorialStep(): void {
    if (this.tutorial.step === 'wave') this.clock.resume('tutorial');
    if (!this.tutorial.active) {
      this.endTutorial();
      return;
    }
    sfx.card();
    this.drawTutorial();
  }

  /** Finish or skip: never show the tutorial again. */
  endTutorial(): void {
    const wasActive = this.tutorial.active;
    this.tutorial.skip();
    this.sim.forcedSummons = [];
    this.clock.resume('tutorial');
    this.tutorialUI?.destroy(true);
    this.tutorialUI = null;
    this.tutorialArrow?.destroy();
    this.tutorialArrow = null;
    this.dragHL?.clear();
    if (!app.save.tutorialDone) {
      app.save.tutorialDone = true;
      persist();
    }
    if (wasActive) this.showInfo(t('tutorial.done'));
  }

  /** Test hook used by e2e (dev only via window.__md). */
  skipTutorial(): void {
    this.endTutorial();
  }

  private tutorialTarget(): { x: number; y: number } | null {
    switch (this.tutorial.step) {
      case 'summon':
        return { x: 170, y: 806 };
      case 'wave':
        return { x: 420, y: 806 };
      case 'merge': {
        const beats = this.sim.units.filter((u) => u.type === TUTORIAL_UNIT && u.tier === 1);
        if (beats.length < 2) return null;
        const a = cellToPx(beats[0].col, beats[0].row);
        const b = cellToPx(beats[1].col, beats[1].row);
        this.dragHL.clear();
        for (const p of [a, b]) this.dragHL.lineStyle(4, COLORS.accent, 0.9).strokeRoundedRect(p.x - 32, p.y - 32, 64, 64, 12);
        return { x: a.x, y: a.y - 46 };
      }
      default:
        return null;
    }
  }

  // ------------------------------------------------------------------ setup

  private drawBackground(): void {
    const g = this.add.graphics().setDepth(-10);
    g.fillGradientStyle(COLORS.bgDeep, COLORS.bgDeep, COLORS.bg, 0x241d5c, 1);
    g.fillRect(0, 0, W, H);
    const rnd = new Phaser.Math.RandomDataGenerator(['stars']);
    for (let i = 0; i < 60; i++) {
      const s = this.add.image(rnd.between(0, W), rnd.between(0, H), 'twinkle').setDepth(-9).setAlpha(0.2 + rnd.frac() * 0.5).setScale(0.3 + rnd.frac() * 0.5);
      if (i % 3 === 0) this.tweens.add({ targets: s, alpha: 0.05, duration: 1200 + rnd.between(0, 1800), yoyo: true, repeat: -1 });
    }
  }

  private drawBoard(): void {
    const g = this.add.graphics().setDepth(0);
    g.fillStyle(0x000000, 0.25).fillRoundedRect(BOARD_X - 8, BOARD_Y - 8, COLS * CELL + 16, ROWS * CELL + 16, 18);
    for (const s of this.sim.layout.slots) {
      const p = cellToPx(s.col, s.row);
      g.fillStyle(COLORS.panel, 0.75).fillRoundedRect(p.x - CELL / 2 + 4, p.y - CELL / 2 + 4, CELL - 8, CELL - 8, 12);
      g.lineStyle(1, 0xffffff, 0.08).strokeRoundedRect(p.x - CELL / 2 + 4, p.y - CELL / 2 + 4, CELL - 8, CELL - 8, 12);
    }
    const pts = this.sim.layout.points.map((p) => ({ x: BOARD_X + p.x * CELL, y: Phaser.Math.Clamp(BOARD_Y + p.y * CELL, BOARD_Y - 4, BOARD_Y + ROWS * CELL + 4) }));
    const road = this.add.graphics().setDepth(1);
    for (const [width, color, alpha] of [[CELL - 10, COLORS.road, 1], [CELL - 34, COLORS.roadGlow, 0.18], [4, COLORS.roadGlow, 0.5]] as const) {
      road.lineStyle(width, color, alpha);
      road.beginPath();
      road.moveTo(pts[0].x, pts[0].y);
      for (const p of pts.slice(1)) road.lineTo(p.x, p.y);
      road.strokePath();
      for (const p of pts) road.fillStyle(color, alpha).fillCircle(p.x, p.y, width / 2);
    }
    for (let i = 0; i < 14; i++) this.flowDots.push(this.add.image(0, 0, 'star').setDepth(2).setScale(0.45).setAlpha(0.5).setTint(COLORS.accent));
    const end = pts[pts.length - 1];
    this.add.image(end.x, Math.min(end.y, BOARD_Y + ROWS * CELL - 10), 'star').setDepth(2).setScale(1.6).setTint(COLORS.accent2);
  }

  private createHud(): void {
    const bar = this.add.graphics().setDepth(75);
    bar.fillGradientStyle(COLORS.bgDeep, COLORS.bgDeep, COLORS.bg, COLORS.bg, 1).fillRect(0, 0, W, 118);
    bar.lineStyle(2, COLORS.roadGlow, 0.35).lineBetween(0, 118, W, 118);
    const hud: Phaser.GameObjects.GameObject[] = [];
    hud.push(this.add.text(20, 40, tk(`chapter.${this.chapter.id}`), textStyle(18, COLORS.textDim)).setOrigin(0, 0.5));
    this.waveText = this.add.text(W / 2, 40, '', textStyle(28, COLORS.text, true)).setOrigin(0.5);
    this.livesText = this.add.text(24, 92, '', textStyle(24, '#ff8fab', true)).setOrigin(0, 0.5);
    this.goldText = this.add.text(140, 92, '', textStyle(24, '#ffd166', true)).setOrigin(0, 0.5);
    this.speedBtn = new Button(this, 398, 76, 90, MIN_TOUCH, t('hud.speed', { n: 1 }), () => this.toggleSpeed(), { fontSize: 20, name: 'speed' });
    const pauseBtn = new Button(this, 492, 76, 80, MIN_TOUCH, 'II', () => this.openPause(), { fontSize: 22, name: 'pause' });
    hud.push(this.waveText, this.livesText, this.goldText, this.speedBtn, pauseBtn);
    for (const o of hud) (o as unknown as Phaser.GameObjects.Components.Depth).setDepth(80);
    this.infoText = this.add.text(W / 2, 808, '', textStyle(18, COLORS.textDim)).setOrigin(0.5);
    this.summonBtn = new Button(this, 170, 880, 290, 96, '', () => this.trySummon(), { color: BTN.primary, fontSize: 28, name: 'summon' });
    this.waveBtn = new Button(this, 420, 880, 180, 96, '', () => this.startWave(), { color: BTN.pink, fontSize: 20, name: 'wave' });
    this.bannerText = this.add.text(W / 2, BOARD_Y + 260, '', textStyle(44, '#ffffff', true)).setOrigin(0.5).setDepth(60).setAlpha(0);
    this.bannerText.setStroke('#2a0f4a', 8);
  }

  private setupInput(): void {
    this.input.on('pointerdown', (p: Phaser.Input.Pointer) => {
      if (this.overlay || this.ended || this.sim.over || this.drag.active) return;
      const u = this.sim.unitAt(pxToCell(p.x, p.y));
      const view = u && this.unitViews.get(u.id);
      if (!u || !view) return;
      if (this.drag.begin(p.id, u.id, p.x, p.y)) view.c.setDepth(50);
    });
    this.input.on('pointermove', (p: Phaser.Input.Pointer) => {
      const d = this.drag.active;
      if (!d || !this.drag.move(p.id, p.x, p.y)) return;
      this.unitViews.get(d.unitId)?.c.setPosition(p.x, p.y);
    });
    const end = (p: Phaser.Input.Pointer) => {
      const r = this.drag.end(p.id, p.x, p.y);
      if (!r) return;
      this.unitViews.get(r.unitId)?.c.setDepth(10);
      this.dragHL.clear();
      const u = this.sim.units.find((x) => x.id === r.unitId);
      if (!u) return;
      if (r.kind === 'tap') this.selectUnit(u);
      else this.dropUnit(u, pxToCell(r.x, r.y));
    };
    this.input.on('pointerup', end);
    this.input.on('pointerupoutside', end);
  }

  /** Abort a drag in progress; the unit glides back to its slot. */
  private cancelDrag(): void {
    const id = this.drag.cancel();
    if (id !== null) this.unitViews.get(id)?.c.setDepth(10);
    this.dragHL?.clear();
  }

  /** Desktop shortcuts: Space summon, Enter/W start wave, F speed, P/Esc pause. */
  private setupKeys(): void {
    const kb = this.input.keyboard;
    if (!kb) return;
    // Holding a key must not auto-repeat summons/waves.
    const once = (fn: () => void) => (e: KeyboardEvent) => {
      if (!e.repeat) fn();
    };
    kb.on('keydown-SPACE', once(() => this.trySummon()));
    kb.on('keydown-ENTER', once(() => this.startWave()));
    kb.on('keydown-W', once(() => this.startWave()));
    kb.on('keydown-F', once(() => !this.overlay && this.toggleSpeed()));
    const pause = once(() => (this.overlay && this.paused ? this.closeOverlay() : this.openPause()));
    kb.on('keydown-P', pause);
    kb.on('keydown-ESC', pause);
  }

  // ------------------------------------------------------------------ actions

  trySummon(): void {
    if (this.overlay || this.sim.over) return;
    if (this.sim.emptySlots().length === 0) {
      this.showInfo(t('hud.full'));
      sfx.error();
      return;
    }
    if (this.sim.gold < this.sim.summonCost()) {
      this.showInfo(t('hud.noGold'));
      sfx.error();
      return;
    }
    this.sim.summon();
  }

  startWave(): void {
    if (this.overlay || this.ended) return;
    if (this.sim.startWave()) this.clock.waveStarted();
  }

  /** Drop handler shared by drag input and automated tests. */
  dropUnit(unit: Unit, cell: { col: number; row: number }): boolean {
    const r = this.sim.dropUnit(unit.id, cell);
    if (r === 'mismatch') {
      sfx.error();
      this.showInfo(t('hud.cantMerge'));
    }
    return r === 'merge' || r === 'move';
  }

  private selectUnit(u: Unit): void {
    this.infoUnit = u.id;
    this.infoTimer = 2;
    this.showInfo(t('unit.info', { name: tk(`unit.${u.type}`), tier: u.tier, dmg: Math.round(u.stats.damage) }));
  }

  private showInfo(text: string): void {
    this.infoText.setText(text);
    this.infoText.setAlpha(1);
    this.tweens.killTweensOf(this.infoText);
    this.tweens.add({ targets: this.infoText, alpha: 0.35, delay: 2200, duration: 600 });
  }

  toggleSpeed(): void {
    this.clock.toggleSpeed();
    this.speedBtn.setText(t('hud.speed', { n: this.speed }));
    this.speedBtn.setColor(this.speed === 2 ? BTN.warm : COLORS.panelLight);
  }

  openPause(): void {
    if (this.overlay || this.ended) return;
    this.clock.pause('user');
    const o = this.makeOverlay();
    o.add(this.add.text(W / 2, 330, t('pause.title'), textStyle(44, COLORS.text, true)).setOrigin(0.5));
    o.add(new Button(this, W / 2, 460, 300, 80, t('pause.resume'), () => this.closeOverlay(), { color: BTN.primary, name: 'resume' }));
    o.add(new Button(this, W / 2, 570, 300, 72, t('pause.quit'), () => this.finish(false), { fontSize: 20, name: 'quit' }));
    o.add(new Button(this, W / 2, 670, 300, 72, t('pause.restart'), () => this.restart(), { fontSize: 20, name: 'restart' }));
    // quick mute without leaving the run
    const snd = new Button(this, W / 2, 770, 300, 72, '', () => {
      const on = !(app.sound || app.music);
      app.sound = on;
      app.music = on;
      persist();
      applySettings();
      snd.setText(muteLabel());
    }, { fontSize: 20, name: 'mute' });
    const muteLabel = () => `${t('settings.allSound')}: ${t(app.sound || app.music ? 'settings.on' : 'settings.off')}`;
    snd.setText(muteLabel());
    o.add(snd);
  }

  /** Restart the chapter from the pause menu. The abandoned run still counts (shards for cleared waves). */
  protected restart(): void {
    if (this.ended) return;
    this.restarting = true;
    this.finish(false);
  }

  protected makeOverlay(): Phaser.GameObjects.Container {
    this.cancelDrag();
    const o = this.add.container(0, 0).setDepth(100);
    const dim = this.add.rectangle(W / 2, H / 2, W, H, 0x05031a, 0.82).setInteractive();
    o.add(dim);
    this.overlay = o;
    return o;
  }

  protected closeOverlay(): void {
    this.overlay?.destroy(true);
    this.overlay = null;
    this.clock.resume('user');
    // Still sideways: keep the run held and the menu up.
    if (this.clock.has('rotate')) this.openPause();
  }

  protected openCards(offers: string[]): void {
    this.overlay?.destroy(true);
    const o = this.makeOverlay();
    o.add(this.add.text(W / 2, 150, t('cards.title'), textStyle(28, COLORS.text, true)).setOrigin(0.5));
    const top = 230;
    const gap = offers.length > 3 ? 128 : 150;
    offers.forEach((id, i) => {
      const card = CARD_BY_ID[id];
      const y = top + i * gap + 55;
      const color = rarityColor(card.rarity);
      const panel = this.add.container(W / 2, y);
      const bg = this.add.graphics();
      bg.fillStyle(COLORS.panel, 1).fillRoundedRect(-230, -55, 460, 110, 16);
      bg.lineStyle(3, color, 1).strokeRoundedRect(-230, -55, 460, 110, 16);
      bg.fillStyle(color, 1).fillRoundedRect(-230, -55, 14, 110, { tl: 16, bl: 16, tr: 0, br: 0 });
      panel.add(bg);
      panel.add(this.add.text(-196, -30, tk(`card.${id}.name`), textStyle(26, COLORS.text, true)).setOrigin(0, 0.5));
      panel.add(this.add.text(-196, 8, tk(`card.${id}.desc`), textStyle(19, COLORS.textDim)).setOrigin(0, 0.5));
      const meta = `${tk(`rarity.${card.rarity}`)} · ${t('cards.stack', { n: this.sim.cards[id] ?? 0, max: card.maxStacks })}`;
      panel.add(this.add.text(-196, 36, meta, textStyle(15, hexColor(color))).setOrigin(0, 0.5));
      panel.setSize(460, 110).setInteractive({ useHandCursor: true }).setName(`card-${i}`);
      onTap(panel, () => {
        sfx.unlock();
        sfx.card();
        if (this.sim.chooseCard(id)) this.closeOverlay();
      });
      o.add(panel);
      panel.setScale(0.9).setAlpha(0);
      this.tweens.add({ targets: panel, scale: 1, alpha: 1, duration: 220, delay: i * 70, ease: 'Back.Out' });
    });
    const btnY = top + offers.length * gap + 50;
    if (this.sim.rerolls > 0) {
      o.add(new Button(this, W / 2, btnY, 260, MIN_TOUCH, t('cards.reroll', { n: this.sim.rerolls }), () => this.sim.rerollCards(), { fontSize: 20, name: 'reroll' }));
    }
    this.addCardExtras(o, btnY + 80);
  }

  /** Optional rewarded ad: grant the cleared wave's bonus a second time. */
  protected addCardExtras(o: Phaser.GameObjects.Container, y: number): void {
    const sim = this.sim;
    if (!sim.canDoubleWaveBonus() || !services.ads.isRewardedReady()) return;
    const btn = new Button(this, W / 2, y, 400, MIN_TOUCH, `▶ ${t('ad.double', { n: sim.lastWaveBonus })}`, async () => {
      btn.setEnabled(false);
      const r = await playAd(this, () => services.ads.showRewarded('rewarded_double_bonus'));
      if (!this.sys.isActive() || this.ended) return;
      if (r.status === 'rewarded' && sim.doubleWaveBonus()) {
        this.floatText(W / 2, y - 40, `+${sim.lastWaveBonus}`, '#ffd166', 30);
        sfx.card();
        btn.setVisible(false);
      } else {
        this.showInfo(t('ad.failed'));
        btn.setEnabled(!sim.bonusDoubled);
      }
    }, { color: BTN.ad, fontSize: 18, name: 'ad-double' });
    o.add(btn);
  }

  /** On defeat, offer one rewarded-ad revive per run before showing results. */
  protected onLost(): void {
    if (this.sim.revives > 0 || !services.ads.isRewardedReady()) {
      this.finish(false);
      return;
    }
    const o = this.makeOverlay();
    o.add(this.add.text(W / 2, 340, t('ad.reviveTitle'), textStyle(36, COLORS.text, true)).setOrigin(0.5));
    o.add(new Button(this, W / 2, 470, 340, 84, `▶ ${t('ad.revive')}`, async () => {
      const r = await playAd(this, () => services.ads.showRewarded('rewarded_revive'));
      if (!this.sys.isActive() || this.ended) return;
      if (r.status === 'rewarded' && this.sim.revive()) {
        this.closeOverlay();
        this.banner('♥');
      } else {
        this.showInfo(t('ad.failed'));
        this.finish(false);
      }
    }, { color: BTN.ad, fontSize: 22, name: 'ad-revive' }));
    o.add(new Button(this, W / 2, 580, 260, MIN_TOUCH, t('ad.giveUp'), () => this.finish(false), { fontSize: 18, name: 'give-up' }));
  }

  protected finish(win: boolean): void {
    if (this.ended) return;
    this.ended = true;
    this.cancelDrag();
    this.overlay?.destroy(true);
    this.overlay = null;
    if (win) sfx.win();
    else sfx.lose();
    app.save.adCounter++;
    const st = this.sim.stats;
    const shards = recordRun(app.save, {
      chapter: this.chapter.index, wavesCleared: this.sim.waveIndex, win, kills: st.kills, clearShards: this.chapter.clearShards,
      merges: st.merges, maxTier: st.maxTier, bossKills: st.bossKills, leaks: st.leaks,
    });
    const achievements = awardAchievements(app.save).map((a) => a.id);
    persist();
    if (this.restarting) {
      this.scene.restart({ chapter: this.chapter.index });
      return;
    }
    this.time.delayedCall(win ? 1200 : 600, () => {
      this.scene.start('Result', {
        win, chapter: this.chapter.index, wave: Math.min(this.sim.waveIndex + (win ? 0 : 1), this.sim.waves.length),
        kills: this.sim.stats.kills, maxTier: this.sim.stats.maxTier, shards, achievements,
      });
    });
  }

  // ------------------------------------------------------------------ loop

  override update(_time: number, deltaMs: number): void {
    const sim = this.sim;
    if (!this.overlay && !this.ended) {
      const { steps, prepExpired } = this.clock.advance(deltaMs, sim.phase === 'prep');
      if (prepExpired) this.startWave();
      for (let i = 0; i < steps && !sim.over; i++) sim.step();
    }
    this.hitFxBudget = 6;
    for (const ev of sim.drainEvents()) this.onEvent(ev);
    this.render(Math.min(deltaMs, 100) / 1000);
  }

  private onEvent(ev: SimEvent): void {
    if (this.tutorial.active && this.tutorial.onEvent(ev, this.sim.units.length)) this.onTutorialStep();
    switch (ev.type) {
      case 'summon': {
        sfx.summon();
        const su = this.sim.units.find((u) => u.id === ev.unitId);
        if (!su) break; // already merged away within the same frame
        const v = this.unitView(su);
        v.c.setScale(0.2);
        this.tweens.add({ targets: v.c, scale: 1, duration: 260, ease: 'Back.Out' });
        break;
      }
      case 'merge': {
        sfx.merge(ev.tier);
        const u = this.sim.units.find((x) => x.id === ev.unitId);
        if (!u) break;
        const p = cellToPx(u.col, u.row);
        this.burst.setParticleTint(tierColor(ev.tier));
        this.burst.explode(22, p.x, p.y);
        const v = this.unitView(u);
        v.c.setScale(1.5);
        this.tweens.add({ targets: v.c, scale: 1, duration: 300, ease: 'Back.Out' });
        break;
      }
      case 'shoot': {
        const v = this.unitViews.get(ev.unitId);
        if (v) v.pulse = 1;
        const u = this.sim.units.find((x) => x.id === ev.unitId);
        if (u) sfx.shoot(u.type);
        break;
      }
      case 'hit':
        if (this.hitFxBudget > 0) {
          this.hitFxBudget--;
          const p = this.toPx(ev.x, ev.y);
          this.burst.setParticleTint(UNITS[ev.unitType].color);
          this.burst.explode(ev.crit ? 6 : 2, p.x, p.y);
          if (ev.crit) this.floatText(p.x, p.y - 20, Math.round(ev.damage).toString(), '#ffe066', 22);
        }
        break;
      case 'chain': {
        const a = this.toPx(ev.fromX, ev.fromY);
        const b = this.toPx(ev.toX, ev.toY);
        this.chainLines.push({ x1: a.x, y1: a.y, x2: b.x, y2: b.y, ttl: 0.15 });
        break;
      }
      case 'kill': {
        const p = this.toPx(ev.x, ev.y);
        const def = ENEMIES[this.enemyDefOf(ev.enemyId) ?? 'buzz'];
        this.burst.setParticleTint(def.color);
        this.burst.explode(ev.boss ? 60 : 10, p.x, p.y);
        this.floatText(p.x, p.y, `+${ev.gold}`, '#ffd166', 18);
        sfx.kill(ev.boss);
        if (ev.boss && !app.reduceMotion) this.cameras.main.shake(300, 0.012);
        break;
      }
      case 'leak':
        sfx.leak();
        if (!app.reduceMotion) {
          this.cameras.main.shake(140, 0.006);
          this.cameras.main.flash(120, 120, 0, 30);
        }
        break;
      case 'waveStart': {
        sfx.wave();
        const wave = this.sim.waves[ev.wave - 1];
        const boss = wave.groups.find((g) => ENEMIES[g.enemy].boss);
        this.banner(boss ? `${t('hud.boss')}\n${tk(`enemy.${boss.enemy}`)}` : t('hud.wave', { n: ev.wave, total: this.sim.waves.length }));
        if (boss) sfx.boss();
        break;
      }
      case 'waveClear': {
        this.floatText(W / 2, BOARD_Y + 300, `+${ev.bonus}`, '#ffd166', 34);
        break;
      }
      case 'cards':
        this.openCards(ev.offers);
        break;
      case 'bossAbility':
        if (ev.kind === 'shield') this.floatText(W / 2, BOARD_Y + 40, '◆ ◆ ◆', '#a0a0ff', 26);
        break;
      case 'won':
        this.finish(true);
        break;
      case 'lost':
        this.onLost();
        break;
      default:
        break;
    }
  }

  private enemyViewDefs = new Map<number, string>();

  private enemyDefOf(id: number): keyof typeof ENEMIES | undefined {
    return this.enemyViewDefs.get(id) as keyof typeof ENEMIES | undefined;
  }

  private banner(text: string): void {
    this.bannerText.setText(text).setAlpha(0).setScale(0.6);
    this.tweens.killTweensOf(this.bannerText);
    this.tweens.add({ targets: this.bannerText, alpha: 1, scale: 1, duration: 260, ease: 'Back.Out', yoyo: true, hold: 900 });
  }

  private floatText(x: number, y: number, text: string, color: string, size: number): void {
    let tx = this.floatPool.find((f) => !f.active);
    if (!tx) {
      if (this.floatPool.length >= 24) return;
      tx = this.add.text(0, 0, '', textStyle(size, color, true)).setOrigin(0.5).setDepth(70);
      tx.setStroke('#1a1040', 4);
      this.floatPool.push(tx);
    }
    tx.setActive(true).setVisible(true).setText(text).setColor(color).setFontSize(size).setPosition(x, y).setAlpha(1);
    this.tweens.add({ targets: tx, y: y - 40, alpha: 0, duration: 700, onComplete: () => tx!.setActive(false).setVisible(false) });
  }

  private toPx(x: number, y: number) {
    return simToPx(x, y);
  }

  private unitView(u: Unit): UnitView {
    let v = this.unitViews.get(u.id);
    if (!v) {
      const img = this.add.image(0, 0, app.save.purchases.starterPack ? `unit_${u.type}_neon` : `unit_${u.type}`);
      const ring = this.add.graphics();
      const label = this.add.text(20, 20, '', textStyle(16, '#ffffff', true)).setOrigin(0.5);
      label.setStroke('#120f2e', 4);
      const c = this.add.container(0, 0, [ring, img, label]).setDepth(10);
      v = { c, img, ring, label, tier: 0, pulse: 0 };
      this.unitViews.set(u.id, v);
    }
    if (v.tier !== u.tier) {
      v.tier = u.tier;
      const col = tierColor(u.tier);
      v.ring.clear();
      v.ring.lineStyle(3, col, 0.9).strokeCircle(0, 0, 30);
      for (let i = 0; i < u.tier; i++) {
        const a = -Math.PI / 2 + ((i - (u.tier - 1) / 2) * 0.32);
        v.ring.fillStyle(col, 1).fillCircle(Math.cos(a) * 31, Math.sin(a) * 31, 3.5);
      }
      v.img.setScale(0.72 + 0.04 * u.tier);
      v.label.setText(String(u.tier)).setColor(hexColor(col));
    }
    return v;
  }

  private render(dt: number): void {
    const sim = this.sim;
    const now = this.time.now / 1000;

    // flowing stars along the road show direction
    const L = sim.layout.length;
    this.flowDots.forEach((d, i) => {
      const p = positionAt(sim.layout, (now * 0.8 + (i * L) / this.flowDots.length) % L);
      d.setPosition(BOARD_X + p.x * CELL, BOARD_Y + p.y * CELL);
    });

    // units
    const alive = new Set<number>();
    for (const u of sim.units) {
      alive.add(u.id);
      const v = this.unitView(u);
      if (!this.drag.isDragging(u.id)) {
        const p = cellToPx(u.col, u.row);
        v.c.x += (p.x - v.c.x) * Math.min(1, dt * 18);
        v.c.y += (p.y - v.c.y) * Math.min(1, dt * 18);
        if (Math.abs(p.x - v.c.x) > 200 || Math.abs(p.y - v.c.y) > 200) v.c.setPosition(p.x, p.y);
      }
      v.pulse = Math.max(0, v.pulse - dt * 6);
      v.img.setScale((0.72 + 0.04 * u.tier) * (1 + v.pulse * 0.12));
    }
    for (const [id, v] of this.unitViews) {
      if (!alive.has(id)) {
        v.c.destroy();
        this.unitViews.delete(id);
      }
    }

    // enemies
    const live = new Set<number>();
    this.hpBars.clear();
    let boss: (typeof sim.enemies)[number] | undefined;
    for (const e of sim.enemies) {
      live.add(e.id);
      let img = this.enemyViews.get(e.id);
      if (!img) {
        img = this.add.image(0, 0, `enemy_${e.def}`).setDepth(20);
        this.enemyViews.set(e.id, img);
        this.enemyViewDefs.set(e.id, e.def);
      }
      const p = this.toPx(e.x, e.y);
      img.setPosition(p.x, p.y);
      img.setAngle(Math.sin(now * 9 + e.id) * 8);
      // fade in/out at the board edges so monsters appear from the road ends
      img.setAlpha(Phaser.Math.Clamp(Math.min(e.y + 0.6, ROWS + 0.6 - e.y) / 0.6, 0, 1));
      const def = ENEMIES[e.def];
      if (sim.time < e.shieldUntil) img.setTint(0xa0a0ff);
      else if (sim.time < e.slowUntil) img.setTint(0x9ffff0);
      else img.clearTint();
      if (def.boss) boss = e;
      if (e.y < 0 || e.y > ROWS) continue;
      const bw = def.boss ? 70 : 36;
      const by = p.y - (def.boss ? 50 : 30);
      this.hpBars.fillStyle(0x000000, 0.6).fillRect(p.x - bw / 2, by, bw, 5);
      this.hpBars.fillStyle(hpColor(!!def.boss), 1).fillRect(p.x - bw / 2, by, bw * Math.max(0, e.hp / e.maxHp), 5);
    }
    if (boss) {
      this.hpBars.fillStyle(0x000000, 0.6).fillRoundedRect(20, 114, W - 40, 10, 5);
      this.hpBars.fillStyle(hpColor(true), 1).fillRoundedRect(20, 114, (W - 40) * Math.max(0.02, boss.hp / boss.maxHp), 10, 5);
    }
    for (const [id, img] of this.enemyViews) {
      if (!live.has(id)) {
        img.destroy();
        this.enemyViews.delete(id);
        this.enemyViewDefs.delete(id);
      }
    }

    // projectiles (pooled)
    const liveP = new Set<number>();
    for (const pr of sim.projectiles) {
      liveP.add(pr.id);
      let img = this.projViews.get(pr.id);
      if (!img) {
        img = this.projPool.pop() ?? this.add.image(0, 0, 'dot').setDepth(35).setBlendMode(Phaser.BlendModes.ADD);
        img.setVisible(true).setTint(UNITS[pr.type].color).setScale(pr.crit ? 1 : 0.7);
        this.projViews.set(pr.id, img);
      }
      const p = this.toPx(pr.x, pr.y);
      img.setPosition(p.x, p.y);
    }
    for (const [id, img] of this.projViews) {
      if (!liveP.has(id)) {
        img.setVisible(false);
        this.projPool.push(img);
        this.projViews.delete(id);
      }
    }

    // fx: chain lines and selected unit range
    this.fx.clear();
    this.chainLines = this.chainLines.filter((l) => (l.ttl -= dt) > 0);
    for (const l of this.chainLines) {
      this.fx.lineStyle(3, UNITS.echo.color, l.ttl / 0.15).lineBetween(l.x1, l.y1, l.x2, l.y2);
    }
    if (this.infoUnit !== null) {
      this.infoTimer -= dt;
      const u = sim.units.find((x) => x.id === this.infoUnit);
      if (!u || this.infoTimer <= 0) this.infoUnit = null;
      else {
        const p = cellToPx(u.col, u.row);
        this.fx.lineStyle(2, UNITS[u.type].color, 0.8).strokeCircle(p.x, p.y, u.stats.range * CELL);
        this.fx.fillStyle(UNITS[u.type].color, 0.08).fillCircle(p.x, p.y, u.stats.range * CELL);
      }
    }

    // drag highlights
    const dragging = this.drag.active;
    if (dragging?.moved) {
      this.dragHL.clear();
      for (const u of sim.units) {
        if (u.id === dragging.unitId || !sim.canMerge(dragging.unitId, u.id)) continue;
        const p = cellToPx(u.col, u.row);
        this.dragHL.lineStyle(4, COLORS.accent, 0.6 + 0.4 * Math.sin(now * 10)).strokeRoundedRect(p.x - 32, p.y - 32, 64, 64, 12);
      }
    }

    if (this.tutorialUI) {
      const target = this.tutorialTarget();
      this.tutorialArrow?.setVisible(!!target);
      if (target) this.tutorialArrow?.setPosition(target.x, target.y + Math.sin(now * 6) * 8);
    }

    // HUD
    this.waveText.setText(t('hud.wave', { n: Math.min(sim.waveIndex + 1, sim.waves.length), total: sim.waves.length }));
    this.livesText.setText(`♥ ${t('hud.lives', { n: sim.lives })}`);
    this.goldText.setText(`● ${t('hud.gold', { n: sim.gold })}`);
    const cost = sim.summonCost();
    this.summonBtn.setText(t('hud.summon', { cost }));
    this.summonBtn.setEnabled(sim.gold >= cost && sim.emptySlots().length > 0 && !sim.over);
    if (sim.phase === 'prep') {
      this.waveBtn.setEnabled(true).setText(`${t('hud.startWave')}\n${t('hud.nextIn', { s: Math.ceil(Math.max(0, this.clock.prepTimer)) })}`);
    } else {
      this.waveBtn.setEnabled(false).setText(t('hud.wave', { n: Math.min(sim.waveIndex + 1, sim.waves.length), total: sim.waves.length }));
    }
  }
}
