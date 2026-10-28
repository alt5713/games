/**
 * 앱 오케스트레이터: 저장 불러오기, 로비 ↔ 런 전환, 연습실 적립, UI 모달, 효과음.
 */
import { World, type GameEvent } from './core/world';
import { detectLang, t, type Lang, type StringKey } from './core/i18n';
import { loadSave, writeSave, defaultSave, type SaveData, type StorageLike } from './core/save';
import { buildStats } from './core/build';
import { computeReward, doubleResult, summarize } from './core/rewards';
import { applyRunResult, buyMeta, selectCharacter, selectStage, setCostume, unlockCharacter } from './core/profile';
import { accrueOffline, accrueOnline, capAmount, capHours, claim, ratePerHour, upgrade, upgradeCost } from './core/idle';
import { ENEMIES, ENEMY_KINDS } from './data/enemies';
import { getCharacter, type CharacterId } from './data/characters';
import { STAGE_IDS } from './data/stages';
import type { MetaId } from './data/meta';
import type { GameScene } from './game/GameScene';
import { charKey } from './game/textures';
import { Audio, type Sfx } from './game/audio';
import { h } from './ui/dom';
import { Hud, banner, buildList, hint } from './ui/hud';
import { levelUpModal } from './ui/levelup';
import { resultsModal } from './ui/results';
import { Lobby, type IdleView } from './ui/lobby';
import { shopView } from './ui/shop';
import { mockAdPresenter, mockPurchasePresenter } from './ui/mockOverlays';
import { createAdProvider, readAdConfig, shouldShowInterstitial, type AdPlacement, type AdProvider } from './services/ads';
import { createPurchaseProvider, grantPurchase, type PurchaseProvider } from './services/purchases';
import { TUTORIAL_KEYS, TUTORIAL_REWARD, advanceTutorial, claimAchievement, claimMission, missionDef, recordDaily, recordLifetime, rolloverDaily, skipTutorial } from './core/retention';
import { missionText } from './ui/lobby';

const ONLINE_TICK_MS = 5000;
/** 터치 기기를 가로로 눕힌 상태 (style.css 의 .rotate-hint 와 같은 조건) */
export const LANDSCAPE_QUERY = '(orientation: landscape) and (pointer: coarse) and (max-height: 540px)';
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
  private landscape: MediaQueryList | null = null;
  readonly ads: AdProvider;
  readonly iap: PurchaseProvider;
  /** 저장을 불러온 결과 (변조 탐지 시 로비에서 안내) */
  readonly loadStatus: ReturnType<typeof loadSave>['status'];

  constructor(
    readonly scene: GameScene,
    readonly root: HTMLElement,
    readonly storage: StorageLike | null,
    env: Record<string, string | boolean | undefined> = {},
    readonly now: () => number = () => Date.now(),
  ) {
    const lang = () => this.lang;
    this.ads = createAdProvider(readAdConfig(env), mockAdPresenter(root, lang));
    this.iap = createPurchaseProvider(String(env.VITE_IAP_PROVIDER || 'mock'), storage, mockPurchasePresenter(root, lang));
    void this.ads.init();
    void this.iap.init();
    const res = loadSave(storage, now(), detectLang(typeof navigator !== 'undefined' ? navigator.language : undefined));
    this.save = res.data;
    this.loadStatus = res.status;
    // 처음 시작: 기기에서 '동작 줄이기'를 켰다면 화면 흔들림·번쩍임을 기본으로 끈다
    if (res.status === 'new' && typeof matchMedia !== 'undefined' && matchMedia('(prefers-reduced-motion: reduce)').matches) this.save.settings.shake = false;
    if (res.status === 'corrupt') console.warn('[save] corrupt save backed up and reset');
    if (res.status === 'tampered') console.warn('[save] save checksum mismatch; backed up and reset');
    scene.hooks.onFrame = (w) => this.onFrame(w);
    scene.hooks.onEvents = (ev) => this.onEvents(ev);
    const unlock = () => this.audio.unlock();
    window.addEventListener('pointerdown', unlock, { once: true });
    window.addEventListener('keydown', unlock, { once: true });
    document.addEventListener('visibilitychange', () => this.onVisibility());
    window.addEventListener('keydown', (e) => this.onKey(e));
    // 모바일 가로 회전: 런 중이면 일시정지하고 '세로로 돌려 주세요' 안내 (CSS 가 .rotate-hint 를 보여 줌)
    this.landscape = typeof matchMedia !== 'undefined' ? matchMedia(LANDSCAPE_QUERY) : null;
    this.landscape?.addEventListener?.('change', () => this.onOrientation());
    root.parentElement?.append(h('div', { class: 'rotate-hint', role: 'alert', 'data-testid': 'rotate-hint' }, this.L('app.rotate')));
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
    this.rollDaily();
    this.persist();
    this.showLobby();
    if (this.loadStatus === 'tampered') this.toast(this.L('save.tampered'));
    else if (r.clock === 'backward') this.toast(this.L('practice.clockWarn'));
    else if (r.gained >= 1) this.toast(this.L('practice.welcome', { n: Math.floor(r.gained) }));
  }

  /** 날짜가 바뀌었으면 새 미션으로 (받지 않은 달성 보상은 자동 지급 + 알림) */
  private rollDaily(): void {
    const got = rolloverDaily(this.save, this.now());
    if (got > 0) this.toast(`+${got} ${this.L('common.shards')} (${this.L('mission.title')})`);
  }

  persist(): void {
    this.lastSave = performance.now();
    writeSave(this.storage, this.save);
  }

  private applySettings(): void {
    const s = this.save.settings;
    this.audio.enabled = s.sound;
    this.scene.opts = { lowFx: s.lowFx, shake: s.shake, colorblind: s.colorblind };
    document.documentElement.lang = s.lang;
    this.root.classList.toggle('cb', s.colorblind);
    this.root.parentElement?.querySelector('.rotate-hint')?.replaceChildren(this.L('app.rotate'));
    document.title = `${this.L('app.title')} ${this.L('app.workingTitle')} - StarRoad`;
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
    const wall = this.now();
    // 멈춰 있던 탭이 복귀 직후 이 타이머부터 실행되면 단조 경과가 짧게 잡히므로, 벽시계 공백이 훨씬 크면 오프라인 계산을 쓴다
    if (wall - this.save.idle.lastTickAt > mono - this.monoAt + 60_000) accrueOffline(this.save.idle, wall, this.save.best.time);
    else accrueOnline(this.save.idle, mono - this.monoAt, wall, this.save.best.time);
    this.monoAt = mono;
    if (this.lobby && !this.world && Math.floor(this.save.idle.stored) !== before && (this.lobby.tab === 'practice' || before === 0)) this.lobby.render();
    if (mono - this.lastSave > AUTOSAVE_MS) this.persist();
  }

  private onOrientation(): void {
    if (this.landscape?.matches) this.pause();
  }

  /** 데스크톱 키: Esc/P 일시정지·재개, 레벨업 1~4 선택·R 다시 뽑기 */
  private onKey(e: KeyboardEvent): void {
    const w = this.world;
    if (!w || e.repeat) return;
    const k = (e.key ?? '').toLowerCase();
    if (k === 'escape' || k === 'p') {
      if (this.scene.paused && this.modal?.dataset.testid === 'pause-modal') this.resume();
      else this.pause();
      return;
    }
    if (w.state === 'levelup' && this.modal?.dataset.testid === 'levelup') {
      const btn = k === 'r' ? this.modal.querySelector<HTMLButtonElement>('[data-testid=reroll]') : this.modal.querySelector<HTMLButtonElement>(`[data-testid=choice-${Number(k) - 1}]`);
      if (btn && !btn.disabled) btn.click();
    }
  }

  private onVisibility(): void {
    if (document.visibilityState === 'hidden') {
      this.onlineTick();
      this.persist();
      this.audio.suspend();
      if (this.world && this.world.state === 'playing') this.pause();
    } else {
      const r = accrueOffline(this.save.idle, this.now(), this.save.best.time);
      // 시계를 되돌린 경우엔 미션도 바꾸지 않는다
      if (r.clock === 'ok') this.rollDaily();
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

  /** 연습실 보상 받기. double = 보상형 광고 2배 */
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

  /**
   * 보상형 광고 시청. 보상을 받아도 되면 true.
   * '광고 제거' 구매자는 시청 없이 바로 보상 (같은 횟수 제한 안에서).
   */
  async watchRewarded(placement: AdPlacement): Promise<boolean> {
    if (this.save.ads.removed) return true;
    if (!this.ads.isReady('rewarded')) {
      this.toast(this.L('ad.unavailable'));
      return false;
    }
    const r = await this.ads.showRewarded(placement);
    if (r.error === 'unavailable') this.toast(this.L('ad.unavailable'));
    return r.rewarded;
  }

  async buy(productId: string): Promise<void> {
    const r = await this.iap.purchase(productId);
    if (r.ok || r.error === 'already_owned') {
      grantPurchase(this.save, productId);
      this.sfx('coin');
      this.persist();
      this.toast(this.L('shop.thanks'));
    } else if (r.error !== 'cancelled') this.toast(this.L('shop.failed'));
    this.lobby?.render();
  }

  async restore(): Promise<void> {
    const ids = await this.iap.restore();
    let n = 0;
    for (const id of ids) if (grantPurchase(this.save, id)) n++;
    this.persist();
    this.toast(this.L('shop.restored', { n: ids.length }));
    if (n) this.sfx('coin');
    this.lobby?.render();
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
    this.coach?.remove();
    this.coach = null;
    this.rollDaily();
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
      selectStage: (id) => this.act(() => selectStage(this.save, id)),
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
        const purchases = this.save.purchases; // 구매 내역·광고 제거 권리는 지우지 않는다
        const removed = this.save.ads.removed;
        this.save = defaultSave(this.now(), this.lang);
        this.save.purchases = purchases;
        this.save.ads.removed = removed || purchases.some((p) => p.endsWith('remove_ads'));
        this.persist();
        this.showLobby('home');
      },
      renderShop: () => this.renderShop(),
      claimMission: (id) => this.act(() => claimMission(this.save, id) > 0, 'coin'),
      claimAchievement: (id) => this.act(() => claimAchievement(this.save, id) > 0, 'coin'),
      click: () => this.sfx('click'),
    });
    if (tab) this.lobby.tab = tab;
    this.lobby.render();
    this.root.append(this.lobby.el);
  }

  private renderShop(): HTMLElement {
    return shopView(this.lang, this.save, (id) => void this.buy(id), () => void this.restore());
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
    const w = new World({ seed: (this.now() & 0x7fffffff) | 1, stats: buildStats(ch.id, this.save.meta), startWeapon: ch.startWeapon, stage: this.save.stage.selected });
    this.world = w;
    this.runFinished = false;
    this.hud = new Hud(this.lang, () => this.pause());
    this.root.append(this.hud.el);
    this.lastState = '';
    this.scene.startRun(w, ch.id, this.save.costume[ch.id]);
    this.sfx('click');
    if (!this.save.tutorial.done) this.showCoach();
    else if (this.save.stats.runs < 3) {
      const touch = typeof matchMedia !== 'undefined' && matchMedia('(pointer: coarse)').matches;
      hint(this.root, this.L(touch ? 'hud.hint' : 'hud.hintDesktop'));
    }
  }

  // ------------------------------------------------------------ 튜토리얼 (첫 플레이 3단계)

  private coach: HTMLElement | null = null;

  private showCoach(): void {
    this.coach?.remove();
    const tu = this.save.tutorial;
    const txt = h('div', { class: 'txt' }, h('small', {}, this.L('tutorial.title', { n: tu.step + 1 })), this.L(TUTORIAL_KEYS[tu.step]));
    this.coach = h('div', { class: 'coach', role: 'status', 'aria-live': 'polite', 'data-testid': 'coach', 'data-step': String(tu.step) },
      txt,
      h('button', { class: 'btn', 'data-testid': 'coach-skip', onclick: () => {
        skipTutorial(this.save.tutorial);
        this.coach?.remove();
        this.coach = null;
        this.persist();
      } }, this.L('tutorial.skip')),
    );
    this.root.append(this.coach);
  }

  private tickTutorial(w: World): void {
    const tu = this.save.tutorial;
    if (tu.done || !this.coach) return;
    if (!advanceTutorial(tu, w)) return;
    if (tu.done) {
      this.coach.remove();
      this.coach = null;
      this.save.shards += TUTORIAL_REWARD;
      this.sfx('coin');
      this.toast(this.L('tutorial.done', { n: TUTORIAL_REWARD }));
    } else this.showCoach();
    this.persist();
  }

  private showModal(el: HTMLElement | null): void {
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
        h('p', {}, this.L('pause.build')),
        buildList(this.lang, this.world),
        h('button', { class: 'btn primary wide', 'data-testid': 'resume', onclick: () => this.resume() }, this.L('pause.resume')),
        h('button', { class: 'btn wide', 'data-testid': 'quit', onclick: () => this.quit() }, this.L('pause.quit')),
      ),
    );
  }

  resume(): void {
    if (!this.scene.paused) return;
    this.showModal(null);
    this.scene.resume();
  }

  private quit(): void {
    this.gaveUp = true;
    this.scene.paused = false;
    this.showModal(null);
    this.world?.giveUp();
  }

  private gaveUp = false;
  /** 이번 런의 결과(보상)를 이미 반영했는지 — 이중 지급 방지 */
  private runFinished = false;

  private onFrame(w: World): void {
    this.hud?.update(w);
    this.tickTutorial(w);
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

  /** 사망: 런당 1회 부활(보상형 광고) 제안. 포기했거나 이미 부활했으면 바로 결과. */
  private onDeath(w: World, _prev: string): void {
    this.sfx('lose');
    const canOffer = !this.gaveUp && w.revives === 0 && (this.save.ads.removed || this.ads.isReady('rewarded'));
    if (!canOffer) {
      this.finishRun(w);
      return;
    }
    const reviveBtn = h('button', {
      class: 'btn pink wide', 'data-testid': 'revive',
      onclick: async () => {
        reviveBtn.disabled = true;
        giveUpBtn.disabled = true;
        const ok = await this.watchRewarded('rewarded_revive');
        if (this.runFinished || this.world !== w) return;
        if (ok && w.revive()) {
          this.showModal(null);
          this.lastState = w.state;
          this.sfx('levelup');
        } else {
          reviveBtn.disabled = false;
          giveUpBtn.disabled = false;
        }
      },
    }, this.L(this.save.ads.removed ? 'dead.reviveNoAds' : 'dead.revive'));
    const giveUpBtn = h('button', { class: 'btn wide', 'data-testid': 'giveup', onclick: () => this.finishRun(w) }, this.L('dead.giveup'));
    this.showModal(
      h('div', { class: 'modal', 'data-testid': 'dead' },
        h('h2', {}, this.L('dead.title')),
        reviveBtn,
        giveUpBtn,
      ),
    );
  }

  private finishRun(w: World): void {
    if (this.runFinished || this.world !== w) return;
    this.runFinished = true;
    const s = summarize(w);
    const r = computeReward(s, w.stats.goldMult);
    const clearedBefore = this.save.stage.cleared.length;
    const { newBest } = applyRunResult(this.save, s, r);
    recordLifetime(this.save, s);
    this.rollDaily();
    const done = recordDaily(this.save.daily, s);
    if (done.length) this.toast(done.map((id) => this.L('mission.doneToast', { name: missionText(this.lang, missionDef(id)!) })).join(' · '));
    this.coach?.remove();
    this.coach = null;
    if (this.save.stage.cleared.length > clearedBefore && this.save.stage.cleared.length < STAGE_IDS.length) this.toast(this.L('stage.unlockedToast'));
    this.gaveUp = false;
    this.persist();
    // 결과 화면 버튼은 한 번만 동작 (연타 시 전면 광고 계산·새 런이 두 번 일어나던 문제)
    let leaving = false;
    const leave = (next: () => void) => {
      if (leaving) return;
      leaving = true;
      modal.querySelectorAll('button').forEach((b) => (b.disabled = true));
      void this.afterResults(next);
    };
    const double = this.doubleButton(r, () => leaving);
    const modal = resultsModal(this.lang, s, r, newBest, () => leave(() => this.showLobby()), () => leave(() => this.startRun()), double);
    this.showModal(modal);
  }

  /**
   * 결과 2배 (보상형 광고, 런당 1회). 광고를 볼 수 없으면 버튼을 숨긴다.
   * 시청 중에는 결과 화면의 다른 버튼을 잠근다.
   */
  private doubleButton(r: ReturnType<typeof computeReward>, leaving: () => boolean): HTMLButtonElement | null {
    if (r.total <= 0 || !(this.save.ads.removed || this.ads.isReady('rewarded'))) return null;
    const state = { doubled: false };
    const btn: HTMLButtonElement = h('button', {
      class: 'btn pink wide', 'data-testid': 'double',
      onclick: async () => {
        if (state.doubled || leaving()) return;
        const others = [...(btn.parentElement?.querySelectorAll('button') ?? [])];
        others.forEach((b) => (b.disabled = true));
        const ok = await this.watchRewarded('rewarded_results_double');
        const extra = ok ? doubleResult(state, r) : 0;
        if (extra > 0) {
          this.save.shards += extra;
          this.save.stats.totalShards += extra;
          this.sfx('coin');
          this.persist();
          btn.textContent = this.L('result.doubled', { n: extra });
          others.forEach((b) => b !== btn && (b.disabled = false));
          const rw = btn.parentElement?.querySelector('[data-testid=reward]');
          if (rw) rw.textContent = `+${r.total * 2}`;
        } else others.forEach((b) => (b.disabled = false));
      },
    }, this.L(this.save.ads.removed ? 'result.doubleNoAds' : 'result.double', { n: r.total }));
    return btn;
  }

  /** 결과 화면을 닫은 뒤: 정책에 맞으면 전면 광고 1회 (광고 제거 구매 시 없음) */
  private async afterResults(next: () => void): Promise<void> {
    const a = this.save.ads;
    a.runsSinceInterstitial++;
    if (shouldShowInterstitial(a.removed, this.save.stats.runs, a.runsSinceInterstitial) && this.ads.isReady('interstitial')) {
      a.runsSinceInterstitial = 0;
      this.persist();
      await this.ads.showInterstitial('interstitial_results');
    } else this.persist();
    next();
  }

  private showLevelUp(w: World): void {
    this.sfx('levelup');
    const modal: HTMLElement = levelUpModal(
        this.lang,
        w,
        (i) => {
          // 이미 닫혔거나 다른 모달로 바뀐 뒤 늦게 온 클릭은 무시 (연타로 다음 레벨업 카드가 골라지는 것 방지)
          if (this.modal !== modal || w.state !== 'levelup' || this.world !== w) return;
          w.choose(i);
          this.sfx('click');
          this.showModal(null);
          this.lastState = '';
        },
        () => {
          if (this.modal !== modal || !w.reroll()) return;
          this.showLevelUp(w);
        },
      );
    this.showModal(modal);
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
          if (this.save.settings.shake && typeof navigator !== 'undefined' && 'vibrate' in navigator) navigator.vibrate?.(30);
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
