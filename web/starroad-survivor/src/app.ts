/**
 * 앱 오케스트레이터: 저장 불러오기, 로비 ↔ 런 전환, 연습실 적립, UI 모달, 효과음.
 */
import { World, type GameEvent } from './core/world';
import { detectLang, t, type Lang, type StringKey } from './core/i18n';
import { loadSave, writeSave, defaultSave, type SaveData, type StorageLike } from './core/save';
import { buildStats } from './core/build';
import { computeReward, summarize } from './core/rewards';
import { applyRunResult, buyMeta, selectCharacter, setCostume, unlockCharacter } from './core/profile';
import { accrueOffline, accrueOnline, capAmount, capHours, claim, ratePerHour, upgrade, upgradeCost } from './core/idle';
import { ENEMIES, ENEMY_KINDS } from './data/enemies';
import { getCharacter, type CharacterId } from './data/characters';
import type { MetaId } from './data/meta';
import type { GameScene } from './game/GameScene';
import { charKey } from './game/textures';
import { Audio, type Sfx } from './game/audio';
import { h } from './ui/dom';
import { Hud, banner } from './ui/hud';
import { levelUpModal } from './ui/levelup';
import { resultsModal } from './ui/results';
import { Lobby, type IdleView } from './ui/lobby';

const ONLINE_TICK_MS = 5000;
const AUTOSAVE_MS = 30_000;

export class App {
  save: SaveData;
  world: World | null = null;
  readonly audio = new Audio();
  lobby: Lobby | null = null;
  private hud: Hud | null = null;
  private modal: HTMLElement | null = null;
  private lastState = '';
  private monoAt = performance.now();
  private lastSave = 0;
  private imgCache = new Map<string, string>();

  constructor(
    readonly scene: GameScene,
    readonly root: HTMLElement,
    readonly storage: StorageLike | null,
    readonly now: () => number = () => Date.now(),
  ) {
    const res = loadSave(storage, now(), detectLang(typeof navigator !== 'undefined' ? navigator.language : undefined));
    this.save = res.data;
    if (res.status === 'corrupt') console.warn('[save] corrupt save backed up and reset');
    scene.hooks.onFrame = (w) => this.onFrame(w);
    scene.hooks.onEvents = (ev) => this.onEvents(ev);
    const unlock = () => this.audio.unlock();
    window.addEventListener('pointerdown', unlock, { once: true });
    window.addEventListener('keydown', unlock, { once: true });
    document.addEventListener('visibilitychange', () => this.onVisibility());
    window.addEventListener('pagehide', () => this.persist());
    setInterval(() => this.onlineTick(), ONLINE_TICK_MS);
  }

  get lang(): Lang {
    return this.save.settings.lang;
  }

  L(k: StringKey, p?: Record<string, string | number>): string {
    return t(this.lang, k, p);
  }

  /** 씬 준비 후 호출 */
  boot(): void {
    this.applySettings();
    const r = accrueOffline(this.save.idle, this.now(), this.save.best.time);
    this.persist();
    this.showLobby();
    if (r.clock === 'backward') this.toast(this.L('practice.clockWarn'));
    else if (r.gained >= 1) this.toast(this.L('practice.welcome', { n: Math.floor(r.gained) }));
  }

  persist(): void {
    this.lastSave = performance.now();
    writeSave(this.storage, this.save);
  }

  private applySettings(): void {
    const s = this.save.settings;
    this.audio.enabled = s.sound;
    this.scene.opts = { lowFx: s.lowFx, shake: s.shake };
    document.documentElement.lang = s.lang;
    document.title = `${this.L('app.title')} ${this.lang === 'ko' ? '(가칭)' : '(working title)'} - StarRoad`;
  }

  sfx(s: Sfx): void {
    this.audio.play(s);
  }

  toast(text: string): void {
    const el = h('div', { class: 'toast', role: 'status', 'data-testid': 'toast' }, text);
    this.root.append(el);
    setTimeout(() => el.remove(), 3200);
  }

  // ------------------------------------------------------------ 연습실 적립

  private onlineTick(): void {
    const mono = performance.now();
    const before = Math.floor(this.save.idle.stored);
    accrueOnline(this.save.idle, mono - this.monoAt, this.now(), this.save.best.time);
    this.monoAt = mono;
    if (this.lobby && !this.world && Math.floor(this.save.idle.stored) !== before && (this.lobby.tab === 'practice' || before === 0)) this.lobby.render();
    if (mono - this.lastSave > AUTOSAVE_MS) this.persist();
  }

  private onVisibility(): void {
    if (document.visibilityState === 'hidden') {
      this.onlineTick();
      this.persist();
      if (this.world && this.world.state === 'playing') this.pause();
    } else {
      const r = accrueOffline(this.save.idle, this.now(), this.save.best.time);
      this.monoAt = performance.now();
      if (r.clock === 'backward') this.toast(this.L('practice.clockWarn'));
      else if (r.gained >= 1 && !this.world) this.toast(this.L('practice.welcome', { n: Math.floor(r.gained) }));
      this.lobby?.render();
    }
  }

  idleView(): IdleView {
    const s = this.save.idle;
    const best = this.save.best.time;
    return { level: s.level, stored: s.stored, rate: ratePerHour(s.level, best), cap: capAmount(s.level, best), capHours: capHours(s.level), upgradeCost: upgradeCost(s.level) };
  }

  /** 연습실 보상 받기. double = 보상형 광고 2배 (Phase 7 에서 광고 연결) */
  async claimIdle(double: boolean): Promise<void> {
    this.onlineTick();
    if (Math.floor(this.save.idle.stored) < 1) return;
    let mult = 1;
    if (double) {
      const ok = await this.watchRewarded('rewarded_idle_double');
      if (!ok) return;
      mult = 2;
    }
    const got = claim(this.save.idle, mult);
    this.save.shards += got;
    this.sfx('coin');
    this.persist();
    this.toast(`+${got} ${this.L('common.shards')}`);
    this.lobby?.render();
  }

  /** 보상형 광고 시청 (Phase 7 에서 실제 Provider 연결). 보상을 받아도 되면 true */
  protected async watchRewarded(_placement: string): Promise<boolean> {
    return false;
  }

  // ------------------------------------------------------------ 로비

  charImg(id: CharacterId, costume: number): string {
    const key = charKey(id, costume);
    let url = this.imgCache.get(key);
    if (!url) {
      url = this.scene.textures.getBase64(key) as string;
      this.imgCache.set(key, url);
    }
    return url;
  }

  showLobby(tab?: Parameters<Lobby['show']>[0]): void {
    this.world = null;
    this.hud = null;
    this.showModal(null);
    this.scene.endRun();
    this.root.querySelectorAll('.hud, .lobby').forEach((e) => e.remove());
    this.lobby = new Lobby({
      lang: this.lang,
      save: this.save,
      charImg: (id, c) => this.charImg(id, c),
      idle: () => this.idleView(),
      adFree: () => this.save.ads.removed,
      start: () => this.startRun(),
      select: (id) => this.act(() => selectCharacter(this.save, id)),
      unlock: (id) => this.act(() => unlockCharacter(this.save, id), 'coin'),
      costume: (id, c) => this.act(() => setCostume(this.save, id, c)),
      buyMeta: (id: MetaId) => this.act(() => buyMeta(this.save, id), 'coin'),
      claimIdle: (d) => void this.claimIdle(d),
      upgradeIdle: () =>
        this.act(() => {
          const cost = upgrade(this.save.idle, this.save.shards);
          if (cost === null) return false;
          this.save.shards -= cost;
          return true;
        }, 'coin'),
      setLang: (l) => {
        this.save.settings.lang = l;
        this.applySettings();
        this.persist();
        this.showLobby('settings');
      },
      toggle: (k) => {
        this.save.settings[k] = !this.save.settings[k];
        this.applySettings();
        this.act(() => true);
      },
      reset: () => {
        if (!window.confirm(this.L('settings.resetConfirm'))) return;
        const purchases = this.save.purchases; // 구매 내역은 지우지 않는다 (복원 가능)
        this.save = defaultSave(this.now(), this.lang);
        this.save.purchases = purchases;
        this.save.ads.removed = purchases.some((p) => p.endsWith('remove_ads'));
        this.persist();
        this.showLobby('home');
      },
      renderShop: () => this.renderShop(),
      click: () => this.sfx('click'),
    });
    if (tab) this.lobby.tab = tab;
    this.lobby.render();
    this.root.append(this.lobby.el);
  }

  /** 상점 탭 (Phase 7 에서 결제 Provider 와 연결) */
  protected renderShop(): HTMLElement {
    return h('div', { class: 'shop' }, h('h3', {}, this.L('shop.title')), h('p', { class: 'muted' }, this.L('shop.note')));
  }

  private act(fn: () => boolean, sound: Sfx = 'click'): void {
    if (fn()) {
      this.sfx(sound);
      this.persist();
    }
    this.lobby?.render();
  }

  // ------------------------------------------------------------ 런

  startRun(): void {
    this.lobby?.el.remove();
    this.lobby = null;
    this.showModal(null);
    this.root.querySelectorAll('.hud').forEach((e) => e.remove());
    const ch = getCharacter(this.save.selected);
    const w = new World({ seed: (this.now() & 0x7fffffff) | 1, stats: buildStats(ch.id, this.save.meta), startWeapon: ch.startWeapon });
    this.world = w;
    this.hud = new Hud(this.lang, () => this.pause());
    this.root.append(this.hud.el);
    this.lastState = '';
    this.scene.startRun(w, ch.id, this.save.costume[ch.id]);
    this.sfx('click');
  }

  protected showModal(el: HTMLElement | null): void {
    this.modal?.remove();
    this.modal = el;
    if (el) this.root.append(el);
  }

  pause(): void {
    if (!this.world || this.world.state !== 'playing' || this.scene.paused) return;
    this.scene.paused = true;
    this.showModal(
      h('div', { class: 'modal', 'data-testid': 'pause-modal' },
        h('h2', {}, this.L('pause.title')),
        h('button', { class: 'btn primary wide', 'data-testid': 'resume', onclick: () => { this.scene.paused = false; this.showModal(null); } }, this.L('pause.resume')),
        h('button', { class: 'btn wide', 'data-testid': 'quit', onclick: () => { this.scene.paused = false; this.showModal(null); this.world?.giveUp(); this.gaveUp = true; } }, this.L('pause.quit')),
      ),
    );
  }

  protected gaveUp = false;

  private onFrame(w: World): void {
    this.hud?.update(w);
    if (w.state === this.lastState) return;
    const prev = this.lastState;
    this.lastState = w.state;
    if (w.state === 'levelup') this.showLevelUp(w);
    else if (w.state === 'dead') this.onDeath(w, prev);
    else if (w.state === 'won') {
      this.sfx('win');
      this.finishRun(w);
    }
  }

  /** 사망 처리 (Phase 7 에서 부활 광고 제안 추가) */
  protected onDeath(w: World, _prev: string): void {
    this.sfx('lose');
    this.finishRun(w);
  }

  protected finishRun(w: World): void {
    const s = summarize(w);
    const r = computeReward(s, w.stats.goldMult);
    const { newBest } = applyRunResult(this.save, s, r);
    this.gaveUp = false;
    this.persist();
    this.showModal(
      resultsModal(this.lang, s, r, newBest, () => this.afterResults(() => this.showLobby()), () => this.afterResults(() => this.startRun())),
    );
  }

  /** 결과 화면을 닫은 뒤 (Phase 7 에서 전면 광고 빈도 조절 추가) */
  protected afterResults(next: () => void): void {
    next();
  }

  private showLevelUp(w: World): void {
    this.sfx('levelup');
    this.showModal(
      levelUpModal(
        this.lang,
        w,
        (i) => {
          w.choose(i);
          this.sfx('click');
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
      switch (e.type) {
        case 'bossSpawn':
          this.sfx('boss');
          banner(this.root, this.L('hud.bossWarn', { name: this.L(ENEMIES[ENEMY_KINDS[e.v ?? 0]].nameKey) }));
          break;
        case 'swarm':
          banner(this.root, this.L('hud.swarm'));
          break;
        case 'kill':
          this.sfx('kill');
          break;
        case 'hit':
          this.sfx('hit');
          break;
        case 'pickup':
          this.sfx('pickup');
          break;
        case 'hurt':
          this.sfx('hurt');
          break;
        case 'boom':
          this.sfx('boom');
          break;
        case 'zap':
          this.sfx('zap');
          break;
        case 'bossKill':
        case 'chest':
          this.sfx('coin');
          break;
      }
    }
  }
}
