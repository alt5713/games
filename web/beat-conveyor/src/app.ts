import Phaser from 'phaser';
import type { GameEngine } from './core/engine';
import { detectLang, setLang, t, type StringKey } from './core/i18n';
import type { LevelData } from './core/level';
import { sound } from './game/audio';
import { GameScene } from './game/GameScene';
import { VIEW_H, VIEW_W } from './game/layout';
import { clear, h } from './ui/dom';
import levelsJson from './data/levels.json';

declare global {
  interface Window {
    __beat?: DebugHook;
  }
}

export interface DebugHook {
  ready: boolean;
  screen: string;
  status(): { status: string; level: number; remaining: number; slotsUsed: number } | null;
  /** 솔버 추천 탭 위치 (페이지 좌표) */
  suggestTap(): { x: number; y: number } | null;
  fps(): number;
}

export class App {
  private stage: HTMLDivElement;
  private ui: HTMLDivElement;
  private game!: Phaser.Game;
  private scene!: GameScene;
  private levels: LevelData[] = levelsJson as LevelData[];
  private levelIndex = 0;
  private screen = 'boot';
  private hud: HTMLDivElement | null = null;

  constructor(root: HTMLElement) {
    this.stage = h('div', { id: 'stage' });
    const gameRoot = document.getElementById('game-root') ?? h('div', { id: 'game-root' });
    const uiRoot = (document.getElementById('ui-root') as HTMLDivElement | null) ?? h('div', { id: 'ui-root' });
    this.stage.append(gameRoot, uiRoot);
    clear(root);
    root.append(this.stage);
    this.ui = uiRoot;
    this.fit();
    window.addEventListener('resize', () => this.fit());
  }

  private fit(): void {
    const w = Math.min(window.innerWidth, (window.innerHeight * 9) / 16);
    const hgt = (w * 16) / 9;
    this.stage.style.width = `${w}px`;
    this.stage.style.height = `${hgt}px`;
    document.documentElement.style.setProperty('--u', `${w / VIEW_W}px`);
    this.game?.scale.refresh();
  }

  async boot(): Promise<void> {
    setLang(detectLang(navigator.language));
    await new Promise<void>((resolve) => {
      this.game = new Phaser.Game({
        type: Phaser.AUTO,
        parent: 'game-root',
        width: VIEW_W,
        height: VIEW_H,
        backgroundColor: '#14112b',
        scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH },
        fps: { target: 60 },
        render: { antialias: true, powerPreference: 'high-performance' },
        scene: [GameScene],
        banner: false,
      });
      this.game.events.once('scene-ready', (s: GameScene) => {
        this.scene = s;
        resolve();
      });
    });
    this.installDebugHook();
    const q = new URLSearchParams(location.search).get('level');
    if (q && Number(q) >= 1 && Number(q) <= this.levels.length) this.levelIndex = Number(q) - 1;
    this.showTitle();
  }

  private installDebugHook(): void {
    window.__beat = {
      ready: true,
      screen: this.screen,
      status: () => {
        const e = this.scene.engine;
        return e ? { status: e.status, level: this.levelIndex + 1, remaining: e.board.remaining, slotsUsed: e.slotsUsed } : null;
      },
      suggestTap: () => {
        const p = this.scene.suggestedPoint();
        if (!p) return null;
        const r = this.game.canvas.getBoundingClientRect();
        return { x: r.left + (p.x / VIEW_W) * r.width, y: r.top + (p.y / VIEW_H) * r.height };
      },
      fps: () => this.game.loop.actualFps,
    };
  }

  private setScreen(name: string, el: HTMLElement | null): void {
    this.screen = name;
    if (window.__beat) window.__beat.screen = name;
    clear(this.ui);
    this.hud = null;
    if (el) this.ui.append(el);
  }

  private showTitle(): void {
    this.scene.clearLevel();
    const el = h(
      'div',
      { class: 'screen', 'data-screen': 'title' },
      h(
        'div',
        { class: 'title-wrap' },
        h('div', { class: 'logo' }, t('app.title'), h('small', {}, t('app.tentative'))),
        h('div', { class: 'tagline' }, t('app.tagline')),
        h('div', { class: 'menu' }, h('button', { class: 'btn primary wide', 'data-action': 'play', onclick: () => this.play(this.levelIndex) }, t('menu.playLevel', { n: this.levelIndex + 1 }))),
      ),
      h('div', { class: 'footer' }, t('app.disclaimer'), h('br'), `© StarRoad · ${t('app.company')}`),
    );
    this.setScreen('title', el);
  }

  private play(index: number): void {
    sound.unlock();
    this.levelIndex = index;
    const level = this.levels[index];
    this.setScreen('game', this.buildHud(level));
    this.scene.startLevel(
      level,
      {
        onWin: (e) => this.onWin(e),
        onLose: (e) => this.onLose(e),
        onChange: () => undefined,
        onToast: (k) => this.toast(k),
      },
      { hint: index < 3, colorGlyphs: false },
    );
  }

  private buildHud(level: LevelData): HTMLDivElement {
    const hud = h(
      'div',
      { class: 'passthrough', style: 'position:absolute;inset:0' },
      h(
        'div',
        { class: 'hud-top' },
        h('button', { class: 'btn icon', 'aria-label': t('menu.home'), onclick: () => this.showTitle() }, '⌂'),
        h('div', { class: 'title' }, t('hud.level', { n: level.index + 1 }), h('small', {}, level.name.ko)),
      ),
      h('div', { class: 'slots-label' }, t('hud.slots')),
    );
    this.hud = hud;
    return hud;
  }

  private toast(key: StringKey): void {
    const el = h('div', { class: 'toast' }, t(key));
    (this.hud ?? this.ui).append(el);
    window.setTimeout(() => el.remove(), 1700);
  }

  private modal(...children: (Node | string)[]): HTMLDivElement {
    const bg = h('div', { class: 'modal-bg' }, h('div', { class: 'modal' }, ...children));
    this.ui.append(bg);
    return bg;
  }

  private onWin(_e: GameEngine): void {
    const next = (this.levelIndex + 1) % this.levels.length;
    const m = this.modal(
      h('h3', { 'data-result': 'won' }, t('win.title')),
      h('div', { class: 'row' }, h('button', { class: 'btn primary', onclick: () => { m.remove(); this.play(next); } }, t('win.next'))),
    );
  }

  private onLose(e: GameEngine): void {
    const m = this.modal(
      h('h3', { 'data-result': 'lost' }, t(e.loseReason === 'noRobots' ? 'lose.noRobots' : 'lose.title')),
      h('div', { class: 'col' },
        e.canContinue() ? h('button', { class: 'btn pink', onclick: () => { m.remove(); this.scene.continueGame(); } }, t('lose.continueAd')) : '',
        h('button', { class: 'btn', onclick: () => { m.remove(); this.play(this.levelIndex); } }, t('lose.retry')),
      ),
    );
  }
}
