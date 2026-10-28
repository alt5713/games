import Phaser from 'phaser';
import { applyClear, BOOSTER_PRICE_STARS, BOOSTERS, buyBooster, claimDaily, consumeBooster, CONTINUE_PRICE_STARS, DAILY_REWARDS, dailyState, localDateString, markInterstitialShown, payContinue, shouldShowInterstitial } from './core/economy';
import { calibrateOffset, CALIBRATION_MIN_TAPS, OFFSET_LIMIT_MS, rating as rateClear, type JudgedTap, type RhythmTracker } from './core/beat';
import type { BoosterKind, GameEngine } from './core/engine';
import { detectLang, getLang, LANGS, setLang, t, type StringKey } from './core/i18n';
import type { LevelData } from './core/level';
import { WORLDS } from './core/worlds';
import { ACHIEVEMENTS, evaluateAchievements, isAchieved } from './core/achievements';
import { applyChallengeClear, challengeDoneToday, challengeLevel } from './core/challenge';
import { needsRotateHint } from './core/pause';
import { Tutorial, TUTORIAL_DONE, type TutorialEvent } from './core/tutorial';
import { getTrack } from './core/tracks';
import { defaultSave, loadSaveDetailed, writeSave, type SaveData, type StorageLike } from './core/save';
import levelsJson from './data/levels.json';
import { sound } from './game/audio';
import { GameScene } from './game/GameScene';
import { VIEW_H, VIEW_W } from './game/layout';
import { createAdProvider, readAdConfig, type AdProvider } from './services/ads';
import { createPurchaseProvider, grantPurchase, ownedSkins, priceLabel, PRODUCT_IDS, PRODUCTS, REMOVE_ADS_PRODUCT_IDS, type Product, type PurchaseProvider, type SkinId } from './services/purchases';
import { artCanvas } from './ui/art';
import { presentMockAd, presentMockPurchase } from './ui/mockOverlays';
import { clear, h } from './ui/dom';

/** ★ 등급 표시 (채운 별 + 빈 별) */
function starsText(n: number): string {
  return '★'.repeat(n) + '☆'.repeat(3 - n);
}

const SKIN_ICON: Record<SkinId, string> = { classic: '🤖', shades: '😎', stars: '🤩' };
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
  private saveReadOnly = false;
  /** 일일 도전을 시작한 날짜 (자정을 넘겨 클리어해도 그 날짜의 도전으로 기록) */
  private challengeDate = '';
  /** 지금 판이 일반 레벨인지 일일 도전인지 */
  private mode: 'level' | 'challenge' = 'level';
  private tutorial: Tutorial | null = null;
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
    this.rotateHint = h('div', { class: 'rotate-hint', 'data-rotate-hint': '', hidden: true }, h('div', { class: 'rotate-icon' }, '📱'), h('div', { 'data-rotate-text': '' }, ''));
    this.stage.append(this.rotateHint);
    this.fit();
    window.addEventListener('resize', () => this.fit());
    window.addEventListener('orientationchange', () => this.fit());
  }

  private rotateHint: HTMLDivElement;


  private fit(): void {
    const w = Math.min(window.innerWidth, (window.innerHeight * 9) / 16);
    const hgt = (w * 16) / 9;
    this.stage.style.width = `${w}px`;
    this.stage.style.height = `${hgt}px`;
    document.documentElement.style.setProperty('--u', `${w / VIEW_W}px`);
    this.game?.scale.refresh();
    this.checkOrientation();
  }

  /** 세로 전용: 터치 기기를 가로로 눕히면 안내를 띄우고 게임을 멈춘다. 다시 세우면 일시정지 메뉴에서 이어서 */
  private checkOrientation(): void {
    const coarse = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;
    const need = needsRotateHint(window.innerWidth, window.innerHeight, coarse);
    this.rotateHint.hidden = !need;
    this.rotateHint.querySelector('[data-rotate-text]')!.textContent = t('rotate.hint');
    if (!this.scene) return;
    if (need && !this.scene.pauses.has('rotate')) {
      if (this.screen === 'game') this.openPause();
      this.scene.pauses.add('rotate');
    } else if (!need) this.scene.pauses.remove('rotate');
  }

  async boot(): Promise<void> {
    // 범위 검사(레벨 수·상품 ID) + 체크섬 검증. 변조가 감지되면 재화만 초기화된다 (save.ts)
    const loaded = loadSaveDetailed(this.storage, { levelCount: this.levels.length, knownProducts: PRODUCT_IDS, removeAdsProducts: REMOVE_ADS_PRODUCT_IDS });
    this.save = loaded.data;
    // 처음 실행: OS 의 '동작 줄이기' 설정을 따름
    if (loaded.integrity === 'new' && typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches) this.save.settings.reduceMotion = true;
    if (loaded.integrity === 'tampered') console.warn('[save] checksum mismatch: currency reset');
    // 더 새 버전의 저장: 덮어쓰지 않도록 이번 세션은 저장하지 않는다 (예전 빌드로 롤백된 경우)
    this.saveReadOnly = loaded.integrity === 'future';
    if (loaded.integrity !== 'ok' && loaded.integrity !== 'new') this.persist();
    setLang(this.save.settings.lang ?? detectLang(navigator.language));
    document.documentElement.lang = getLang();
    sound.setSfx(this.save.settings.sfx);
    sound.musicOn = this.save.settings.music;
    this.levelIndex = Math.min(this.save.unlocked, this.levels.length - 1);
    this.ads = createAdProvider(readAdConfig(import.meta.env), async (kind, placement) => {
      // 광고가 떠 있는 동안 게임 정지, 광고가 닫히면 이 사유만 해제 (다른 일시정지 사유는 유지)
      this.scene?.pauses.add('ad');
      try {
        return await presentMockAd(this.ui, kind, placement);
      } finally {
        this.scene?.pauses.remove('ad');
      }
    });
    this.iap = createPurchaseProvider(String(import.meta.env.VITE_IAP_PROVIDER ?? 'mock'), this.storage, (p) => presentMockPurchase(this.ui, p));
    await Promise.all([this.ads.init(), this.iap.init()]);
    await this.syncReceipts();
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
    if (import.meta.env.DEV) {
      // 개발 빌드 전용: 디버그 훅 + ?level=N. 배포 빌드에서는 이 블록과 모듈이 통째로 제거된다.
      const { installDevHook } = await import('./debug/devHook');
      installDevHook({ game: this.game, scene: this.scene, ui: this.ui, screen: () => this.screen, levelNumber: () => this.levelIndex + 1, save: () => this.save });
      const qi = Number(new URLSearchParams(location.search).get('level')) - 1;
      if (qi >= 0 && qi < this.levels.length) this.levelIndex = qi;
    }
    document.addEventListener('visibilitychange', () => {
      sound.setSuspended(document.hidden);
      if (document.hidden) {
        // 탭 전환: 일시정지 메뉴를 열어 두고(돌아왔을 때 바로 진행되지 않도록) 숨김 사유 추가
        if (this.screen === 'game') this.openPause();
        this.scene.pauses.add('hidden');
      } else this.scene.pauses.remove('hidden');
    });
    this.checkOrientation();
    this.showTitle();
  }

  /** 스토어 영수증으로 구매 상태 복구 (변조 감지·진행 초기화 뒤에도 결제한 것은 유지). 조용히 실행 */
  private async syncReceipts(): Promise<void> {
    try {
      let changed = false;
      for (const id of await this.iap.restore()) changed = grantPurchase(this.save, id) || changed;
      if (changed) this.persist();
    } catch {
      // 스토어 연결 실패: 다음 실행이나 '구매 복원' 버튼에서 다시 시도
    }
  }

  private persist(): void {
    if (this.saveReadOnly) return;
    writeSave(this.storage, this.save);
  }

  private setScreen(name: string, el: HTMLElement | null): void {
    this.screen = name;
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
          h('button', { class: 'btn', 'data-action': 'challenge', onclick: () => this.playChallenge() }, t('menu.challenge'), challengeDoneToday(this.save, localDateString(new Date())) ? '' : h('span', { class: 'badge' }, '!')),
          h('button', { class: 'btn', 'data-action': 'achievements', onclick: () => this.showAchievements() }, t('menu.achievements'), h('small', { class: 'muted' }, ` ${this.save.achievements.length}/${ACHIEVEMENTS.length}`)),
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
    const sections: HTMLElement[] = [];
    for (const w of WORLDS) {
      const grid = h('div', { class: 'level-grid' });
      for (let i = w.first; i < w.first + w.count && i < this.levels.length; i++) {
        const locked = i > this.save.unlocked;
        const done = this.save.cleared.includes(i);
        const cls = ['level-cell', locked ? 'locked' : '', done ? 'done' : '', i === this.save.unlocked ? 'current' : ''].join(' ');
        grid.append(
          h(
            'button',
            { class: cls, disabled: locked, 'aria-label': `${t('hud.level', { n: i + 1 })} ${locked ? t('levels.locked') : ''}`, onclick: () => !locked && this.play(i) },
            locked ? '🔒' : String(i + 1),
            done ? h('small', { 'aria-label': t('levels.rating', { n: this.save.best[i] ?? 1 }) }, starsText(this.save.best[i] ?? 1)) : '',
          ),
        );
      }
      const track = getTrack(this.levels[w.first]?.track);
      sections.push(
        h('h3', { class: 'world-title', 'data-world': String(w.id) }, t('levels.world', { n: w.id, name: w.name[getLang()] }), h('small', {}, `♪ ${track.name[getLang()]} · ${track.bpm} BPM`)),
        grid,
      );
    }
    this.setScreen('levels', h('div', { class: 'screen', 'data-screen': 'levels' }, this.backBar(t('levels.title')), ...sections));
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
    const removeAds = PRODUCTS.find((x) => x.kind === 'remove_ads')!;
    const adsOwned = this.save.purchases.some((id) => REMOVE_ADS_PRODUCT_IDS.includes(id));
    const iapCard = h(
      'div',
      { class: 'card', 'data-product': removeAds.id },
      h('h4', {}, '🚫📺 ' + t(removeAds.titleKey)),
      h('div', {}, t(removeAds.descKey)),
      adsOwned
        ? h('div', { class: 'reward' }, t('shop.owned'))
        : h('button', { class: 'btn primary', 'data-action': 'buy-iap', onclick: () => void this.buyProduct(removeAds.id) }, t('shop.buy', { price: priceLabel(removeAds, getLang()) })),
      h('div', { class: 'muted', style: 'font-size:.75em' }, t('shop.priceNote')),
      h('button', { class: 'btn small', 'data-action': 'restore', onclick: () => void this.restorePurchases() }, t('shop.restore')),
    );
    // 꾸미기 스킨: 기본 + 스킨 팩 2종 (게임 능력 변화 없음)
    const owned = ownedSkins(this.save);
    const skinRow = (skin: SkinId, label: string, product?: Product) => {
      const has = owned.includes(skin);
      // 영수증이 없는 스킨 값(변조·초기화 뒤)은 기본으로 간주 → '장착 중' 표시도 실제 게임과 일치
      const current = owned.includes(this.save.settings.skin as SkinId) ? this.save.settings.skin : 'classic';
      const equipped = current === skin;
      return h(
        'div',
        { class: 'setting-row', 'data-skin': skin },
        h('div', { style: 'text-align:left' }, `${SKIN_ICON[skin]} ${label}`, product ? h('div', { class: 'muted', style: 'font-size:.75em' }, t(product.descKey)) : ''),
        equipped
          ? h('span', { class: 'reward', style: 'font-size:.8em' }, t('shop.equipped'))
          : has
            ? h('button', { class: 'btn small', 'data-equip': skin, onclick: () => { this.save.settings.skin = skin; this.persist(); this.showShop(); } }, t('shop.equip'))
            : h('button', { class: 'btn small primary', 'data-buy-skin': skin, onclick: () => void this.buyProduct(product!.id) }, priceLabel(product!, getLang())),
      );
    };
    const skinCard = h(
      'div',
      { class: 'card' },
      h('h4', {}, t('shop.skinsTitle')),
      skinRow('classic', t('shop.skin.classic')),
      ...PRODUCTS.filter((x) => x.kind === 'skin_pack').map((x) => skinRow(x.grant.skins[0], t(x.titleKey), x)),
      h('div', { class: 'muted', style: 'font-size:.75em' }, t('shop.priceNote')),
    );
    const policy = h('div', { class: 'muted', 'data-policy': '', style: 'font-size:.8em;text-align:center' }, t('shop.policy'));
    return [iapCard, skinCard, boosters, policy];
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
      // 상태 표시 버튼: '켜짐/꺼짐' + aria-pressed (스크린 리더가 설정 이름과 상태를 함께 읽음)
      const btn = h('button', { class: 'btn small', 'aria-label': t(label), 'data-setting': label });
      const show = () => {
        btn.textContent = get() ? t('settings.on') : t('settings.off');
        btn.setAttribute('aria-pressed', String(get()));
      };
      show();
      btn.addEventListener('click', () => {
        set(!get());
        this.persist();
        show();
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
      toggle('settings.reduceMotion', () => this.save.settings.reduceMotion, (v) => (this.save.settings.reduceMotion = v)),
      this.offsetRow(),
      h('button', { class: 'btn small', onclick: () => this.confirmReset() }, t('settings.reset')),
    );
    this.setScreen(
      'settings',
      h('div', { class: 'screen', 'data-screen': 'settings' }, this.backBar(t('settings.title')), card, h('div', { class: 'footer' }, t('app.disclaimer'), h('br'), `© StarRoad · ${t('app.company')} · v${__APP_VERSION__}`)),
    );
  }

  /** 오디오 지연 보정: −/+ 10ms 와 자동 보정 */
  private offsetRow(): HTMLElement {
    const val = h('span', { 'data-offset-value': '', class: 'offset-value' }, '');
    const show = () => (val.textContent = t('settings.offsetValue', { n: (this.save.settings.audioOffsetMs > 0 ? '+' : '') + this.save.settings.audioOffsetMs }));
    const step = (d: number) => {
      this.save.settings.audioOffsetMs = Math.max(-OFFSET_LIMIT_MS, Math.min(OFFSET_LIMIT_MS, this.save.settings.audioOffsetMs + d));
      this.persist();
      show();
    };
    show();
    return h(
      'div',
      { class: 'setting-col' },
      h('div', { class: 'setting-row' }, h('span', {}, t('settings.audioOffset')), val),
      h(
        'div',
        { class: 'setting-row' },
        h('button', { class: 'btn small', 'aria-label': t('settings.offsetMinus'), 'data-offset': '-10', onclick: () => step(-10) }, '−10'),
        h('button', { class: 'btn small', 'data-action': 'calibrate', onclick: () => this.openCalibration() }, t('settings.calibrate')),
        h('button', { class: 'btn small', 'aria-label': t('settings.offsetPlus'), 'data-offset': '+10', onclick: () => step(10) }, '+10'),
      ),
      h('div', { class: 'muted small-note' }, t('settings.offsetHelp')),
    );
  }

  /** 자동 보정: 클릭 소리(+화면 깜빡임) 12번에 맞춰 탭 → 중앙값으로 보정값 계산 */
  private openCalibration(): void {
    sound.unlock();
    const BEATS = 12;
    const BPM = 100;
    const audioGrid = sound.metronome(BEATS, BPM);
    const grid = audioGrid ?? { bpm: BPM, t0: performance.now() + 600 };
    const latency = audioGrid ? sound.systemLatencyMs() : 0;
    const taps: number[] = [];
    // data-* 는 박자 격자 정보 (e2e 가 정확한 시각에 탭을 재현할 때 사용, 치트 아님)
    const pad = h(
      'button',
      { class: 'calib-pad', 'data-action': 'calib-tap', 'aria-label': t('calib.tap'), 'data-t0': String(grid.t0 + latency), 'data-bpm': String(BPM) },
      t('calib.tap'),
    );
    const status = h('div', { class: 'muted' }, t('calib.progress', { n: 0, total: BEATS }));
    pad.addEventListener('pointerdown', (ev) => {
      taps.push(ev.timeStamp || performance.now());
      status.textContent = t('calib.progress', { n: taps.length, total: BEATS });
    });
    const len = 60_000 / BPM;
    let raf = 0;
    const flash = () => {
      const ph = (((performance.now() - grid.t0 - latency) / len) % 1 + 1) % 1;
      pad.classList.toggle('flash', ph < 0.15 || ph > 0.95);
      raf = requestAnimationFrame(flash);
    };
    raf = requestAnimationFrame(flash);
    const finish = () => {
      cancelAnimationFrame(raf);
      const off = calibrateOffset(grid, taps, latency);
      sound.resumeMusic();
      if (off === null) {
        status.textContent = t('calib.failed', { n: CALIBRATION_MIN_TAPS });
        done.textContent = t('menu.close');
        done.onclick = () => m.remove();
        return;
      }
      this.save.settings.audioOffsetMs = off;
      this.persist();
      m.remove();
      this.showSettings();
      this.toastText(t('calib.result', { n: (off > 0 ? '+' : '') + off }));
    };
    const timer = window.setTimeout(finish, 600 + len * (BEATS + 1));
    const done = h('button', { class: 'btn small', onclick: () => { window.clearTimeout(timer); finish(); } }, t('calib.finish'));
    const m = this.modal(h('h3', {}, t('calib.title')), h('div', {}, t(audioGrid ? 'calib.help' : 'calib.helpVisual')), pad, status, done);
  }

  private confirmReset(): void {
    const m = this.modal(
      h('h3', {}, t('settings.reset')),
      h('div', {}, t('settings.resetConfirm')),
      h('div', { class: 'row' },
        h('button', { class: 'btn', onclick: () => m.remove() }, t('common.cancel')),
        h('button', { class: 'btn pink', onclick: () => { const lang = this.save.settings.lang; this.save = defaultSave(); this.save.settings.lang = lang; this.levelIndex = 0; sound.setSfx(this.save.settings.sfx); sound.setMusic(this.save.settings.music); this.persist(); m.remove(); void this.syncReceipts().then(() => this.showTitle()); } }, t('common.ok')),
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
        ? h('button', { class: 'btn primary', 'data-action': 'claim', onclick: () => { claimDaily(this.save, today); this.checkAchievements(); this.persist(); sound.coin(); m.remove(); this.showTitle(); } }, t('daily.claim'))
        : h('div', { class: 'muted' }, t('daily.claimed')),
      h('button', { class: 'btn small', onclick: () => m.remove() }, t('menu.close')),
    );
  }

  // ------------------------------------------------------------------ gameplay

  private play(index: number): void {
    this.levelIndex = index;
    this.mode = 'level';
    const level = this.levels[index];
    this.startLevel(level, index < 3);
    const tutorial = index === 0 && this.save.tutorial < TUTORIAL_DONE;
    if (tutorial) this.startTutorial();
    else if (index === 0) this.toast('hud.tapHint');
    // 새 장치를 처음 만나는 레벨에서 한 번 설명
    if (level.amps?.length && !this.levels.slice(0, index).some((l) => l.amps?.length)) this.toast('device.amp');
    else if (level.tunnels?.length && !this.levels.slice(0, index).some((l) => l.tunnels?.length)) this.toast('device.tunnel');
    else if (index === WORLDS[1].first) this.toast('device.world2');
  }

  /** 일일 도전: 오늘 날짜로 정해진 레벨 */
  private playChallenge(): void {
    this.mode = 'challenge';
    // 다시 시도해도 같은 날짜의 레벨·보상을 유지 (자정을 넘겨도 그날의 도전)
    if (!this.challengeDate || this.screen !== 'game') this.challengeDate = localDateString(new Date());
    this.startLevel(challengeLevel(this.challengeDate), false);
  }

  /** 같은 판 다시 시작 (일시정지 '처음부터', 실패 '다시 시도') */
  private restart(): void {
    if (this.mode === 'challenge') this.playChallenge();
    else this.play(this.levelIndex);
  }

  private startLevel(level: LevelData, hint: boolean): void {
    sound.unlock();
    this.usedHelp = false;
    this.tutorial = null;
    this.save.stats.plays++;
    this.persist();
    const hud = this.buildHud(level);
    this.setScreen('game', hud);
    this.hud = hud;
    this.scene.startLevel(
      level,
      {
        onWin: (e, r) => (this.mode === 'challenge' ? this.onChallengeWin(e, r) : this.onWin(e, r)),
        onJudge: (tap) => this.onJudge(tap),
        onLose: (e) => this.onLose(e),
        onChange: (e) => this.updateBoosters(e),
        onToast: (k) => this.toast(k),
        onGameEvent: (ev) => {
          if (ev.type === 'launch' || ev.type === 'shot') this.tutorialEvent({ type: ev.type });
        },
      },
      {
        hint,
        colorGlyphs: this.save.settings.glyphs,
        audioOffsetMs: this.save.settings.audioOffsetMs,
        reduceMotion: this.save.settings.reduceMotion,
        // 해금되지 않은 스킨은 기본으로 (영수증 없는 저장값 방어)
        skin: ownedSkins(this.save).includes(this.save.settings.skin as SkinId) ? this.save.settings.skin : 'classic',
      },
    );
  }

  // ---- 튜토리얼 (1레벨 첫 플레이, 3단계)

  private startTutorial(): void {
    this.tutorial = new Tutorial(this.save.tutorial);
    const coach = h(
      'div',
      { class: 'coach', 'data-tutorial': '', role: 'status', 'aria-live': 'polite' },
      h('div', { class: 'coach-step', 'data-tutorial-step': '' }, ''),
      h('div', { class: 'coach-text', 'data-tutorial-text': '' }, ''),
      h('button', { class: 'btn small', 'data-action': 'tutorial-skip', onclick: () => this.tutorialEvent({ type: 'skip' }) }, t('tutorial.skip')),
    );
    this.hud?.append(coach);
    this.renderTutorial();
  }

  private renderTutorial(): void {
    const tut = this.tutorial;
    const el = this.hud?.querySelector<HTMLElement>('[data-tutorial]');
    if (!tut || !el) return;
    if (tut.done) {
      el.remove();
      return;
    }
    el.dataset.step = tut.step!;
    el.querySelector('[data-tutorial-step]')!.textContent = t('tutorial.progress', { n: tut.progress + 1, total: TUTORIAL_DONE });
    el.querySelector('[data-tutorial-text]')!.textContent = t(`tutorial.${tut.step!}` as StringKey);
  }

  private tutorialEvent(ev: TutorialEvent): void {
    const tut = this.tutorial;
    if (!tut || !tut.on(ev)) return;
    this.save.tutorial = tut.progress;
    this.persist();
    this.renderTutorial();
    if (tut.done) {
      this.tutorial = null;
      if (ev.type !== 'skip') this.toast('tutorial.done');
    }
  }

  private buildHud(level: LevelData): HTMLDivElement {
    const boosters = h('div', { class: 'hud-bottom' });
    boosters.append(
      h('button', { class: 'booster hint', 'data-action': 'hint', 'aria-label': t('hint.desc'), onclick: () => this.onHint() }, h('span', {}, '💡'), h('span', {}, t('hud.hint'))),
    );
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
        h('div', { class: 'title' }, this.mode === 'challenge' ? t('menu.challenge') : t('hud.level', { n: level.index + 1 }), h('small', {}, this.levelName(level))),
        this.starsPill(),
      ),
      h('div', { class: 'slots-label' }, t('hud.slots')),
      h('div', { class: 'combo', 'data-combo': '', 'aria-live': 'polite' }, ''),
      boosters,
    );
    return hud;
  }

  private onJudge(tap: JudgedTap): void {
    this.tutorialEvent({ type: 'judge', judgement: tap.judgement });
    const el = this.hud?.querySelector<HTMLElement>('[data-combo]');
    if (el) el.textContent = tap.combo >= 2 ? t('hud.combo', { n: tap.combo }) : '';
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
    // 팝업이 떠 있거나 일시정지 중이면 무시 (키보드로 HUD 에 닿아도 두 번째 팝업이 게임을 재개시키지 않도록)
    if (!e || e.status !== 'playing' || this.ui.querySelector('.modal-bg') || this.scene.paused) return;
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

  /** 힌트: 보상형 광고를 끝까지 보면 15초 동안 추천 로봇 표시 (광고를 쓸 수 없으면 안내만) */
  private onHint(): void {
    sound.unlock();
    const e = this.scene.engine;
    if (!e || e.status !== 'playing' || this.ui.querySelector('.modal-bg')) return;
    if (this.scene.hintActive()) {
      this.toast('hint.active');
      return;
    }
    this.scene.pauses.add('modal');
    const close = () => {
      m.remove();
      this.scene.pauses.remove('modal');
    };
    const m = this.modal(
      h('h3', {}, '💡 ' + t('hint.title')),
      h('div', { class: 'muted' }, t('hint.desc')),
      h('div', { class: 'col' },
        this.ads.isReady('rewarded')
          ? h('button', { class: 'btn pink', 'data-action': 'ad-hint', onclick: async () => {
              const r = await this.ads.showRewarded('rewarded_hint');
              close();
              if (r.rewarded) this.scene.showHintFor(15_000);
              else if (r.error === 'unavailable') this.toast('ad.unavailable');
            } }, '📺 ' + t('hint.watchAd'))
          : h('div', { class: 'muted' }, t('ad.unavailable')),
        h('button', { class: 'btn small', onclick: close }, t('menu.close')),
      ),
    );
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
    this.scene.pauses.add('modal');
    const close = () => {
      m.remove();
      this.scene.pauses.remove('modal');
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
    // 이미 끝난 판(승리 연출/패배 대기 중)이나 다른 팝업이 떠 있으면 열지 않는다: 보상 누락·모달 겹침 방지
    const e = this.scene.engine;
    if (!e || e.status !== 'playing' || this.ui.querySelector('.modal-bg')) return;
    this.scene.pauses.add('menu');
    const m = this.modal(
      h('h3', { 'data-pause': '' }, t('pause.title')),
      h('div', { class: 'col' },
        h('button', { class: 'btn primary', 'data-action': 'resume', onclick: () => { m.remove(); this.scene.pauses.remove('menu'); } }, t('pause.resume')),
        h('button', { class: 'btn', onclick: () => { m.remove(); this.restart(); } }, t('pause.restart')),
        h('button', { class: 'btn', onclick: () => { m.remove(); this.showTitle(); } }, t('pause.quit')),
      ),
    );
  }

  private toast(key: StringKey): void {
    this.toastText(t(key));
  }

  private toastText(text: string): void {
    const el = h('div', { class: 'toast', role: 'status' }, text);
    (this.hud ?? this.ui).append(el);
    window.setTimeout(() => el.remove(), 1700);
  }

  private modal(...children: (Node | string)[]): HTMLDivElement {
    const bg = h('div', { class: 'modal-bg' }, h('div', { class: 'modal', role: 'dialog', 'aria-modal': 'true' }, ...children));
    this.ui.append(bg);
    // 팝업이 떠 있는 동안 뒤의 HUD 는 포커스·클릭 불가
    const hud = this.hud;
    hud?.setAttribute('inert', '');
    const remove = bg.remove.bind(bg);
    bg.remove = () => {
      remove();
      if (!this.ui.querySelector('.modal-bg')) hud?.removeAttribute('inert');
    };
    return bg;
  }

  private onWin(e: GameEngine, rhythm: RhythmTracker): void {
    const level = this.levels[this.levelIndex];
    const perfect = !this.usedHelp && e.stats.continues === 0;
    const stars = rateClear(rhythm.accuracy, e.stats.continues);
    const res = applyClear(this.save, this.levelIndex, this.levels.length, perfect, stars);
    this.save.stats.perfectHits += rhythm.counts.perfect;
    this.save.stats.bestCombo = Math.max(this.save.stats.bestCombo, rhythm.maxCombo);
    this.checkAchievements();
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
      h('div', { class: 'rating', 'data-rating': String(stars), 'aria-label': t('levels.rating', { n: stars }) }, starsText(stars)),
      h('div', { class: 'muted', 'data-accuracy': '' }, t('win.accuracy', { pct: Math.round(rhythm.accuracy * 100), combo: rhythm.maxCombo })),
      h(
        'div',
        { class: 'reward' },
        t('win.reward', { n: res.stars + res.ratingBonus }),
        res.perfectBonus ? h('div', { style: 'font-size:.7em' }, t('win.perfect', { n: res.perfectBonus })) : '',
      ),
      this.doubleStarsButton(res.stars + res.ratingBonus),
      isLast ? h('div', {}, t('win.allClear')) : '',
      h('div', { class: 'row' },
        h('button', { class: 'btn', 'data-action': 'replay', onclick: () => { m.remove(); this.afterWin(this.levelIndex, () => this.play(this.levelIndex)); } }, t('win.replay')),
        h('button', { class: 'btn primary', 'data-action': 'next', onclick: goNext }, isLast ? t('menu.gallery') : t('win.next')),
      ),
    );
  }

  /** 클리어 보상 별 2배 (보상형 광고, 판마다 1번) */
  private doubleStarsButton(n: number): HTMLElement | string {
    if (n <= 0 || !this.ads.isReady('rewarded')) return '';
    const btn = h('button', { class: 'btn pink small', 'data-action': 'ad-double' }, '📺 ' + t('win.doubleAd', { n }));
    btn.addEventListener('click', async () => {
      btn.disabled = true;
      const r = await this.ads.showRewarded('rewarded_double');
      if (r.rewarded) {
        this.save.stars += n;
        this.persist();
        this.refreshStars();
        sound.coin();
        btn.replaceWith(h('div', { class: 'reward', 'data-doubled': '' }, t('win.doubled')));
      } else {
        btn.disabled = false;
        if (r.error === 'unavailable') this.toast('ad.unavailable');
      }
    });
    return btn;
  }

  private onChallengeWin(e: GameEngine, rhythm: RhythmTracker): void {
    const res = applyChallengeClear(this.save, this.challengeDate);
    this.save.stats.wins++;
    this.save.stats.perfectHits += rhythm.counts.perfect;
    this.save.stats.bestCombo = Math.max(this.save.stats.bestCombo, rhythm.maxCombo);
    this.checkAchievements();
    this.persist();
    this.refreshStars();
    const stars = rateClear(rhythm.accuracy, e.stats.continues);
    const m = this.modal(
      h('h3', { 'data-result': 'won', 'data-challenge': '' }, t('challenge.cleared')),
      artCanvas(e.level.grid, 10),
      h('div', {}, this.levelName(e.level)),
      h('div', { class: 'rating', 'data-rating': String(stars) }, starsText(stars)),
      h('div', { class: 'muted' }, t('win.accuracy', { pct: Math.round(rhythm.accuracy * 100), combo: rhythm.maxCombo })),
      res.firstToday
        ? h('div', { class: 'reward' }, t('win.reward', { n: res.reward }), h('div', { style: 'font-size:.7em' }, t('challenge.streak', { n: res.streak })))
        : h('div', { class: 'muted' }, t('challenge.already')),
      h('div', { class: 'row' },
        h('button', { class: 'btn', 'data-action': 'replay', onclick: () => { m.remove(); this.playChallenge(); } }, t('win.replay')),
        h('button', { class: 'btn primary', 'data-action': 'home', onclick: () => { m.remove(); this.showTitle(); } }, t('menu.home')),
      ),
    );
  }

  /** 업적 확인 → 새로 달성하면 토스트 + 보상 */
  private checkAchievements(): void {
    const fresh = evaluateAchievements(this.save);
    if (!fresh.length) return;
    this.persist();
    this.refreshStars();
    fresh.forEach((a, i) => window.setTimeout(() => this.toastText(t('achievement.unlocked', { name: `${a.icon} ${a.name[getLang()]}`, n: a.reward })), i * 1800));
  }

  private showAchievements(): void {
    const list = h('div', { class: 'ach-list' });
    for (const a of ACHIEVEMENTS) {
      const [cur, goal] = a.progress(this.save);
      const done = this.save.achievements.includes(a.id) || isAchieved(a, this.save);
      list.append(
        h(
          'div',
          { class: `ach ${done ? 'done' : ''}`, 'data-achievement': a.id },
          h('div', { class: 'ach-icon', 'aria-hidden': 'true' }, a.icon),
          h(
            'div',
            { class: 'ach-body' },
            h('div', { class: 'ach-name' }, a.name[getLang()], done ? ' ✓' : ''),
            h('div', { class: 'muted' }, a.desc[getLang()]),
            h('div', { class: 'ach-bar', role: 'progressbar', 'aria-valuenow': cur, 'aria-valuemax': goal }, h('span', { style: `width:${Math.round((cur / goal) * 100)}%` })),
          ),
          h('div', { class: 'ach-reward' }, `★ ${a.reward}`),
        ),
      );
    }
    this.setScreen(
      'achievements',
      h('div', { class: 'screen', 'data-screen': 'achievements' }, this.backBar(t('achievements.title')), h('div', { class: 'muted' }, t('achievements.progress', { n: this.save.achievements.length, total: ACHIEVEMENTS.length })), list),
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
      this.scene.continueGame();
    };
    const m = this.modal(
      h('h3', { 'data-result': 'lost' }, t(e.loseReason === 'noRobots' ? 'lose.noRobots' : 'lose.title')),
      h('div', { class: 'col' },
        ...(e.canContinue() ? this.continueExtras(resume) : []),
        e.canContinue()
          ? h('button', { class: 'btn primary', disabled: this.save.stars < CONTINUE_PRICE_STARS, onclick: () => { if (payContinue(this.save)) { this.persist(); this.refreshStars(); resume(); } } }, t('lose.continueStars', { n: CONTINUE_PRICE_STARS }))
          : '',
        h('button', { class: 'btn', 'data-action': 'retry', onclick: () => { m.remove(); this.restart(); } }, t('lose.retry')),
        h('button', { class: 'btn small', onclick: () => { m.remove(); this.showTitle(); } }, t('menu.home')),
      ),
    );
  }
}
