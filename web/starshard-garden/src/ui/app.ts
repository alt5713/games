/** App shell: owns the current round, save data, HUD and overlay screens. */
import { MAX_HINTS, canContinue, canHint, dailySeed, newGame, playMove, previewBloom, rescue, type GameState, type Mode, type MoveResult } from '../core/game';
import { bestMove } from '../core/bot';
import { CATALOG, formatKrw, type ProductId, type RewardPlacement } from '../platform/catalog';
import { createServices, type Services } from '../platform/services';
import type { ThemeKey } from '../core/save';
import { detectLang, setLang, t, type Lang } from '../core/i18n';
import { CODEX_IDS, codexProgress, dateKeyOf, liveStreak, recordRound, type RoundRecord } from '../core/meta';
import { SAVE_KEY, browserStorage, defaultSave, loadSave, loadSaveStatus, writeSave, type KV, type LoadStatus, type SaveData } from '../core/save';
import { btn, h } from './dom';
import { GameView } from './gameview';
import { cellCenter, dragLift, slotCenter } from './layout';
import { drawFingerGuide } from './draw';
import { TUTORIAL_STEPS, acceptsDrop, setupStep, stepDone, targetCells } from '../core/tutorial';
import { renderCard, shareCard } from './sharecard';
import { FX, GEM, cssVars, themeSwatch } from './theme';
import { Momo } from './momo';
import { bloomWaveDelays, lineEnds } from './juice';
import { Particles } from './particles';
import { Sfx } from '../audio/sfx';
import { canPlaceAnywhere, placementCells, validAnchors } from '../core/board';
import { handleKey, initialKeyState, type KeyState } from './keyboard';
import { shapeOf } from '../core/pieces';

export class App {
  view: GameView;
  game: GameState | null = null;
  save: SaveData;
  kv: KV | null;
  /** Date key of the today's garden being played (daily mode only). */
  dailyKey: string | null = null;
  lastRecord: RoundRecord | null = null;
  private recordedRound: GameState | null = null;
  private recordedSnapshot: { score: number; codex: Record<string, number> } | null = null;
  private hud = document.getElementById('hud')!;
  private overlay = document.getElementById('overlay')!;
  private toastEl = document.getElementById('toast')!;
  private toastTimer = 0;
  readonly momo = new Momo();
  readonly particles = new Particles();
  readonly sfx = new Sfx();
  services: Services = createServices();
  /** Keyboard play state (picked slot + cursor). */
  keyState: KeyState = initialKeyState();
  /** What happened when the save was loaded (corrupt → toast). */
  loadStatus: LoadStatus = 'new';
  private warnedSaveFail = false;
  private wasLandscape = false;
  /** First-play lesson in progress. */
  tutorial: { index: number; anchor: number; then: () => void; waiting: boolean } | null = null;
  /** Theme tried on for one round via a rewarded ad. */
  previewTheme: ThemeKey | null = null;
  /** True between choosing a preview and starting the round it applies to. */
  private previewArmed = false;
  private sr = document.getElementById('sr');
  /** Injectable clock (tests). */
  now: () => number = () => Date.now();

  constructor(canvas: HTMLCanvasElement) {
    this.kv = browserStorage();
    const loaded = loadSaveStatus(this.kv);
    this.save = loaded.save;
    this.loadStatus = loaded.status;
    setLang(this.save.settings.lang ?? detectLang(navigator.language));
    this.view = new GameView(canvas);
    this.applySettings();
    this.view.hooks = {
      onDrop: (slot, anchor) => this.drop(slot, anchor),
      previewBloom: (slot, cells) => (this.game ? previewBloom(this.game, slot, cells) : []),
      onPick: (slot) => {
        this.sfx.pick();
        const p = this.game?.hand[slot];
        if (p && this.game && !canPlaceAnywhere(this.game.board, p)) this.momo.react('worry', t('momoNoRoom'), performance.now(), 1400);
      },
      onCancel: () => this.sfx.invalid(),
      onSnap: (anchor) => {
        if (anchor !== null) this.sfx.snap();
      },
      isBusy: () => this.particles.count > 0 || !!this.tutorial || this.momo.isActive(performance.now()),
      drawOverlay: (ctx, l, now) => {
        this.particles.draw(ctx, now);
        const f = this.tutorialFinger();
        if (f) drawFingerGuide(ctx, f.from, f.to, l.cell, now, this.reducedMotion);
        const d = this.view.drag;
        if (d) this.momo.lookAt(d.x - l.momo.x, d.y - l.momo.y);
        else this.momo.lookAt(0, 0);
        this.momo.draw(ctx, l.momo.x, l.momo.y, l.momo.size, now, l.column.w * 0.6);
      },
    };
    // Unlock WebAudio on the first gesture anywhere.
    window.addEventListener('pointerdown', () => this.sfx.unlock(), { capture: true });
    window.addEventListener('keydown', () => this.sfx.unlock(), { capture: true });
    document.addEventListener('visibilitychange', () => this.onVisibility(document.hidden));
    window.addEventListener('pagehide', () => this.persist());
    window.addEventListener('keydown', (e) => this.onKey(e));
    canvas.tabIndex = 0;
    canvas.setAttribute('aria-describedby', 'kb-help');
    window.addEventListener('resize', () => this.onResize());
    // Another tab saved: pick it up while no round is running here (a round merges on finish).
    window.addEventListener('storage', (e) => {
      if (e.key === SAVE_KEY && !this.game) {
        this.save = loadSave(this.kv);
        this.applySettings();
      }
    });
  }

  boot(): void {
    void this.services.ads.init();
    this.view.start();
    this.showMenu();
    if (this.loadStatus === 'corrupt') this.toast(t('saveCorrupt'));
    this.wasLandscape = this.isCrampedLandscape();
  }

  persist(): void {
    const ok = writeSave(this.kv, this.save);
    if (!ok && this.kv && !this.warnedSaveFail) {
      this.warnedSaveFail = true;
      this.toast(t('saveFailed'));
    }
  }

  /**
   * Keyboard play on the garden (body or canvas focused, no menu screen open).
   * Buttons keep their own Enter/Space behaviour.
   */
  onKey(e: KeyboardEvent): void {
    const g = this.game;
    if (!g || g.over || !this.view.interactive || this.overlay.querySelector('.screen')) return;
    if (document.querySelector('.ad-mock')) return;
    const target = e.target as HTMLElement | null;
    if (target && target !== document.body && target !== this.view.canvas) return;
    if (e.altKey || e.ctrlKey || e.metaKey) return;
    const prev = this.keyState;
    const { state, action } = handleKey(prev, e.key, g.hand.map((p) => p !== null));
    if (action.kind === 'none') return;
    e.preventDefault();
    this.keyState = state;
    if (action.kind === 'pick') {
      this.sfx.pick();
      this.view.hint = [];
      const p = g.hand[action.slot]!;
      this.announce(t('kbPicked', { n: action.slot + 1, color: t(`color${p.color}` as 'color1'), size: shapeOf(p).size }));
    } else if (action.kind === 'cancel') {
      this.announce(t('kbPutBack'));
    } else if (action.kind === 'move') {
      const p = state.slot !== null ? g.hand[state.slot] : null;
      if (p && placementCells(g.board, p, state.cursor)) this.sfx.snap();
    } else if (action.kind === 'plant') {
      if (this.drop(action.slot, action.anchor)) {
        this.keyState = { ...state, slot: null };
      } else {
        this.sfx.invalid();
        this.announce(t('kbCannot'));
      }
    }
    const ks = this.keyState;
    this.view.kb = ks.slot !== null && this.game?.hand[ks.slot] ? { slot: ks.slot, anchor: ks.cursor } : null;
  }

  /** Tab hidden: drop any drag, stop drawing and sound; resume when visible again. */
  onVisibility(hidden: boolean): void {
    this.sfx.setHidden(hidden);
    if (hidden) {
      this.view.cancelDrag();
      this.view.stop();
      this.persist();
    } else {
      this.view.start();
    }
  }

  /** Phones held sideways get a gentle hint once per turn (the game is laid out for portrait). */
  isCrampedLandscape(): boolean {
    return window.innerWidth > window.innerHeight && window.innerHeight < 500;
  }

  onResize(): void {
    this.renderHud();
    const land = this.isCrampedLandscape();
    if (land && !this.wasLandscape) this.toast(t('rotateHint'));
    this.wasLandscape = land;
  }

  get reducedMotion(): boolean {
    return this.save.settings.reduceMotion || (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false);
  }

  applySettings(): void {
    this.view.opts = { glyphs: this.save.settings.glyphs, theme: this.previewTheme ?? this.save.theme };
    this.sfx.enabled = this.save.settings.sound;
    this.sfx.musicOn = this.save.settings.music;
    this.sfx.muted = this.save.settings.muted;
    this.sfx.refresh();
    this.particles.reduced = this.reducedMotion;
    this.momo.reducedMotion = this.reducedMotion;
    this.view.reduced = this.reducedMotion;
    const big = this.save.settings.largeText;
    this.view.textScale = big ? 1.3 : 1;
    this.momo.textScale = big ? 1.3 : 1;
    document.documentElement.classList.toggle('large-text', big);
    document.documentElement.classList.toggle('reduce-motion', this.reducedMotion);
    const canvas = this.view.canvas;
    canvas.setAttribute('aria-label', t('canvasLabel'));
    const help = document.getElementById('kb-help');
    if (help) help.textContent = t('kbHelp');
    document.documentElement.lang = this.save.settings.lang ?? detectLang(navigator.language);
    const root = document.documentElement;
    for (const [k, v] of Object.entries(cssVars(this.view.opts.theme))) root.style.setProperty(k, v);
  }

  today(): string {
    return dateKeyOf(this.now());
  }

  // ------------------------------------------------------------ rounds

  startGame(mode: Mode = 'garden'): void {
    // First time ever: a tiny guided lesson first, then this round.
    if (!this.save.settings.tutorialDone) {
      this.startTutorial(() => this.startGame(mode));
      return;
    }
    this.tutorial = null;
    this.keyState = initialKeyState();
    this.view.kb = null;
    this.dailyKey = mode === 'daily' ? this.today() : null;
    const seed = this.dailyKey ? dailySeed(this.dailyKey) : (Math.random() * 2 ** 32) >>> 0;
    this.hud.hidden = false;
    this.game = newGame(mode, seed);
    this.view.state = this.game;
    this.view.hint = [];
    this.view.clearEffects();
    this.view.interactive = true;
    if (this.previewArmed) {
      this.previewArmed = false;
    } else if (this.previewTheme) {
      this.previewTheme = null;
      this.applySettings();
    }
    this.view.markDealt();
    this.particles.clear();
    this.momo.reset();
    this.momo.react('happy', t('momoHello'), performance.now());
    this.clearOverlay();
    this.renderHud();
  }

  // ------------------------------------------------------------ tutorial

  /** Starts the first-play lesson; `then` runs when it is finished or skipped. */
  startTutorial(then: () => void): void {
    this.tutorial = { index: 0, anchor: -1, then, waiting: false };
    this.dailyKey = null;
    this.game = newGame('garden', 20261031);
    this.view.state = this.game;
    this.view.clearEffects();
    this.view.interactive = true;
    this.particles.clear();
    this.momo.reset();
    this.hud.hidden = true;
    this.setupTutorialStep();
  }

  private setupTutorialStep(): void {
    const tut = this.tutorial;
    const g = this.game;
    if (!tut || !g) return;
    const step = TUTORIAL_STEPS[tut.index];
    tut.anchor = setupStep(g, step);
    tut.waiting = false;
    this.view.clearEffects();
    this.view.hint = targetCells(step);
    this.view.markDealt();
    this.view.interactive = true;
    this.momo.react('happy', '', performance.now(), 600);
    this.tutorialBanner(t(step.textKey), tut.index + 1);
    this.announce(t(step.textKey));
  }

  private tutorialBanner(text: string, n: number): void {
    const total = TUTORIAL_STEPS.length;
    const dots = h('div', { class: 'tut-dots', 'aria-label': t('tutProgress', { n, total }) },
      ...TUTORIAL_STEPS.map((_, i) => h('span', { class: i < n ? 'on' : '' })));
    this.overlay.replaceChildren(
      h('div', { class: 'tut-banner', 'data-testid': 'tutorial', role: 'region', 'aria-label': t('howToTitle') },
        dots,
        h('p', { 'data-testid': 'tutorial-text' }, text),
        h('button', { class: 'tut-skip', type: 'button', 'data-testid': 'tutorial-skip', onclick: () => this.finishTutorial() }, t('tutSkip')),
      ),
    );
  }

  private tutorialDrop(slot: number, anchor: number): boolean {
    const tut = this.tutorial!;
    const g = this.game;
    if (!g || tut.waiting) return false;
    const step = TUTORIAL_STEPS[tut.index];
    if (!acceptsDrop(step, tut.anchor, anchor)) {
      this.momo.react('happy', t('tutTryHere'), performance.now());
      return false;
    }
    const res = playMove(g, slot, anchor);
    if (!res) return false;
    this.view.hint = [];
    this.showMoveEffects(res);
    if (!stepDone(step, res)) return true;
    tut.waiting = true;
    this.view.interactive = false;
    this.sfx.step();
    this.momo.react('wow', t('tutGreat'), performance.now());
    window.setTimeout(() => {
      if (this.tutorial !== tut) return;
      tut.index++;
      if (tut.index < TUTORIAL_STEPS.length) this.setupTutorialStep();
      else this.showTutorialDone();
    }, 1300);
    return true;
  }

  private showTutorialDone(): void {
    this.view.interactive = false;
    this.momo.react('happy', '', performance.now());
    this.screen(
      h('h2', null, `🌸 ${t('tutDone')}`),
      btn(t('tutStart'), () => this.finishTutorial(), 'btn primary', undefined, 'tutorial-start'),
    );
    this.announce(t('tutDone'));
  }

  /** Finished or skipped: never shown again automatically. */
  finishTutorial(): void {
    const tut = this.tutorial;
    this.save.settings.tutorialDone = true;
    this.save.settings.seenHowTo = true;
    this.persist();
    this.tutorial = null;
    this.view.hint = [];
    this.clearOverlay();
    tut?.then();
  }

  /** Where the tutorial finger should go (null when it should not be drawn). */
  tutorialFinger(): { from: { x: number; y: number }; to: { x: number; y: number } } | null {
    const tut = this.tutorial;
    if (!tut || tut.waiting || this.view.drag || !this.game) return null;
    const step = TUTORIAL_STEPS[tut.index];
    const l = this.view.layout;
    const pts = targetCells(step).map((i) => cellCenter(l, i));
    const coarse = window.matchMedia?.('(pointer: coarse)').matches ?? false;
    // On touch the dragged shard floats above the finger, so the finger ends lower.
    const lift = dragLift(l, coarse ? 'touch' : 'mouse');
    return {
      from: slotCenter(l, step.slot),
      to: { x: pts.reduce((s, p) => s + p.x, 0) / pts.length, y: pts.reduce((s, p) => s + p.y, 0) / pts.length + lift },
    };
  }

  drop(slot: number, anchor: number): boolean {
    if (this.tutorial) return this.tutorialDrop(slot, anchor);
    const g = this.game;
    if (!g || g.over) return false;
    const res = playMove(g, slot, anchor);
    if (!res) return false;
    if (res.newHand) this.view.markDealt();
    this.showMoveEffects(res);
    this.renderHud();
    if (res.gameOver) this.onNightOver();
    return true;
  }

  onNightOver(): void {
    this.view.interactive = false;
    this.momo.react('sleep', t('momoNight'), performance.now());
    this.sfx.nightEnd();
    this.announce(t('nightEnd'));
    const g = this.game;
    // Let the last bloom play out; skip if the player already left this round.
    window.setTimeout(() => {
      if (this.game === g && g?.over) this.finishRound();
    }, 900);
  }

  finishRound(): void {
    const g = this.game;
    if (!g) return;
    // Continued rounds were recorded once already at their first night end: only the
    // score delta and the newly bloomed constellations are added the second time.
    const delta = this.recordedRound === g ? this.recordedSnapshot : null;
    // Pick up anything another tab saved meanwhile so this write does not undo it.
    if (this.kv) {
      const latest = loadSaveStatus(this.kv);
      if (latest.status === 'ok') this.save = latest.save;
    }
    this.lastRecord = recordRound(this.save, g, this.today(), this.dailyKey ?? undefined, delta ?? undefined);
    this.recordedRound = g;
    this.recordedSnapshot = { score: g.score, codex: { ...g.bloomedCodex } };
    this.persist();
    if (this.lastRecord.newBest) this.sfx.fanfare();
    this.showResult();
  }

  showMoveEffects(res: MoveResult): void {
    const v = this.view;
    const l = v.layout;
    const now = performance.now();
    const waves = this.reducedMotion ? res.bloom.cleared.map(() => 0) : bloomWaveDelays(res.bloom.cleared, res.placed);
    res.bloom.cleared.forEach((i, k) => v.fading.set(i, { color: res.clearedColors[k], t0: now + waves[k] }));
    const cleared = new Set(res.bloom.cleared);
    v.markPlanted(res.placed.filter((i) => !cleared.has(i)), now);
    v.addBeams(res.bloom.lines.map((ln) => lineEnds(ln.id)), now);
    v.addConstellations(res.bloom.constellations.map((c) => c.cells), now);
    const pts = res.placed.map((i) => cellCenter(l, i));
    const cx = pts.reduce((s, p) => s + p.x, 0) / pts.length;
    const cy = pts.reduce((s, p) => s + p.y, 0) / pts.length;
    const b = res.bloom;
    this.reactTo(res, cx, cy);
    if (b.points > 0) {
      v.floatText(`+${res.scoreGained}`, cx, cy - l.cell, FX.scoreText, 26);
      const labels: string[] = [];
      if (b.lines.length) labels.push(b.directions >= 2 ? t('cross', { n: b.crossMultiplier }) : t('bloom'));
      if (b.constellations.length) labels.push(t('constellation'));
      if (b.comboMultiplier > 1) labels.push(t('combo', { n: b.comboMultiplier }));
      labels.forEach((s, k) => v.floatText(s, l.boardCx, l.boardCy - l.cell * 5.2 + k * 32, FX.labelText, 24, 120 + k * 140));
      this.announce(`${labels.join(' ')} +${res.scoreGained}`);
    } else {
      v.floatText(`+${res.scoreGained}`, cx, cy - l.cell * 0.6, FX.smallScoreText, 18);
    }
  }

  /** Particles, sound and Momo's reaction for a move. */
  reactTo(res: MoveResult, cx: number, cy: number): void {
    const l = this.view.layout;
    const now = performance.now();
    const b = res.bloom;
    const waves = this.reducedMotion ? res.bloom.cleared.map(() => 0) : bloomWaveDelays(res.bloom.cleared, res.placed);
    res.bloom.cleared.forEach((i, k) => {
      const p = cellCenter(l, i);
      this.particles.bloomAt(p.x, p.y, l.cell * 1.05, GEM[res.clearedColors[k]] || FX.spark, now, waves[k]);
    });
    if (b.comboMultiplier > 1) {
      this.sfx.combo();
      this.particles.shower(l.boardCx, l.boardCy, l.cell * 6, now, 40);
      this.momo.react('wow', t('momoCombo'), now);
    } else if (b.directions >= 2) {
      this.sfx.cross(b.directions);
      this.particles.ring(cx, cy, l.cell * 2, FX.scoreText, now);
      this.particles.shower(cx, cy, l.cell * 3, now, 24);
      this.momo.react('wow', t('momoCross'), now);
    } else if (b.constellations.length) {
      this.sfx.constellation();
      for (const c of b.constellations) for (const i of c.cells) {
        const p = cellCenter(l, i);
        this.particles.shower(p.x, p.y, l.cell * 0.6, now, 3);
      }
      this.momo.react('happy', t('momoConst'), now);
    } else if (b.lines.length) {
      this.sfx.bloom(b.lines.length);
      this.momo.react('happy', t('momoBloom'), now);
    } else {
      this.sfx.place(shapeOf(res.piece).size);
      if (res.newHand) this.momo.react('happy', '', now, 500);
    }
    if (res.newHand) window.setTimeout(() => this.sfx.newHand(), 120);
    if (res.mercy) this.momo.react('happy', t('momoMercy'), now);
    const g = this.game;
    if (g && !res.gameOver) {
      const room = g.hand.reduce((n, p) => n + (p ? validAnchors(g.board, p).length : 0), 0);
      if (room <= 4) this.momo.react('worry', b.points ? '' : t('momoWorry'), now);
      else this.momo.calm();
    }
  }

  /** Screen-reader announcement. */
  announce(msg: string): void {
    if (this.sr) this.sr.textContent = msg;
  }

  // ------------------------------------------------------------ HUD

  renderHud(): void {
    const g = this.game;
    if (!g || this.hud.hidden) return;
    const l = this.view.layout;
    this.hud.style.width = `${l.column.w}px`;
    const best = g.mode === 'daily' && this.dailyKey ? this.save.daily[this.dailyKey]?.best ?? 0 : this.save.best;
    const mode = g.mode === 'daily' ? t('modeDaily', { date: this.dailyKey ?? '' }) : t('modeGarden');
    this.hud.replaceChildren(
      h('div', { class: 'hud-left' },
        h('button', { class: 'icon-btn', type: 'button', 'aria-label': t('menu'), 'data-testid': 'menu-btn', onclick: () => this.showPause() }, '☰'),
      ),
      h('div', { class: 'score-box' },
        h('div', { class: 'mode' }, mode),
        h('div', { class: 'score', id: 'score', 'aria-live': 'polite', 'aria-label': t('score') }, g.score),
        h('div', { class: 'best' }, t('best', { score: Math.max(best, g.score) })),
      ),
      h('div', { class: 'hud-right' },
        h('button', {
          class: 'icon-btn', type: 'button', 'data-testid': 'mute-btn',
          'aria-label': this.save.settings.muted ? t('unmute') : t('mute'), 'aria-pressed': String(this.save.settings.muted),
          onclick: () => this.toggleMute(),
        }, this.save.settings.muted ? '🔇' : '🔊'),
        g.mode === 'garden'
        ? h('button', {
            class: 'icon-btn', type: 'button', 'data-testid': 'hint-btn', 'aria-label': `${t('hint')} (${t('hintLeft', { n: MAX_HINTS - g.hintsUsed })})`,
            disabled: !canHint(g), onclick: () => void this.useHint(),
          }, '💡', h('span', { class: 'badge' }, MAX_HINTS - g.hintsUsed))
        : null,
      ),
    );
  }

  /** HUD speaker button: master mute, saved immediately. */
  toggleMute(): void {
    this.save.settings.muted = !this.save.settings.muted;
    this.persist();
    this.applySettings();
    if (!this.save.settings.muted) this.sfx.unlock();
    this.toast(this.save.settings.muted ? t('mute') : t('unmute'));
    this.renderHud();
  }

  /** Grants a rewarded-ad benefit: instantly for ad-free supporters, otherwise after a rewarded ad. */
  async reward(placement: RewardPlacement): Promise<boolean> {
    if (this.save.purchases.adFree) return true;
    const ads = this.services.ads;
    if (!ads.isRewardedReady(placement)) {
      this.toast(t('adNotReady'));
      return false;
    }
    this.view.interactive = false;
    const outcome = await ads.showRewarded(placement);
    this.view.interactive = !!this.game && !this.game.over;
    return outcome === 'rewarded';
  }

  async useHint(): Promise<void> {
    const g = this.game;
    if (!g) return;
    if (!canHint(g)) {
      this.toast(g.mode === 'daily' ? t('hintDailyOff') : t('hintLeft', { n: 0 }));
      return;
    }
    if (!(await this.reward('hint')) || this.game !== g) return;
    const mv = bestMove(g);
    if (!mv) {
      this.toast(t('hintNone'));
      return;
    }
    g.hintsUsed++;
    this.view.hint = mv.cells;
    this.renderHud();
  }

  async continueRound(): Promise<void> {
    const g = this.game;
    if (!g || !canContinue(g)) return;
    if (!(await this.reward('continue')) || this.game !== g) return;
    const cleared = rescue(g);
    if (!cleared) return;
    const l = this.view.layout;
    const now = performance.now();
    cleared.forEach((i, k) => {
      const p = cellCenter(l, i);
      this.particles.bloomAt(p.x, p.y, l.cell, FX.rescue, now, k * 20);
    });
    this.momo.react('happy', t('continued'), now);
    this.announce(t('continued'));
    this.clearOverlay();
    this.hud.hidden = false;
    this.view.interactive = true;
    this.renderHud();
    if (g.over) this.onNightOver();
  }

  // ------------------------------------------------------------ screens

  clearOverlay(): void {
    this.overlay.replaceChildren();
  }

  private screen(...children: (Node | null | false)[]): HTMLElement {
    const el = h('div', { class: 'screen', role: 'dialog', 'aria-modal': 'true' }, ...children);
    this.overlay.replaceChildren(el);
    el.querySelector<HTMLButtonElement>('button')?.focus({ preventScroll: true });
    return el;
  }

  toast(msg: string): void {
    this.toastEl.textContent = msg;
    this.toastEl.classList.add('show');
    window.clearTimeout(this.toastTimer);
    this.toastTimer = window.setTimeout(() => this.toastEl.classList.remove('show'), 1800);
  }

  showMenu(): void {
    this.tutorial = null;
    this.hud.hidden = true;
    this.game = null;
    this.view.state = null;
    const streak = liveStreak(this.save, this.today());
    const dailyBest = this.save.daily[this.today()]?.best ?? 0;
    const codex = codexProgress(this.save);
    this.screen(
      h('div', { class: 'title-logo' }, t('company')),
      h('h1', null, t('title')),
      h('p', null, t('tagline')),
      streak > 0 ? h('div', { class: 'streak', 'data-testid': 'streak' }, `🌙 ${t('streak', { n: streak })}`) : null,
      this.save.best > 0 ? h('div', { class: 'sub' }, t('best', { score: this.save.best })) : null,
      btn(t('play'), () => this.startGame('garden'), 'btn primary', t('playSub'), 'play'),
      btn(t('daily'), () => this.startGame('daily'), 'btn pink', dailyBest > 0 ? t('dailyBest', { score: dailyBest }) : t('dailySub'), 'daily'),
      h('div', { class: 'row' },
        btn(t('codex'), () => this.showCodex(), 'btn', `${codex.found}/${codex.total}`, 'codex'),
        btn(t('shop'), () => this.showShop(), 'btn', undefined, 'shop'),
      ),
      btn(t('settings'), () => this.showSettings(), 'btn', undefined, 'settings'),
      this.save.purchases.supporter ? h('div', { style: 'margin-top:10px' }, h('span', { class: 'badge-sup' }, `♥ ${t('supporterBadge')}`)) : null,
    );
  }

  showHowTo(after?: () => void): void {
    this.view.interactive = false;
    this.screen(
      h('h2', null, t('howToTitle')),
      h('p', null, t('howTo1')),
      h('p', null, t('howTo2')),
      h('p', null, t('howTo3')),
      h('p', { class: 'sub' }, `⌨️ ${t('kbHelp')}`),
      btn(t('gotIt'), () => {
        this.save.settings.seenHowTo = true;
        this.persist();
        if (after) {
          after();
          return;
        }
        this.view.interactive = true;
        this.clearOverlay();
      }, 'btn primary', undefined, 'howto-ok'),
    );
  }

  showPause(): void {
    if (!this.game) return;
    this.view.interactive = false;
    const resume = () => {
      this.view.interactive = !this.game?.over;
      this.clearOverlay();
    };
    this.screen(
      h('h2', null, t('menu')),
      btn(t('back'), resume, 'btn primary', undefined, 'resume'),
      btn(t('again'), () => this.startGame(this.game?.mode ?? 'garden'), 'btn', undefined, 'restart'),
      btn(t('settings'), () => this.showSettings(() => this.showPause()), 'btn'),
      btn(t('toMenu'), () => this.showMenu(), 'btn', undefined, 'to-menu'),
    );
  }

  showResult(): void {
    const g = this.game;
    const rec = this.lastRecord;
    if (!g || !rec) return;
    this.hud.hidden = true;
    const codex = Object.entries(g.bloomedCodex);
    this.screen(
      h('div', { class: 'title-logo' }, g.mode === 'daily' ? `${t('cardDaily')} · ${this.dailyKey}` : t('cardGarden')),
      h('h2', { 'data-testid': 'night-end' }, `🌙 ${t('nightEnd')}`),
      h('p', null, t('nightEndSub')),
      h('div', { class: 'big-score', 'data-testid': 'final-score' }, g.score),
      rec.newBest ? h('div', { class: 'new-best', 'data-testid': 'new-best' }, `★ ${t('newBest')}`) : null,
      h('div', { class: 'stat-grid' },
        stat(t('resultBest'), rec.best),
        stat(t('resultMoves'), g.moves),
        stat(t('resultLines'), g.linesBloomed),
        stat(t('resultCross'), g.crossBlooms),
      ),
      h('div', { class: 'sub' }, `${t('resultConst')} ${g.constellations}`),
      codex.length
        ? h('div', { class: 'chips' }, ...codex.map(([id, n]) => h('span', { class: 'chip' }, `${codexName(id)} ×${n}`)))
        : h('div', { class: 'sub' }, t('noConst')),
      canContinue(g)
        ? btn(this.save.purchases.adFree ? t('continueFree') : t('continueAd'), () => void this.continueRound(), 'btn pink', undefined, 'continue')
        : null,
      btn(t('again'), () => this.startGame(g.mode), 'btn primary', undefined, 'again'),
      g.mode === 'garden' ? btn(t('daily'), () => this.startGame('daily'), 'btn pink', undefined, 'result-daily') : null,
      h('div', { class: 'row' },
        btn(t('share'), () => void this.share(), 'btn', undefined, 'share'),
        btn(t('toMenu'), () => this.showMenu(), 'btn', undefined, 'result-menu'),
      ),
      g.mode === 'daily' ? h('div', { class: 'sub' }, t('dailyNoContinue')) : null,
      this.save.purchases.adFree ? null : h('div', { class: 'banner-slot', 'data-testid': 'banner-slot' }, t('bannerSlot')),
    );
  }

  async share(): Promise<void> {
    const g = this.game;
    const rec = this.lastRecord;
    if (!g || !rec) return;
    const cv = renderCard({
      score: g.score,
      best: rec.best,
      newBest: rec.newBest,
      modeLabel: g.mode === 'daily' ? t('cardDaily') : t('cardGarden'),
      dateLabel: this.dailyKey ?? this.today(),
      lines: g.linesBloomed,
      cross: g.crossBlooms,
      codex: Object.entries(g.bloomedCodex),
      codexName,
      supporter: this.save.purchases.supporter,
    });
    const res = await shareCard(cv, `starshard-garden-${this.dailyKey ?? this.today()}-${g.score}.png`);
    if (res !== 'failed') this.toast(t('shared'));
  }

  async buy(id: ProductId): Promise<void> {
    const out = await this.services.purchases.purchase(id);
    if (out !== 'purchased') {
      if (out === 'failed') this.toast(t('purchaseFailed'));
      this.showShop();
      return;
    }
    this.grant(id);
    this.toast(t('purchased'));
    this.showShop();
  }

  grant(id: ProductId): void {
    const p = this.save.purchases;
    if (id === 'ad_free') p.adFree = true;
    else if (id === 'supporter') p.supporter = true;
    else {
      const theme = id === 'theme_dawn' ? 'dawn' : 'aurora';
      if (!p.themes.includes(theme)) p.themes.push(theme);
    }
    this.persist();
  }

  async restorePurchases(): Promise<void> {
    for (const id of await this.services.purchases.restore()) this.grant(id);
    this.toast(t('purchased'));
    this.showShop();
  }

  async previewThemeFor(theme: ThemeKey): Promise<void> {
    if (!(await this.reward('theme_preview'))) {
      this.showShop();
      return;
    }
    this.previewTheme = theme;
    this.previewArmed = true;
    this.applySettings();
    this.toast(t('themePreviewOn', { name: t(THEME_NAME[theme]) }));
    this.showShop();
  }

  showShop(): void {
    const pur = this.save.purchases;
    const owned = (id: ProductId) =>
      id === 'ad_free' ? pur.adFree : id === 'supporter' ? pur.supporter : pur.themes.includes(id === 'theme_dawn' ? 'dawn' : 'aurora');
    const items = CATALOG.filter((p) => p.kind === 'convenience' || p.id === 'supporter').map((p) =>
      h('div', { class: 'setting' },
        h('div', null, t(p.nameKey), p.descKey ? h('div', { class: 'sub' }, t(p.descKey)) : null),
        owned(p.id)
          ? h('span', { class: 'chip' }, t('owned'))
          : h('button', { class: 'toggle', type: 'button', 'data-testid': `buy-${p.id}`, onclick: () => void this.buy(p.id) }, formatKrw(p.priceKrw)),
      ),
    );
    const themes = (['night', 'dawn', 'aurora'] as ThemeKey[]).map((th) => {
      const has = pur.themes.includes(th);
      const product = CATALOG.find((p) => p.id === `theme_${th}`);
      const inUse = (this.previewTheme ?? this.save.theme) === th;
      return h('div', { class: 'setting' },
        h('div', null, h('span', { style: `display:inline-block;width:14px;height:14px;border-radius:4px;margin-right:6px;background:linear-gradient(${themeSwatch(th)})` }), t(THEME_NAME[th])),
        h('div', { style: 'display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end' },
          inUse
            ? h('span', { class: 'chip' }, this.previewTheme === th ? t('themeTrying') : t('themeInUse'))
            : has
              ? h('button', { class: 'toggle', type: 'button', 'data-testid': `use-${th}`, onclick: () => { this.save.theme = th; this.persist(); this.applySettings(); this.showShop(); } }, t('themeUse'))
              : h('button', { class: 'toggle', type: 'button', 'data-testid': `preview-${th}`, onclick: () => void this.previewThemeFor(th) }, `📺 ${t('themeTry')}`),
          !has && product
            ? h('button', { class: 'toggle', type: 'button', 'data-testid': `buy-${product.id}`, onclick: () => void this.buy(product.id) }, formatKrw(product.priceKrw))
            : null,
        ),
      );
    });
    this.screen(
      h('h2', null, t('shopTitle')),
      h('p', { class: 'sub' }, t('shopNote')),
      ...items,
      h('div', { class: 'sub', style: 'margin-top:12px;text-align:left' }, `🎨 ${t('themePreview')}`),
      ...themes,
      h('p', { class: 'example' }, `※ ${t('priceExample')}`),
      btn(t('restore'), () => void this.restorePurchases(), 'btn', undefined, 'restore'),
      btn(t('back'), () => this.showMenu(), 'btn primary', undefined, 'shop-back'),
    );
  }

  showCodex(): void {
    const prog = codexProgress(this.save);
    const cells = CODEX_IDS.map((id) => {
      const n = this.save.codex[id] ?? 0;
      const color = Number(id[1]);
      return h('div', { class: `cell ${n > 0 ? 'on' : 'off'}`, 'data-testid': `codex-${id}` },
        h('span', { class: 'g', style: `color:${GEM[color]}` }, GLYPH_CHAR[color]),
        n > 0 ? codexName(id) : '？',
        n > 0 ? h('div', { class: 'sub' }, `×${n}`) : null,
      );
    });
    this.screen(
      h('h2', null, t('codexTitle')),
      h('div', { class: 'sub' }, t('codexProgress', { n: prog.found, total: prog.total })),
      h('div', { class: 'codex' }, ...cells),
      h('p', { class: 'sub' }, t('codexHint')),
      btn(t('back'), () => this.showMenu(), 'btn primary', undefined, 'codex-back'),
    );
  }

  showSettings(back: () => void = () => this.showMenu()): void {
    const s = this.save.settings;
    const toggle = (label: string, sub: string | null, val: boolean, set: (v: boolean) => void, id: string) =>
      h('div', { class: 'setting' },
        h('div', null, label, sub ? h('div', { class: 'sub' }, sub) : null),
        h('button', {
          class: 'toggle', type: 'button', 'aria-pressed': String(val), 'data-testid': id,
          onclick: () => { set(!val); this.persist(); this.applySettings(); this.showSettings(back); },
        }, val ? t('on') : t('off')),
      );
    const lang = (s.lang ?? detectLang(navigator.language)) as Lang;
    this.screen(
      h('h2', null, t('settingsTitle')),
      h('div', { class: 'setting' },
        h('div', null, t('language')),
        h('button', {
          class: 'toggle', type: 'button', 'data-testid': 'lang',
          onclick: () => {
            s.lang = lang === 'ko' ? 'en' : 'ko';
            setLang(s.lang);
            this.persist();
            this.applySettings();
            this.showSettings(back);
          },
        }, lang === 'ko' ? '한국어' : 'English'),
      ),
      toggle(t('sound'), null, s.sound, (v) => (s.sound = v), 'sound'),
      toggle(t('music'), null, s.music, (v) => (s.music = v), 'music'),
      toggle(t('glyphs'), t('glyphsSub'), s.glyphs, (v) => (s.glyphs = v), 'glyphs'),
      toggle(t('reduceMotion'), null, s.reduceMotion, (v) => (s.reduceMotion = v), 'motion'),
      toggle(t('largeText'), null, s.largeText, (v) => (s.largeText = v), 'large-text'),
      btn(t('howToTitle'), () => this.showHowTo(() => this.showSettings(back)), 'btn', undefined, 'howto'),
      this.game ? null : btn(t('tutorialReplay'), () => this.startTutorial(() => this.showMenu()), 'btn', undefined, 'tutorial-replay'),
      btn(t('resetData'), () => {
        if (!window.confirm(t('resetConfirm'))) return;
        const keep = { ...this.save.settings };
        const purchases = { ...this.save.purchases };
        this.save = defaultSave();
        this.save.settings = keep;
        this.save.purchases = purchases;
        this.persist();
        this.showSettings(back);
      }, 'btn'),
      btn(t('back'), back, 'btn primary', undefined, 'settings-back'),
      navigator.serviceWorker?.controller ? h('p', { class: 'sub' }, `📶 ${t('offline')}`) : null,
    );
  }
}

/** Text stand-ins for the in-game colour glyphs (circle, triangle, diamond, sparkle, ring). */
const GLYPH_CHAR = ['', '●', '▲', '◆', '✦', '◎'];

const THEME_NAME: Record<ThemeKey, 'themeNight' | 'themeDawn' | 'themeAurora'> = { night: 'themeNight', dawn: 'themeDawn', aurora: 'themeAurora' };

function stat(label: string, value: number | string): HTMLElement {
  return h('div', { class: 'stat' }, h('b', null, value), h('span', null, label));
}

export function codexName(id: string): string {
  const m = /^c(\d)-t(\d)$/.exec(id);
  if (!m) return id;
  return `${t(`color${m[1]}` as 'color1')} ${t(`tier${m[2]}` as 'tier1')}`;
}
