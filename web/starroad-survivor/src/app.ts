/**
 * 앱 오케스트레이터: 화면 전환(로비 ↔ 런), 런 상태 변화 감지, UI 모달 표시.
 */
import { World, type GameEvent } from './core/world';
import { t, type Lang } from './core/i18n';
import { ENEMIES, ENEMY_KINDS } from './data/enemies';
import type { GameScene } from './game/GameScene';
import { h, clear } from './ui/dom';
import { Hud, banner } from './ui/hud';
import { levelUpModal } from './ui/levelup';
import { resultsModal } from './ui/results';
import { computeReward, summarize } from './core/rewards';

export class App {
  lang: Lang = 'ko';
  world: World | null = null;
  private hud: Hud | null = null;
  private modal: HTMLElement | null = null;
  private lastState = '';

  constructor(
    readonly scene: GameScene,
    readonly root: HTMLElement,
  ) {
    scene.hooks.onFrame = (w) => this.onFrame(w);
    scene.hooks.onEvents = (ev) => this.onEvents(ev);
  }

  startRun(): void {
    clear(this.root);
    this.modal = null;
    const w = new World({ seed: (Date.now() & 0x7fffffff) | 1, startWeapon: 'bolt' });
    this.world = w;
    this.hud = new Hud(this.lang, () => this.pause());
    this.root.append(this.hud.el);
    this.lastState = '';
    this.scene.startRun(w, 'lumi', 0);
  }

  private showModal(el: HTMLElement | null): void {
    this.modal?.remove();
    this.modal = el;
    if (el) this.root.append(el);
  }

  private pause(): void {
    if (!this.world || this.world.state !== 'playing') return;
    this.scene.paused = true;
    this.showModal(
      h('div', { class: 'modal', 'data-testid': 'pause-modal' },
        h('h2', {}, t(this.lang, 'pause.title')),
        h('button', { class: 'btn primary wide', onclick: () => { this.scene.paused = false; this.showModal(null); } }, t(this.lang, 'pause.resume')),
        h('button', { class: 'btn wide', 'data-testid': 'quit', onclick: () => { this.scene.paused = false; this.world?.giveUp(); } }, t(this.lang, 'pause.quit')),
      ),
    );
  }

  private onFrame(w: World): void {
    this.hud?.update(w);
    if (w.state === this.lastState) return;
    this.lastState = w.state;
    if (w.state === 'levelup') this.showLevelUp(w);
    else if (w.state === 'dead' || w.state === 'won') this.finishRun(w);
  }

  private finishRun(w: World): void {
    const s = summarize(w);
    const r = computeReward(s, w.stats.goldMult);
    this.showModal(resultsModal(this.lang, s, r, false, () => this.startRun(), () => this.startRun()));
  }

  private showLevelUp(w: World): void {
    this.showModal(
      levelUpModal(
        this.lang,
        w,
        (i) => {
          w.choose(i);
          this.showModal(null);
          this.lastState = '';
        },
        () => {
          w.reroll();
          this.showLevelUp(w);
        },
      ),
    );
  }

  private onEvents(events: GameEvent[]): void {
    for (const e of events) {
      if (e.type === 'bossSpawn') banner(this.root, t(this.lang, 'hud.bossWarn', { name: t(this.lang, ENEMIES[ENEMY_KINDS[e.v ?? 0]].nameKey) }));
      else if (e.type === 'swarm') banner(this.root, t(this.lang, 'hud.swarm'));
    }
  }
}
