import Phaser from 'phaser';
import { applyClear, BOOSTER_PRICE_STARS, BOOSTERS, buyBooster, claimDaily, consumeBooster, CONTINUE_PRICE_STARS, DAILY_REWARDS, dailyState, localDateString, markInterstitialShown, payContinue, shouldShowInterstitial } from './core/economy';
import type { BoosterKind, GameEngine } from './core/engine';
import { detectLang, getLang, LANGS, setLang, t, type StringKey } from './core/i18n';
import type { LevelData } from './core/level';
import { defaultSave, loadSave, writeSave, type SaveData, type StorageLike } from './core/save';
import levelsJson from './data/levels.json';
import { sound } from './game/audio';
import { GameScene } from './game/GameScene';
import { VIEW_H, VIEW_W } from './game/layout';
import { createAdProvider, readAdConfig, type AdProvider } from './services/ads';
import { createPurchaseProvider, grantPurchase, priceLabel, PRODUCTS, type PurchaseProvider } from './services/purchases';
import { artCanvas } from './ui/art';
import { presentMockAd, presentMockPurchase } from './ui/mockOverlays';
import { clear, h } from './ui/dom';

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
  /** 최근 프레임들의 평균 CPU 시간(ms): Phaser step 시작~렌더 제출 */
  frameCost(): { avgMs: number; maxMs: number; frames: number; updateAvgMs: number; updateMaxMs: number };
  /** 씬의 전체 게임 오브젝트 수 (컨테이너 포함, 누수 점검용) */
  objectCount(): number;
  /** 테스트 가속: 컨베이어 진행 속도 배율 */
  setSpeed(mult: number): void;
  save(): SaveData;
}

const BOOSTER_ICON: Record<BoosterKind, string> = { extraSlot: '➕', remix: '🔀', scout: '🎯' };
const BOOSTER_KEY: Record<BoosterKind, StringKey> = { extraSlot: 'booster.extraSlot', remix: 'booster.remix', scout: 'booster.scout' };

function safeStorage(): StorageLike | null {
  try {
    const s = window.localStorage;
    s.getItem('__probe');
    return s;
  } catch {
    return null;
  }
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
  private storage = safeStorage();
  private save: SaveData = defaultSave();
  private usedHelp = false;
  private ads!: AdProvider;
  private iap!: PurchaseProvider;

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
    this.save = loadSave(this.storage);
    // 레벨 수가 바뀌어도 진행이 범위를 벗어나지 않도록
    const n = this.levels.length;
    this.save.unlocked = Math.min(this.save.unlocked, n - 1);
    this.save.cleared = this.save.cleared.filter((i) => i < n);
    this.save.perfect = this.save.perfect.filter((i) => i < n);
    setLang(this.save.settings.lang ?? detectLang(navigator.language));
    document.documentElement.lang = getLang();
    sound.setSfx(this.save.settings.sfx);
    sound.musicOn = this.save.settings.music;
    this.levelIndex = Math.min(this.save.unlocked, this.levels.length - 1);
    this.ads = createAdProvider(readAdConfig(import.meta.env), (kind, placement) => {
      this.scene?.setPaused(true);
      return presentMockAd(this.ui, kind, placement);
    });
    this.iap = createPurchaseProvider(String(import.meta.env.VITE_IAP_PROVIDER ?? 'mock'), this.storage, (p) => presentMockPurchase(this.ui, p));
    await Promise.all([this.ads.init(), this.iap.init()]);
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
    // ?level=N: 개발 빌드에서는 아무 레벨, 배포 빌드에서는 이미 열린 레벨만
    const qi = Number(q) - 1;
    if (q && qi >= 0 && qi < this.levels.length && (import.meta.env.DEV || qi <= this.save.unlocked)) this.levelIndex = qi;
    document.addEventListener('visibilitychange', () => {
      sound.setSuspended(document.hidden);
      if (document.hidden && this.screen === 'game' && !this.scene.isBusy()) this.openPause();
    });
    this.showTitle();
  }

  private persist(): void {
    writeSave(this.storage, this.save);
  }

  private installDebugHook(): void {
    let t0 = 0;
    let sum = 0;
    let max = 0;
    let n = 0;
    this.game.events.on(Phaser.Core.Events.PRE_STEP, () => (t0 = performance.now()));
    this.game.events.on(Phaser.Core.Events.POST_RENDER, () => {
      const d = performance.now() - t0;
      sum += d;
      max = Math.max(max, d);
      n++;
    });
    window.__beat = {
      ready: true,
      screen: this.screen,
      status: () => {
        const e = this.scene.engine;
        return e ? { status: e.status, level: this.levelIndex + 1, remaining: e.board.remaining, slotsUsed: e.slotsUsed } : null;
      },
      suggestTap: () => {
        if (this.ui.querySelector('.modal-bg')) return null;
        const p = this.scene.suggestedPoint();
        if (!p) return null;
        const r = this.game.canvas.getBoundingClientRect();
        return { x: r.left + (p.x / VIEW_W) * r.width, y: r.top + (p.y / VIEW_H) * r.height };
      },
      fps: () => this.game.loop.actualFps,
      frameCost: () => {
        const u = this.scene.updateCost;
        const r = { avgMs: n ? sum / n : 0, maxMs: max, frames: n, updateAvgMs: u.n ? u.sum / u.n : 0, updateMaxMs: u.max };
        sum = max = n = 0;
        u.sum = u.max = u.n = 0;
        return r;
      },
      objectCount: () => {
        const count = (list: Phaser.GameObjects.GameObject[]): number =>
          list.reduce((n, o) => n + 1 + (o instanceof Phaser.GameObjects.Container ? count(o.list) : 0), 0);
        return count(this.scene.children.list);
      },
      setSpeed: (m: number) => this.scene.setSpeed(m),
      save: () => structuredClone(this.save),
    };
  }

  private setScreen(name: string, el: HTMLElement | null): void {
    this.screen = name;
    if (window.__beat) window.__beat.screen = name;
    clear(this.ui);
    this.hud = null;
    if (el) this.ui.append(el);
  }

  private levelName(l: LevelData): string {
    return l.name[getLang()];
  }

  private starsPill(): HTMLElement {
    return h('div', { class: 'pill', 'data-stars': '' }, `★ ${this.save.stars}`);
  }

  private refreshStars(): void {
    this.ui.querySelectorAll('[data-stars]').forEach((el) => (el.textContent = `★ ${this.save.stars}`));
  }

  // ------------------------------------------------------------------ screens

  private showTitle(): void {
    this.scene.clearLevel();
    const daily = dailyState(this.save, localDateString(new Date()));
    const mascot = artCanvas(this.levels[5].grid, 8, false, 'mascot');
    const el = h(
      'div',
      { class: 'screen', 'data-screen': 'title' },
      h('div', { class: 'topbar' }, h('div', { class: 'grow' }), this.starsPill()),
      h(
        'div',
        { class: 'title-wrap' },
        mascot,
        h('div', { class: 'logo' }, t('app.title'), h('small', {}, t('app.tentative'))),
        h('div', { class: 'tagline' }, t('app.tagline')),
        h(
          'div',
          { class: 'menu' },
          h('button', { class: 'btn primary wide', 'data-action': 'play', onclick: () => this.play(this.levelIndex) }, '▶ ' + t('menu.playLevel', { n: this.levelIndex + 1 })),
          h('button', { class: 'btn', 'data-action': 'levels', onclick: () => this.showLevels() }, t('menu.levels')),
          h('button', { class: 'btn', 'data-action': 'gallery', onclick: () => this.showGallery() }, t('menu.gallery')),
          h('button', { class: 'btn', 'data-action': 'daily', onclick: () => this.openDaily() }, t('menu.daily'), daily.canClaim ? h('span', { class: 'badge' }, '!') : ''),
          h('button', { class: 'btn', 'data-action': 'shop', onclick: () => this.showShop() }, t('menu.shop')),
          h('button', { class: 'btn wide small', 'data-action': 'settings', onclick: () => this.showSettings() }, '⚙ ' + t('menu.settings')),
        ),
      ),
      h('div', { class: 'footer' }, t('app.disclaimer'), h('br'), `© StarRoad · ${t('app.company')}`),
    );
    this.setScreen('title', el);
  }

  private backBar(title: string): HTMLElement {
    return h('div', { class: 'topbar' }, h('button', { class: 'btn icon', 'aria-label': t('menu.back'), onclick: () => this.showTitle() }, '←'), h('h2', { class: 'grow' }, title), this.starsPill());
  }

  private showLevels(): void {
    const grid = h('div', { class: 'level-grid' });
    this.levels.forEach((_l, i) => {
      const locked = i > this.save.unlocked;
      const done = this.save.cleared.includes(i);
      const cls = ['level-cell', locked ? 'locked' : '', done ? 'done' : '', i === this.save.unlocked ? 'current' : ''].join(' ');
      grid.append(
        h(
          'button',
          { class: cls, disabled: locked, 'aria-label': `${t('hud.level', { n: i + 1 })} ${locked ? t('levels.locked') : ''}`, onclick: () => !locked && this.play(i) },
          locked ? '🔒' : String(i + 1),
          done ? h('small', {}, this.save.perfect.includes(i) ? '★★' : '★') : '',
        ),
      );
    });
    this.setScreen('levels', h('div', { class: 'screen', 'data-screen': 'levels' }, this.backBar(t('levels.title')), grid));
  }

  private showGallery(): void {
    const grid = h('div', { class: 'gallery-grid' });
    for (const l of this.levels) {
      const done = this.save.cleared.includes(l.index);
      grid.append(h('div', { class: 'gallery-cell' }, artCanvas(l.grid, 4, !done, ''), done ? `${l.index + 1}. ${this.levelName(l)}` : `${l.index + 1}. ${t('gallery.hidden')}`));
    }
    this.setScreen(
      'gallery',
      h(
        'div',
        { class: 'screen', 'data-screen': 'gallery' },
        this.backBar(t('gallery.title')),
        h('div', { class: 'muted' }, t('gallery.progress', { n: this.save.cleared.length, total: this.levels.length })),
        grid,
      ),
    );
  }

  protected shopBody(): HTMLElement[] {
    const boosters = h(
      'div',
      { class: 'card' },
      h('h4', {}, t('shop.boosterTitle')),
      ...BOOSTERS.map((k) =>
        h(
          'div',
          { class: 'setting-row' },
          h('div', { style: 'text-align:left' }, `${BOOSTER_ICON[k]} ${t(BOOSTER_KEY[k])} ×${this.save.boosters[k]}`, h('div', { class: 'muted', style: 'font-size:.75em' }, t(`${BOOSTER_KEY[k]}.desc` as StringKey))),
          h('button', { class: 'btn small', 'data-buy-booster': k, onclick: () => this.buyBoosterStars(k, () => this.showShop()) }, `★ ${BOOSTER_PRICE_STARS}`),
        ),
      ),
    );
    const p = PRODUCTS[0];
    const owned = this.save.purchases.includes(p.id);
    const iapCard = h(
      'div',
      { class: 'card', 'data-product': p.id },
      h('h4', {}, '🚫📺 ' + t(p.titleKey)),
      h('div', {}, t(p.descKey)),
      owned
        ? h('div', { class: 'reward' }, t('shop.owned'))
        : h('button', { class: 'btn primary', 'data-action': 'buy-iap', onclick: () => void this.buyProduct(p.id) }, t('shop.buy', { price: priceLabel(p, getLang()) })),
      h('div', { class: 'muted', style: 'font-size:.75em' }, t('shop.priceNote')),
      h('button', { class: 'btn small', 'data-action': 'restore', onclick: () => void this.restorePurchases() }, t('shop.restore')),
    );
    return [iapCard, boosters];
  }

  private async buyProduct(id: string): Promise<void> {
    const res = await this.iap.purchase(id);
    if (res.ok || res.error === 'already_owned') {
      if (grantPurchase(this.save, id)) {
        sound.coin();
        this.toast('shop.thanks');
      }
      this.persist();
    } else if (res.error !== 'cancelled') {
      this.toast('shop.failed');
    }
    this.showShop();
  }

  private async restorePurchases(): Promise<void> {
    const ids = await this.iap.restore();
    for (const id of ids) grantPurchase(this.save, id);
    this.persist();
    this.showShop();
    this.toast(ids.length ? 'shop.restored' : 'shop.nothingToRestore');
  }

  private showShop(): void {
    this.setScreen('shop', h('div', { class: 'screen', 'data-screen': 'shop' }, this.backBar(t('shop.title')), ...this.shopBody()));
  }

  private showSettings(): void {
    const toggle = (label: StringKey, get: () => boolean, set: (v: boolean) => void) => {
      const btn = h('button', { class: 'btn small' }, get() ? t('settings.on') : t('settings.off'));
      btn.addEventListener('click', () => {
        set(!get());
        this.persist();
        btn.textContent = get() ? t('settings.on') : t('settings.off');
      });
      return h('div', { class: 'setting-row' }, h('span', {}, t(label)), btn);
    };
    const langRow = h(
      'div',
      { class: 'setting-row' },
      h('span', {}, t('settings.language')),
      h(
        'div',
        { style: 'display:flex;gap:8px' },
        ...LANGS.map((l) =>
          h('button', { class: `btn small ${getLang() === l ? 'primary' : ''}`, onclick: () => { this.save.settings.lang = l; setLang(l); document.documentElement.lang = l; this.persist(); this.showSettings(); } }, l === 'ko' ? '한국어' : 'English'),
        ),
      ),
    );
    const card = h(
      'div',
      { class: 'card' },
      langRow,
      toggle('settings.sfx', () => this.save.settings.sfx, (v) => { this.save.settings.sfx = v; sound.setSfx(v); }),
      toggle('settings.music', () => this.save.settings.music, (v) => { this.save.settings.music = v; sound.setMusic(v); }),
      toggle('settings.colorGlyphs', () => this.save.settings.glyphs, (v) => (this.save.settings.glyphs = v)),
      h('button', { class: 'btn small', onclick: () => this.confirmReset() }, t('settings.reset')),
    );
    this.setScreen(
      'settings',
      h('div', { class: 'screen', 'data-screen': 'settings' }, this.backBar(t('settings.title')), card, h('div', { class: 'footer' }, t('app.disclaimer'), h('br'), `© StarRoad · ${t('app.company')} · v0.1.0`)),
    );
  }

  private confirmReset(): void {
    const m = this.modal(
      h('h3', {}, t('settings.reset')),
      h('div', {}, t('settings.resetConfirm')),
      h('div', { class: 'row' },
        h('button', { class: 'btn', onclick: () => m.remove() }, t('common.cancel')),
        h('button', { class: 'btn pink', onclick: () => { const lang = this.save.settings.lang; this.save = defaultSave(); this.save.settings.lang = lang; this.levelIndex = 0; sound.setSfx(this.save.settings.sfx); sound.setMusic(this.save.settings.music); this.persist(); m.remove(); this.showTitle(); } }, t('common.ok')),
      ),
    );
  }

  private openDaily(): void {
    const today = localDateString(new Date());
    const st = dailyState(this.save, today);
    const grid = h('div', { class: 'daily-grid' });
    DAILY_REWARDS.forEach((r, i) => {
      const day = i + 1;
      const got = st.canClaim ? day < st.day : day <= st.day;
      const cls = ['daily-cell', day === 7 ? 'big' : '', got ? 'got' : '', day === st.day ? 'today' : ''].join(' ');
      grid.append(h('div', { class: cls }, t('daily.day', { n: day }), h('br'), `★ ${r.stars}`, r.boosters ? h('div', {}, t('daily.boosterPack')) : ''));
    });
    const m = this.modal(
      h('h3', {}, t('daily.title')),
      st.streakBroken ? h('div', { class: 'muted' }, t('daily.streakReset')) : '',
      grid,
      st.canClaim
        ? h('button', { class: 'btn primary', 'data-action': 'claim', onclick: () => { claimDaily(this.save, today); this.persist(); sound.coin(); m.remove(); this.showTitle(); } }, t('daily.claim'))
        : h('div', { class: 'muted' }, t('daily.claimed')),
      h('button', { class: 'btn small', onclick: () => m.remove() }, t('menu.close')),
    );
  }

  // ------------------------------------------------------------------ gameplay

  private play(index: number): void {
    sound.unlock();
    this.levelIndex = index;
    this.usedHelp = false;
    const level = this.levels[index];
    this.save.stats.plays++;
    this.persist();
    const hud = this.buildHud(level);
    this.setScreen('game', hud);
    this.hud = hud;
    this.scene.startLevel(
      level,
      {
        onWin: (e) => this.onWin(e),
        onLose: (e) => this.onLose(e),
        onChange: (e) => this.updateBoosters(e),
        onToast: (k) => this.toast(k),
      },
      { hint: index < 3, colorGlyphs: this.save.settings.glyphs },
    );
    if (index === 0) this.toast('hud.tapHint');
  }

  private buildHud(level: LevelData): HTMLDivElement {
    const boosters = h('div', { class: 'hud-bottom' });
    for (const k of BOOSTERS) {
      boosters.append(
        h('button', { class: 'booster', 'data-booster': k, 'aria-label': t(`${BOOSTER_KEY[k]}.desc` as StringKey), onclick: () => this.onBooster(k) }, h('span', {}, BOOSTER_ICON[k]), h('span', {}, t(BOOSTER_KEY[k])), h('span', { class: 'count' }, '')),
      );
    }
    const hud = h(
      'div',
      { class: 'passthrough', style: 'position:absolute;inset:0', 'data-screen': 'game' },
      h(
        'div',
        { class: 'hud-top' },
        h('button', { class: 'btn icon', 'aria-label': t('hud.pause'), 'data-action': 'pause', onclick: () => this.openPause() }, 'Ⅱ'),
        h('div', { class: 'title' }, t('hud.level', { n: level.index + 1 }), h('small', {}, this.levelName(level))),
        this.starsPill(),
      ),
      h('div', { class: 'slots-label' }, t('hud.slots')),
      boosters,
    );
    return hud;
  }

  private updateBoosters(e: GameEngine): void {
    if (!this.hud) return;
    for (const k of BOOSTERS) {
      const btn = this.hud.querySelector<HTMLButtonElement>(`[data-booster="${k}"]`);
      if (!btn) continue;
      const n = this.save.boosters[k];
      const count = btn.querySelector('.count')!;
      count.textContent = n > 0 ? String(n) : '+';
      count.classList.toggle('plus', n <= 0);
      btn.classList.toggle('armed', k === 'scout' && e.scoutArmed);
    }
  }

  private onBooster(k: BoosterKind): void {
    sound.unlock();
    const e = this.scene.engine;
    if (!e || e.status !== 'playing') return;
    if (this.save.boosters[k] <= 0) {
      this.openBoosterOffer(k);
      return;
    }
    if (!this.scene.useBooster(k)) {
      this.toast('booster.cannotUse');
      return;
    }
    consumeBooster(this.save, k);
    this.usedHelp = true;
    this.persist();
    this.updateBoosters(e);
    if (k === 'scout') this.toast('hud.scoutHint');
  }

  private boosterOfferExtras(k: BoosterKind, close: () => void): HTMLElement[] {
    if (!this.ads.isReady('rewarded')) return [];
    return [
      h('button', { class: 'btn pink', 'data-action': 'ad-booster', onclick: async () => {
        const r = await this.ads.showRewarded('rewarded_booster');
        if (r.rewarded) {
          this.save.boosters[k]++;
          this.persist();
          sound.coin();
        } else if (r.error === 'unavailable') this.toast('ad.unavailable');
        close();
      } }, '📺 ' + t('booster.watchAd')),
    ];
  }

  private openBoosterOffer(k: BoosterKind): void {
    this.scene.setPaused(true);
    const close = () => {
      m.remove();
      this.scene.setPaused(false);
      const e = this.scene.engine;
      if (e) this.updateBoosters(e);
      this.refreshStars();
    };
    const m = this.modal(
      h('h3', {}, `${BOOSTER_ICON[k]} ${t('booster.buyTitle', { name: t(BOOSTER_KEY[k]) })}`),
      h('div', { class: 'muted' }, t(`${BOOSTER_KEY[k]}.desc` as StringKey)),
      h('div', { class: 'col' },
        h('button', { class: 'btn primary', disabled: this.save.stars < BOOSTER_PRICE_STARS, onclick: () => this.buyBoosterStars(k, close) }, t('booster.buyStars', { n: BOOSTER_PRICE_STARS })),
        ...this.boosterOfferExtras(k, close),
        h('button', { class: 'btn small', onclick: close }, t('menu.close')),
      ),
    );
  }

  private buyBoosterStars(k: BoosterKind, after: () => void): void {
    if (!buyBooster(this.save, k)) {
      this.toast('booster.notEnough');
      sound.error();
      return;
    }
    sound.coin();
    this.persist();
    after();
  }

  private openPause(): void {
    // 이미 끝난 판(승리 연출/패배 대기 중)에는 일시정지를 열지 않는다: 보상 누락·모달 겹침 방지
    if (this.ui.querySelector('.modal-bg') || this.scene.isBusy()) return;
    this.scene.setPaused(true);
    const m = this.modal(
      h('h3', {}, t('pause.title')),
      h('div', { class: 'col' },
        h('button', { class: 'btn primary', onclick: () => { m.remove(); this.scene.setPaused(false); } }, t('pause.resume')),
        h('button', { class: 'btn', onclick: () => { m.remove(); this.play(this.levelIndex); } }, t('pause.restart')),
        h('button', { class: 'btn', onclick: () => { m.remove(); this.showTitle(); } }, t('pause.quit')),
      ),
    );
  }

  private toast(key: StringKey): void {
    const el = h('div', { class: 'toast' }, t(key));
    (this.hud ?? this.ui).append(el);
    window.setTimeout(() => el.remove(), 1700);
  }

  private modal(...children: (Node | string)[]): HTMLDivElement {
    const bg = h('div', { class: 'modal-bg' }, h('div', { class: 'modal', role: 'dialog' }, ...children));
    this.ui.append(bg);
    return bg;
  }

  private onWin(e: GameEngine): void {
    const level = this.levels[this.levelIndex];
    const perfect = !this.usedHelp && e.stats.continues === 0;
    const res = applyClear(this.save, this.levelIndex, this.levels.length, perfect);
    this.persist();
    this.refreshStars();
    const isLast = this.levelIndex === this.levels.length - 1;
    const next = Math.min(this.levelIndex + 1, this.levels.length - 1);
    const goNext = () => {
      m.remove();
      this.afterWin(this.levelIndex, () => (isLast ? this.showGallery() : this.play(next)));
    };
    const m = this.modal(
      h('h3', { 'data-result': 'won' }, t('win.title')),
      artCanvas(level.grid, 10),
      h('div', {}, this.levelName(level)),
      h('div', { class: 'reward' }, t('win.reward', { n: res.stars }), res.perfectBonus ? h('div', { style: 'font-size:.7em' }, t('win.perfect', { n: res.perfectBonus })) : ''),
      isLast ? h('div', {}, t('win.allClear')) : '',
      h('div', { class: 'row' },
        h('button', { class: 'btn', 'data-action': 'replay', onclick: () => { m.remove(); this.afterWin(this.levelIndex, () => this.play(this.levelIndex)); } }, t('win.replay')),
        h('button', { class: 'btn primary', 'data-action': 'next', onclick: goNext }, isLast ? t('menu.gallery') : t('win.next')),
      ),
    );
  }

  /** 클리어 후 다음 화면으로 가기 전: 전면 광고 정책(3판마다 이하, 광고 제거 시 없음). */
  private afterWin(clearedIndex: number, next: () => void): void {
    if (!shouldShowInterstitial(this.save, clearedIndex) || !this.ads.isReady('interstitial')) {
      next();
      return;
    }
    markInterstitialShown(this.save);
    this.persist();
    void this.ads.showInterstitial('interstitial_level_end').then(next, next);
  }

  /** 이어하기: 보상형 광고 (끝까지 시청 시 슬롯 +1 하고 계속) */
  private continueExtras(resume: () => void): HTMLElement[] {
    if (!this.ads.isReady('rewarded')) return [];
    return [
      h('button', { class: 'btn pink', 'data-action': 'ad-continue', onclick: async () => {
        const r = await this.ads.showRewarded('rewarded_continue');
        if (r.rewarded) resume();
        else if (r.error === 'unavailable') this.toast('ad.unavailable');
      } }, '📺 ' + t('lose.continueAd')),
    ];
  }

  private onLose(e: GameEngine): void {
    this.save.stats.losses++;
    this.persist();
    const resume = () => {
      m.remove();
      this.usedHelp = true;
      this.scene.setPaused(false);
      this.scene.continueGame();
    };
    const m = this.modal(
      h('h3', { 'data-result': 'lost' }, t(e.loseReason === 'noRobots' ? 'lose.noRobots' : 'lose.title')),
      h('div', { class: 'col' },
        ...(e.canContinue() ? this.continueExtras(resume) : []),
        e.canContinue()
          ? h('button', { class: 'btn primary', disabled: this.save.stars < CONTINUE_PRICE_STARS, onclick: () => { if (payContinue(this.save)) { this.persist(); this.refreshStars(); resume(); } } }, t('lose.continueStars', { n: CONTINUE_PRICE_STARS }))
          : '',
        h('button', { class: 'btn', 'data-action': 'retry', onclick: () => { m.remove(); this.play(this.levelIndex); } }, t('lose.retry')),
        h('button', { class: 'btn small', onclick: () => { m.remove(); this.showTitle(); } }, t('menu.home')),
      ),
    );
  }
}
