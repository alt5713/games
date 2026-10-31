import type { LayerId, SaveState, SeasonId, WeatherId } from '../core/types';
import { bottleSVG, VB_H, VB_W, neighborArt, defs, LAYER_BOX } from './art';
import { ICONS } from './icons';
import { LAYER_IDS, LAYER_BY_ID } from '../data/layers';
import { MATERIALS, MATERIAL_IDS } from '../data/materials';
import { NEIGHBOR_BY_ID } from '../data/neighbors';
import { seasonOf, SEASON_TINT } from '../core/season';
import { weatherFor, isNight, WEATHER_ICON } from '../core/weather';
import { effectiveNow, formatClock, formatDuration, growMs, isRipe, remainingMs } from '../core/time';
import { harvestPlant, plantSeed, waterPlant } from '../core/garden';
import { advanceTutorial, MIST_AFTER, openBottle, rollDay, touch, TUT, type OpenSummary } from '../core/daily';
import { PLANT_BY_ID, PLANTS } from '../data/plants';
import { plantArt, itemArt } from './art';
import { availableRecipes, canCraft, craftItem, moveItem, pickUpItem, placeItem, rotateItem } from '../core/craft';
import { ITEM_BY_ID } from '../data/items';
import { chatWith, feedResident, giveToGuest, maybeArriveGuest, tasteSatisfied, tryMoveIn } from '../core/guests';
import { PLANT_TAG_HINTS, DECOR_TAG_HINTS } from '../data/neighbors';
import { LAYER_HINTS } from '../data/layers';
import type { HintKey } from '../core/types';
import { checkUnlocks, layerStatus } from '../core/progress';
import { NEIGHBORS } from '../data/neighbors';
import { exportKey, importKey } from '../core/save';
import { nextHarvestAt, ripeCount } from '../core/garden';
import { playSfx } from './audio';
import { renderPhoto, framesFor, type FrameId } from './photo';
import { CATALOG, FEATURE_FLAGS } from '../monetization/catalog';
import { MockAdProvider, MockPurchaseProvider } from '../monetization/mock';
import { claimSeedGift, createSeedGift, seedLink } from '../core/share';
import { pick } from '../core/rng';
import { seasonSeedPool } from '../core/season';
import { addCount } from '../core/state';
import { dayKey } from '../core/time';
import { showFog } from './fog';
import { Fx } from './fx';
import { coachStep, TUT_STEPS } from './coach';
import { growthStage } from '../core/time';
import type { Mats } from '../core/types';
import { L, SEASON_NAME, WEATHER_NAME, LAYER_SHORT, setLang, t, type StrKey } from '../i18n';

export type Mode = 'view' | 'water' | 'plant' | 'decor';

const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));

export class App {
  state: SaveState;
  root: HTMLElement;
  mode: Mode = 'view';
  layer: LayerId = 'soil';
  clock: () => number;
  private spin = 0;
  private els!: {
    status: HTMLElement; stage: HTMLElement; wrap: HTMLElement; svg: SVGSVGElement; bubble: HTMLElement;
    tray: HTMLElement; bottom: HTMLElement; tip: HTMLElement; layerName: HTMLElement; toasts: HTMLElement; modal: HTMLElement;
  };
  private scale = 1;
  fx!: Fx;
  /** 직전에 그린 식물 성장 단계(단계가 오르면 통통 연출) */
  private prevStages: Map<string, number> | null = null;
  /** 그린 뒤 보여 줄 손님 도착 연출 */
  private pendingArrival: string | null = null;
  private offsetY = 0;
  /** 심기 모드에서 고른 씨앗 */
  selSeed: string | null = null;
  /** 꾸미기: 보관함에서 고른 가구, 병에서 고른 가구, 탭 */
  selItem: string | null = null;
  selPlaced: { layer: LayerId; idx: number } | null = null;
  decorTab: 'inv' | 'craft' = 'inv';
  private lastTap = { key: '', at: 0 };
  /** 저장 훅(phase 8) */
  onChange: () => void = () => {};
  private drag: { kind: 'seed' | 'item' | 'placed'; id: string; from?: { layer: LayerId; idx: number }; ghost: HTMLElement; sx: number; sy: number; moved: boolean; pid: number } | null = null;

  constructor(root: HTMLElement, state: SaveState, clock: () => number = Date.now) {
    this.root = root;
    this.state = state;
    this.clock = clock;
    setLang(state.lang);
    this.build();
    this.fx = new Fx(root);
    this.renderAll();
    window.addEventListener('resize', () => { this.layout(); this.scheduleCoach(); });
    window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); this.installEvt = e; });
  }

  /** 게임 시작: 오프라인 경과 계산 → 김 서린 병 닦기 → 밤사이 생긴 일 */
  start(): OpenSummary {
    const sum = this.openFlow();
    window.setInterval(() => this.tick(), 30_000);
    return sum;
  }

  /** 병 열기 흐름(처음 열 때와, 오래 떠났다가 탭으로 돌아왔을 때 공통) */
  private openFlow(): OpenSummary {
    const sum = openBottle(this.state, this.clock());
    const arrived = maybeArriveGuest(this.state, this.clock(), this.weather());
    if (arrived) this.pendingArrival = arrived.id;
    this.onChange();
    this.renderAll();
    if (sum.misty) {
      showFog(this.els.stage, t('wipeHint'), t('wipeBtn'), () => this.afterWipe(sum), () => this.sfx('rub'));
      this.scheduleCoach();
      (this.els.stage.querySelector('.fog-label button') as HTMLElement | null)?.focus({ preventScroll: true });
    } else {
      this.afterWipe(sum, true);
    }
    return sum;
  }

  /** 다른 앱·탭으로 갈 때: 시각 기록 후 저장 */
  suspend() {
    touch(this.state, this.clock());
    this.onChange();
  }

  /** 돌아왔을 때: 오래 떠나 있었다면 '밤사이 생긴 일'과 김 서림을 다시 보여 준다 */
  resume() {
    const away = this.clock() - this.state.lastSeen;
    if (away >= MIST_AFTER && !this.els.stage.querySelector('canvas.fog')) {
      this.closeModal();
      this.openFlow();
    } else this.tick();
  }

  afterWipe(sum: OpenSummary, quiet = false) {
    this.sfx('wipe');
    if (this.pendingArrival) setTimeout(() => this.playArrival(), 400);
    if (advanceTutorial(this.state, TUT.WIPE)) { this.commit(); return; }
    if (!quiet || sum.newDay) this.showOvernight(sum);
  }

  showOvernight(sum: OpenSummary) {
    const lines: string[] = [];
    if (sum.awayMs > 60_000) lines.push(t('awayFor', { t: formatDuration(sum.awayMs, this.state.lang) }));
    lines.push(sum.ripened > 0 ? t('ripened', { n: sum.ripened }) : t('nothingNew'));
    if (this.state.guest) lines.push(t('guestHere', { name: L(NEIGHBOR_BY_ID[this.state.guest.id].name) }));
    if (sum.dailySeed) lines.push(t('dailySeed', { plant: L(PLANT_BY_ID[sum.dailySeed].name) }));
    if (sum.waterRefilled) lines.push(t('waterRefill'));
    lines.push(t('todayWeather', { w: `${WEATHER_ICON[sum.weather]} ${L(WEATHER_NAME[sum.weather])}` }));
    this.openModal(`<h2>${esc(t('overnight'))}</h2>${lines.map((l) => `<p>${esc(l)}</p>`).join('')}
      <div class="actions"><button class="pill primary" data-act="close-modal">${esc(t('ok'))}</button></div>`, true);
  }

  tick() {
    // 숨겨진 탭에서는 시각을 갱신하지 않는다(돌아왔을 때 떠나 있던 시간을 제대로 계산하려고)
    if (typeof document !== 'undefined' && document.hidden) return;
    const { newDay, dailySeed } = rollDay(this.state, this.clock());
    touch(this.state, this.clock());
    if (newDay && dailySeed) this.toast(t('dailySeed', { plant: L(PLANT_BY_ID[dailySeed].name) }));
    this.afterTick();
    this.onChange();
    this.renderStatus();
    this.renderBottle();
    if (this.pendingArrival) this.playArrival();
  }

  /** 손님 도착 순간: 병 입구로 쏙 내려와 통통, 반짝, 똑똑 소리와 짧은 대사 */
  playArrival() {
    const id = this.pendingArrival;
    if (!id || this.els.stage.querySelector('canvas.fog')) return;
    this.pendingArrival = null;
    this.sfx('knock');
    const g = this.els.svg.querySelector('[data-guest]');
    this.fx.svgAnim(g, [
      { transform: 'translateY(-70px) scale(.5)', opacity: 0 },
      { transform: 'translateY(6px) scale(1.15,.85)', opacity: 1, offset: 0.6 },
      { transform: 'translateY(-4px) scale(.95,1.05)', offset: 0.8 },
      { transform: 'none', opacity: 1 },
    ], 800);
    const p = this.fx.centerOf(g);
    if (p) {
      setTimeout(() => { this.fx.ring(p, '#fff3b0'); this.fx.burst(p, { colors: ['#fff6b0', '#ffd6e4', '#cfeeff'], shape: 'star', n: 7, spread: 30 }); }, 480);
      this.fx.say({ x: Math.min(p.x, this.root.clientWidth - 110), y: p.y - 30 }, L(NEIGHBOR_BY_ID[id].hello));
    }
    this.fx.bump(this.els.bubble.querySelector('.bubble'), 1.08);
  }
  /** 손님 도착 확인 */
  afterTick() {
    const a = maybeArriveGuest(this.state, this.clock(), this.weather());
    if (!a) return;
    this.pendingArrival = a.id;
    this.toast(t('newGuest'));
    if (a.seedGift) this.toast(t('guestSeed', { plant: L(PLANT_BY_ID[a.seedGift].name) }));
    this.renderBubble();
  }

  /** 건넨 뒤 칸이 취향에 맞게 되면 바로 이사 */
  autoMoveIn() {
    const g = this.state.guest;
    if (!g?.gifted || !tasteSatisfied(this.state, NEIGHBOR_BY_ID[g.id].taste)) return;
    const r = tryMoveIn(this.state, this.clock());
    if (r.ok && r.movedIn) this.celebrateMoveIn(r.id);
  }

  celebrateMoveIn(id: string) {
    advanceTutorial(this.state, TUT.HOME);
    if (!this.state.homeHintShown && this.state.stats.moveIns === 1) this.pendingHomeHint = true;
    this.sfx('movein');
    const n = NEIGHBOR_BY_ID[id];
    this.afterHarvest();
    this.fx.confetti([n.color === '#ffffff' ? '#e3ecf7' : n.color, '#f6b8c8', '#fff0a8', '#9fd59a', '#cfeeff']);
    // 그려진 뒤 새 이웃이 자기 층에서 폴짝
    setTimeout(() => {
      const el = this.els.svg.querySelector(`[data-neighbor="${id}"]`);
      this.fx.svgAnim(el, [{ transform: 'translateY(-40px) scale(.6)', opacity: 0 }, { transform: 'translateY(0) scale(1.2,.8)', opacity: 1, offset: 0.55 }, { transform: 'translateY(-8px) scale(.95,1.05)', offset: 0.75 }, { transform: 'none' }], 900);
      const p = this.fx.centerOf(el);
      if (p) this.fx.burst(p, { colors: ['#fff6b0', '#ffd6e4'], shape: 'star', n: 10, spread: 40 });
    }, 30);
    setTimeout(() => this.openModal(`<div class="guest-head"><svg viewBox="-22 -40 44 46" aria-hidden="true">${defs(this.season())}${neighborArt(id, 0, 0, 1)}</svg>
      <div><h2>${esc(t('moveIn', { name: L(n.name) }))}</h2><p>${esc(t('welcome'))}</p></div></div>
      <div class="say">${esc(L(n.lines[0]))}</div>
      <div class="actions"><button class="pill primary" data-act="close-modal">${esc(t('ok'))}</button></div>`, true), this.fx.enabled ? 700 : 50);
  }

  hintText(id: string, k: HintKey): string {
    const taste = NEIGHBOR_BY_ID[id].taste;
    return k === 'layer' ? L(LAYER_HINTS[taste.layer]) : k === 'plant' ? L(PLANT_TAG_HINTS[taste.plantTag]) : L(DECOR_TAG_HINTS[taste.decorTag]);
  }

  openGuest(extraHint?: HintKey) {
    const g = this.state.guest;
    if (!g) return;
    advanceTutorial(this.state, TUT.GREET);
    // 인사 전에 이미 거뒀다면 거두기 단계는 건너뛴다
    if (this.state.tutorial === TUT.HARVEST && (this.state.produce[NEIGHBOR_BY_ID[g.id].wantPlant] ?? 0) > 0) advanceTutorial(this.state, TUT.HARVEST);
    const n = NEIGHBOR_BY_ID[g.id];
    const ns = this.state.neighbors[g.id];
    const want = PLANT_BY_ID[n.wantPlant];
    const have = this.state.produce[want.id] ?? 0;
    let body = '';
    if (!g.gifted) {
      body = `<div class="say">${esc(t('guestAsk', { plant: L(want.name) }))}</div>
        <p>${esc(t('guestWants', { plant: L(want.name) }))} · ${esc(t('youHave', { n: have }))}</p>
        ${have ? '' : `<p>${esc(t('noProduceYet'))}</p>`}
        <div class="actions"><button class="pill" data-act="close-modal">${esc(t('later'))}</button>
        <button class="pill primary" data-act="give" ${have ? '' : 'disabled'}>${esc(t('give'))}</button></div>`;
    } else {
      const hints = ns.hints.map((k) => `<li>${esc(this.hintText(g.id, k))}</li>`).join('');
      body = (extraHint ? `<div class="say"><b>${esc(t('hintTitle'))}</b><br>“${esc(this.hintText(g.id, extraHint))}”</div>` : `<div class="say">${esc(t('guestThanks'))}</div>`) +
        `<h3>${esc(t('known'))}</h3>${hints ? `<ul>${hints}</ul>` : `<p>${esc(t('noHintsYet'))}</p>`}
        <p><small>${esc(t('stillWaiting'))}</small></p>
        <div class="actions"><button class="pill" data-act="close-modal">${esc(t('later'))}</button>
        <button class="pill primary" data-act="check-home">${esc(t('checkHome'))}</button></div>`;
    }
    this.openModal(`<div class="guest-head"><svg viewBox="-22 -40 44 46" aria-hidden="true">${defs(this.season())}${neighborArt(g.id, 0, 0, 1)}</svg>
      <div><h2>${esc(L(n.name))}</h2><p><small>${esc(L(n.desc))}</small></p></div></div>${body}`);
    this.onChange();
  }

  openResident(id: string) {
    const n = NEIGHBOR_BY_ID[id];
    const r = chatWith(this.state, id, this.clock());
    if (!r) return;
    this.sfx('chat');
    if (r.gift) this.toast(t('giftFromNeighbor', { name: L(n.name), plant: L(PLANT_BY_ID[r.gift].name) }));
    else if (r.gained) this.toast(t('chatIntimacy'));
    const ns = this.state.neighbors[id];
    const have = this.state.produce[n.wantPlant] ?? 0;
    this.openModal(`<div class="guest-head"><svg viewBox="-22 -40 44 46" aria-hidden="true">${defs(this.season())}${neighborArt(id, 0, 0, 1)}</svg>
      <div><h2>${esc(L(n.name))}</h2><p class="hearts" aria-label="${esc(t('intimacy'))} ${ns.intimacy}/10">${'♥'.repeat(Math.ceil(ns.intimacy / 2))}${'♡'.repeat(5 - Math.ceil(ns.intimacy / 2))}</p></div></div>
      <div class="say">${esc(L(n.lines[r.line]))}</div>
      <div class="actions"><button class="pill" data-act="feed:${id}" ${have ? '' : 'disabled'}>${esc(t('feed'))} (${esc(L(PLANT_BY_ID[n.wantPlant].name))} ${have})</button>
      <button class="pill primary" data-act="close-modal">${esc(t('ok'))}</button></div>`);
    this.commit();
  }

  /** 상태가 바뀐 뒤: 시각 기록, 저장, 다시 그리기 */
  commit() {
    touch(this.state, this.clock());
    this.autoMoveIn();
    this.onChange();
    this.renderAll();
  }

  sfx(name: string) { playSfx(name, this.state.sound); }

  now(): number { return effectiveNow(this.state, this.clock()); }
  season(): SeasonId { return seasonOf(this.now()); }
  weather(): WeatherId { return weatherFor(this.now(), this.season()); }

  build() {
    this.root.innerHTML = `
      <header class="status" role="banner"></header>
      <main class="stage" aria-label="${esc(t('title'))}">
        <div class="window"><div class="sill"></div></div>
        <div class="bottle-wrap"><svg class="bottle-svg" viewBox="0 0 ${VB_W} ${VB_H}" role="group"></svg></div>
        <div class="bubble-slot"></div>
        <div class="layer-nav">
          <button class="icon-btn" data-act="layer-up" aria-label="${esc(t('layerUp'))}">${ICONS.up}</button>
          <button class="icon-btn" data-act="layer-down" aria-label="${esc(t('layerDown'))}">${ICONS.down}</button>
        </div>
        <div class="layer-name" aria-live="polite"></div>
        <div class="tip" hidden></div>
      </main>
      <section class="tray" hidden></section>
      <nav class="bottom" aria-label="${esc(t('bottomNav'))}"></nav>
      <div class="toast-wrap" role="status" aria-live="polite"></div>
      <div class="modal-slot"></div>
      <div class="coach" hidden aria-hidden="true"><span class="tap-ring"></span><svg class="finger" viewBox="0 0 40 48"><path d="M15 6a4 4 0 0 1 8 0v15l9 2.4a5 5 0 0 1 3.6 5.6L34 40a6 6 0 0 1-6 5H18a6 6 0 0 1-4.7-2.3L5.6 33a3.6 3.6 0 0 1 5.4-4.7L15 32z" fill="#fff" stroke="#c0607e" stroke-width="2.4" stroke-linejoin="round"/></svg></div>`;
    const q = <T extends Element>(s: string) => this.root.querySelector(s) as T;
    this.els = {
      status: q('.status'), stage: q('.stage'), wrap: q('.bottle-wrap'), svg: q('.bottle-svg'), bubble: q('.bubble-slot'),
      tray: q('.tray'), bottom: q('.bottom'), tip: q('.tip'), layerName: q('.layer-name'), toasts: q('.toast-wrap'), modal: q('.modal-slot'),
    };
    this.root.addEventListener('click', (e) => this.onClick(e));
    this.root.addEventListener('keydown', (e) => this.onKey(e));
    this.bindStageGestures();
    this.bindTrayDrag();
    this.els.svg.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter' && e.key !== ' ') return;
      const el = e.target as SVGElement;
      e.preventDefault();
      if (el.dataset.cell) { const [l, i] = el.dataset.cell.split(':'); this.handleCell(l as LayerId, Number(i)); }
      else if (el.dataset.guest) this.onAction('guest', this.els.stage, e);
      else if (el.dataset.neighbor) this.onAction('neighbor:' + el.dataset.neighbor, this.els.stage, e);
    });
  }

  /** 키보드: Esc 닫기, 창 안 Tab 순환, PageUp/PageDown 층 이동, 칸 사이 화살표 이동 */
  onKey(e: KeyboardEvent) {
    const modal = this.els.modal.querySelector('.modal') as HTMLElement | null;
    if (modal) {
      if (e.key === 'Escape') { e.preventDefault(); this.closeModal(); return; }
      if (e.key === 'Tab') {
        const f = [...modal.querySelectorAll<HTMLElement>('button:not([disabled]), textarea, [tabindex="0"]')];
        if (!f.length) return;
        const i = f.indexOf(document.activeElement as HTMLElement);
        if (e.shiftKey && i <= 0) { e.preventDefault(); f[f.length - 1].focus(); }
        else if (!e.shiftKey && i === f.length - 1) { e.preventDefault(); f[0].focus(); }
      }
      return;
    }
    if (e.key === 'PageUp') { e.preventDefault(); this.layerStep(1); return; }
    if (e.key === 'PageDown') { e.preventDefault(); this.layerStep(-1); return; }
    const cellEl = (e.target as Element).closest?.('[data-cell]') as SVGElement | null;
    const dirs: Record<string, [number, number]> = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
    if (cellEl && dirs[e.key]) {
      e.preventDefault();
      const [l, i] = cellEl.dataset.cell!.split(':');
      const idx = Number(i), col = idx % 4, row = Math.floor(idx / 4);
      const [dx, dy] = dirs[e.key];
      let nc = col + dx, nr = row + dy, layer = l as LayerId;
      const li = LAYER_IDS.indexOf(layer);
      // 맨 윗줄에서 위로 = 위층 맨 아랫줄, 맨 아랫줄에서 아래로 = 아래층 맨 윗줄
      if (nr < 0 && li < LAYER_IDS.length - 1 && this.state.layers[LAYER_IDS[li + 1]].open) { layer = LAYER_IDS[li + 1]; nr = 2; }
      else if (nr > 2 && li > 0) { layer = LAYER_IDS[li - 1]; nr = 0; }
      nc = Math.max(0, Math.min(3, nc)); nr = Math.max(0, Math.min(2, nr));
      if (layer !== this.layer) this.setLayer(layer);
      (this.els.svg.querySelector(`[data-cell="${layer}:${nr * 4 + nc}"]`) as SVGElement | null)?.focus();
    }
  }

  /** 접근성 설정 반영 */
  applyA11y() {
    this.root.classList.toggle('big', !!this.state.bigText);
    this.root.classList.toggle('calm', !!this.state.calm);
    if (this.fx) this.fx.calm = !!this.state.calm;
  }

  renderAll() {
    this.applyA11y();
    this.renderStatus();
    this.renderBottle();
    this.renderBottom();
    this.renderTray();
    this.renderBubble();
    this.renderTip();
    this.layout();
  }

  renderStatus() {
    const s = this.state;
    const top = MATERIAL_IDS.filter((m) => s.materials[m] > 0).slice(0, 4);
    const now = this.now();
    const season = this.season();
    const w = this.weather();
    this.els.status.innerHTML = `
      <button class="mats" data-act="inventory" aria-label="${esc(t('inventory'))}">
        ${top.length ? top.map((m) => `<span class="chip">${MATERIALS[m].icon} ${s.materials[m]}</span>`).join('') : `<span class="chip">🫙 ${esc(t('inventory'))}</span>`}
      </button>
      <div class="when"><b>${esc(formatClock(now, s.lang))}</b><br>${esc(L(SEASON_NAME[season]))} · ${WEATHER_ICON[w]} ${esc(L(WEATHER_NAME[w]))}</div>
      <button class="icon-btn" data-act="lid" aria-label="${esc(t('closeLid'))}">${ICONS.lid}</button>
      <button class="icon-btn" data-act="menu" aria-label="${esc(t('menu'))}">${ICONS.menu}</button>`;
  }

  renderBottle() {
    const now = this.now();
    const season = this.season();
    const night = isNight(now);
    const tint = SEASON_TINT[season];
    const win = this.root.querySelector('.window') as HTMLElement;
    win.style.setProperty('--sky1', tint.sky);
    win.style.setProperty('--sky2', tint.sky2);
    win.classList.toggle('night', night);
    win.classList.toggle('rainy', this.state.shop.windowBg === 'rainy');
    win.classList.toggle('snowy', this.state.shop.windowBg === 'snowy');
    // 키보드 초점이 병 안 칸에 있었다면 다시 그린 뒤 같은 칸으로 돌려준다
    const fe = document.activeElement as SVGElement | null;
    const keep = fe && this.els.svg.contains(fe) ? (fe.dataset.cell ? `[data-cell="${fe.dataset.cell}"]` : fe.dataset.neighbor ? `[data-neighbor="${fe.dataset.neighbor}"]` : fe.dataset.guest ? '[data-guest]' : null) : null;
    this.els.svg.innerHTML = bottleSVG(this.state, {
      now, season, weather: this.weather(), night, selectedLayer: this.layer,
      guestId: this.state.guest?.id ?? null,
      highlight: this.mode === 'decor' ? this.selPlaced : null,
    });
    this.els.svg.setAttribute('aria-label', `${t('bottleArea')} · ${L(LAYER_SHORT[this.layer])}`);
    if (keep) (this.els.svg.querySelector(keep) as SVGElement | null)?.focus({ preventScroll: true });
    this.animateGrowth(now);
    this.els.stage.className = `stage mode-${this.mode}${this.els.tip.hidden ? '' : ' has-tip'}`;
    const idx = LAYER_IDS.indexOf(this.layer);
    const ls = layerStatus(this.state, this.layer);
    this.els.layerName.innerHTML = `<span class="ln">${esc(L(LAYER_BY_ID[this.layer].name))}${ls.open ? '' : ` 🔒 <small>${esc(t('lockNeed', { r: ls.needResidents, h: ls.needHarvests }))} (${ls.residents}/${ls.needResidents} · ${ls.harvests}/${ls.needHarvests})</small>`}<span class="layer-dots">${LAYER_IDS.map((_, i) => `<i class="${i === LAYER_IDS.length - 1 - idx ? 'on' : ''}"></i>`).join('')}</span></span>`;
  }

  /** 성장 단계가 오른 식물을 통통 튀게, 다 자라면 반짝 */
  private animateGrowth(now: number) {
    const stages = new Map<string, number>();
    for (const layer of LAYER_IDS) this.state.layers[layer].cells.forEach((c, idx) => {
      if (c.plant) stages.set(`${layer}:${idx}:${c.plant.plantedAt}`, growthStage(c.plant, now));
    });
    const prev = this.prevStages;
    this.prevStages = stages;
    if (!prev || this.els.stage.querySelector('canvas.fog')) return;
    let shown = 0, ripe = false;
    for (const [k, st] of stages) {
      const before = prev.get(k);
      if (before === undefined || st <= before || shown >= 6) continue;
      const cellId = k.split(':').slice(0, 2).join(':');
      const g = this.els.svg.querySelector(`[data-cell="${cellId}"] .plant`);
      const delay = shown * 120;
      this.fx.svgAnim(g, [{ transform: 'scale(.75,1.2)' }, { transform: 'scale(1.15,.9)', offset: 0.5 }, { transform: 'none' }], 600, delay);
      if (st === 3) {
        ripe = true;
        const p = this.fx.centerOf(g);
        if (p) setTimeout(() => { this.fx.burst(p, { colors: ['#fff6b0', '#ffffff', '#ffe08a'], shape: 'star', n: 8, spread: 28 }); this.fx.ring(p, '#fff3b0'); }, delay + 250);
      }
      shown++;
    }
    if (shown) this.sfx(ripe ? 'sparkle' : 'grow');
  }

  /** 칸의 화면 위치 */
  cellPt(layer: LayerId, idx: number) {
    return this.fx.centerOf(this.els.svg.querySelector(`[data-cell="${layer}:${idx}"] .cell-hit`));
  }

  renderBottom() {
    const b = (act: string, icon: string, label: string, pressed?: boolean) =>
      `<button data-act="${act}" ${pressed !== undefined ? `aria-pressed="${pressed}"` : ''}>${icon}<span>${esc(label)}</span></button>`;
    this.els.bottom.innerHTML =
      b('mode-water', ICONS.water, t('btnWater'), this.mode === 'water') +
      b('mode-plant', ICONS.plant, t('btnPlant'), this.mode === 'plant') +
      b('mode-decor', ICONS.decor, t('btnDecor'), this.mode === 'decor') +
      b('dex', ICONS.dex, t('btnDex')) +
      b('photo', ICONS.photo, t('btnPhoto'));
  }

  renderTray() {
    const tray = this.els.tray;
    tray.hidden = this.mode === 'view';
    if (this.mode === 'water') {
      tray.innerHTML = `<p class="hint">${esc(t('modeWater', { n: this.state.waterCharges, max: 5 }))}</p>`;
    } else if (this.mode === 'plant') {
      const seeds = PLANTS.filter((p) => (this.state.seeds[p.id] ?? 0) > 0);
      tray.innerHTML = `<p class="hint">${esc(t('modePlant'))}</p>` + (seeds.length
        ? `<div class="row" role="listbox" aria-label="${esc(t('seeds'))}">${seeds.map((p) => `
          <button class="card ${this.selSeed === p.id ? 'sel' : ''}" data-seed="${p.id}" role="option" aria-selected="${this.selSeed === p.id}"
            aria-label="${esc(L(p.name))} ×${this.state.seeds[p.id]} · ${esc(formatDuration(growMs(p.id), this.state.lang))}">
            <span class="n">${this.state.seeds[p.id]}</span>${this.miniPlant(p.id)}${esc(L(p.name))}<div class="cost">⏱ ${esc(formatDuration(growMs(p.id), this.state.lang))}</div></button>`).join('')}</div>`
        : `<p>${esc(t('noSeeds'))}</p>`);
    } else if (this.mode === 'decor') {
      this.renderDecorTray();
    } else {
      tray.innerHTML = '';
    }
  }

  /** phase 5: 꾸미기 트레이 */
  renderDecorTray() {
    const s = this.state;
    let html = `<div class="tabs" role="tablist">
      <button role="tab" data-act="dtab-inv" aria-selected="${this.decorTab === 'inv'}">${esc(t('tabInv'))}</button>
      <button role="tab" data-act="dtab-craft" aria-selected="${this.decorTab === 'craft'}">${esc(t('tabCraft'))}</button></div>`;
    if (this.selPlaced) {
      const it = s.layers[this.selPlaced.layer].cells[this.selPlaced.idx].item;
      if (it) {
        html += `<p class="hint">${esc(L(ITEM_BY_ID[it.id].name))} · ${esc(t('moveHint'))}</p><div class="sel-actions">
          <button class="pill" data-act="rotate-sel">↻ ${esc(t('rotate'))}</button>
          <button class="pill" data-act="store-sel">${esc(t('store'))}</button></div>`;
        this.els.tray.innerHTML = html;
        return;
      }
      this.selPlaced = null;
    }
    if (this.decorTab === 'inv') {
      const owned = Object.entries(s.items).filter(([, n]) => n > 0);
      html += `<p class="hint">${esc(t('modeDecor'))}</p>` + (owned.length ? `<div class="row">${owned.map(([id, n]) => `
        <button class="card ${this.selItem === id ? 'sel' : ''}" data-item="${id}" aria-label="${esc(L(ITEM_BY_ID[id].name))} ×${n}">
          <span class="n">${n}</span>${this.miniItem(id)}${esc(L(ITEM_BY_ID[id].name))}</button>`).join('')}</div>` : `<p>${esc(t('noItems'))}</p>`);
    } else {
      html += `<div class="row">${availableRecipes(s).map((d) => {
        const ok = canCraft(s, d.id);
        const cost = Object.entries(d.cost).map(([k, v]) => `${MATERIALS[k as keyof typeof MATERIALS].icon}${v}`).join(' ');
        return `<button class="card recipe ${ok ? '' : 'dim'}" data-act="craft:${d.id}" aria-label="${esc(L(d.name))} ${esc(t('craft'))} ${cost}">
          ${this.miniItem(d.id)}${esc(L(d.name))}<div class="cost">${cost}</div></button>`;
      }).join('')}</div>`;
    }
    this.els.tray.innerHTML = html;
  }

  miniItem(id: string): string {
    return `<svg viewBox="-22 -40 44 44" aria-hidden="true">${itemArt(ITEM_BY_ID[id], 0, 0, 0, 1.05)}</svg>`;
  }

  miniPlant(id: string): string {
    return `<svg viewBox="-22 -44 44 48" aria-hidden="true">${plantArt(PLANT_BY_ID[id], 3, 0, 0, 1.05)}</svg>`;
  }

  renderBubble() {
    const g = this.state.guest;
    if (!g) { this.els.bubble.innerHTML = ''; return; }
    const n = NEIGHBOR_BY_ID[g.id];
    this.els.bubble.innerHTML = `<button class="bubble" data-act="guest" aria-label="${esc(t('guestHere', { name: L(n.name) }))}">
      <svg viewBox="-20 -40 40 46">${defs(this.season())}${neighborArt(g.id, 0, 0, 1)}</svg><span>${esc(t('guestHere', { name: L(n.name) }))}</span></button>`;
  }

  /** 처음 안내: 안내 글 + 단계 + 건너뛰기, 그리고 지금 누를 곳을 가리키는 손가락 */
  renderTip() {
    const c = this.coachNow();
    const T = this.state.tutorial;
    const show = T > TUT.WIPE && T < TUT.DONE && !this.els.modal.innerHTML && !!c.text;
    this.els.tip.hidden = !show;
    this.els.stage.classList.toggle('has-tip', show);
    if (show) {
      this.els.tip.innerHTML = `<span class="tip-step">${esc(t('tutStep', { n: T, max: TUT_STEPS - 1 }))}</span><span class="tip-text">${esc(t(c.text!))}</span><button class="tip-skip" data-act="tut-skip">${esc(t('tutSkip'))}</button>`;
    }
    this.scheduleCoach();
  }

  coachNow() {
    const acts = this.els.modal.innerHTML ? [...this.els.modal.querySelectorAll<HTMLElement>('[data-act]')].filter((b) => !(b as HTMLButtonElement).disabled).map((b) => b.dataset.act!) : null;
    return coachStep({
      state: this.state, now: this.now(), mode: this.mode, layer: this.layer, selSeed: this.selSeed, selItem: this.selItem,
      decorTab: this.decorTab, fog: !!this.els.stage.querySelector('canvas.fog:not(.gone)'), modalActs: acts,
    });
  }

  private coachRaf = 0;
  /** 화면이 바뀐 뒤(병 이동 애니메이션 포함) 손가락 위치를 다시 잡는다 */
  scheduleCoach() {
    cancelAnimationFrame(this.coachRaf);
    this.coachRaf = requestAnimationFrame(() => this.placeCoach());
    clearTimeout(this.coachLate);
    this.coachLate = window.setTimeout(() => this.placeCoach(), 520);
  }
  private coachLate = 0;

  placeCoach() {
    const el = this.root.querySelector('.coach') as HTMLElement;
    const c = this.coachNow();
    const target = c.sel ? this.root.querySelector(c.sel) : null;
    const p = target ? this.fx.centerOf(target) : null;
    if (!p) { el.hidden = true; el.removeAttribute('data-target'); return; }
    el.hidden = false;
    el.dataset.target = c.sel!;
    el.classList.toggle('rub', !!c.rub);
    // 화면 아래쪽 대상은 손가락을 위에서 내려 가리킨다(화면 밖으로 나가지 않게)
    el.classList.toggle('flip', !c.rub && p.y > this.root.clientHeight - 80);
    el.style.left = p.x + 'px';
    el.style.top = p.y + 'px';
  }

  /** 지금 단계 건너뛰기(게임 상태가 어긋나지 않게 단계별로 처리) */
  skipTutorialStep() {
    const s = this.state;
    if (s.tutorial === TUT.WATER) { this.wakeBangul(); return; }
    if (s.tutorial === TUT.HOME) s.tutorial = TUT.DONE;
    else if (s.tutorial > TUT.WIPE && s.tutorial < TUT.DONE) s.tutorial++;
    this.commit();
  }

  /** 처음 안내 전체 건너뛰기: 손님은 곧바로 찾아온다 */
  skipTutorialAll() {
    const s = this.state;
    if (s.tutorial >= TUT.DONE) return;
    s.tutorial = TUT.DONE;
    if (!s.guest) s.nextGuestAt = 0;
    this.closeModal();
    this.commit();
    this.afterTick();
    this.renderBubble();
    if (this.pendingArrival) setTimeout(() => this.playArrival(), 50);
  }

  guidePage = 0;
  openGuide() {
    const pages = [1, 2, 3, 4, 5, 6] as const;
    const art = [this.miniPlant('clover'), ICONS.water, '<svg viewBox="0 0 40 40" aria-hidden="true"><circle cx="20" cy="20" r="15" fill="#fff" stroke="#a9d8f0" stroke-width="3"/><path d="M20 10v10l7 4" stroke="#7a7f9a" stroke-width="3" fill="none" stroke-linecap="round"/></svg>',
      this.miniPlant('dewbell'), `<svg viewBox="-22 -40 44 46" aria-hidden="true">${defs(this.season())}${neighborArt('bangul', 0, 0, 1)}</svg>`, this.miniItem('pebble_stool')];
    const i = Math.max(0, Math.min(pages.length - 1, this.guidePage));
    const n = pages[i];
    this.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('guide'))}</h2>
      <div class="guide"><div class="guide-art">${art[i]}</div><h3>${n}. ${esc(t(`g${n}t` as StrKey))}</h3><p>${esc(t(`g${n}` as StrKey))}</p>
      <div class="guide-dots" aria-label="${n}/${pages.length}">${pages.map((_, k) => `<i class="${k === i ? 'on' : ''}"></i>`).join('')}</div></div>
      <div class="actions"><button class="pill" data-act="guide-prev" ${i === 0 ? 'disabled' : ''}>${esc(t('prev'))}</button>
      ${i < pages.length - 1 ? `<button class="pill primary" data-act="guide-next">${esc(t('next'))}</button>` : `<button class="pill primary" data-act="close-modal">${esc(t('ok'))}</button>`}</div>`, true);
  }

  /** 창을 열기 전 초점이 있던 곳(닫으면 돌려준다) */
  private modalOpener: HTMLElement | null = null;
  openModal(html: string, center = false) {
    if (!this.els.modal.innerHTML) this.modalOpener = document.activeElement as HTMLElement | null;
    this.els.modal.innerHTML = `<div class="modal-back" data-act="modal-back"><div class="modal ${center ? 'center' : ''}" role="dialog" aria-modal="true" aria-labelledby="modal-title">${html}</div></div>`;
    const h = this.els.modal.querySelector('.modal h2');
    if (h) h.id = 'modal-title';
    this.els.tip.hidden = true;
    (this.els.modal.querySelector('.modal button, .modal [tabindex]') as HTMLElement | null)?.focus();
    this.scheduleCoach();
  }
  closeModal() {
    const had = !!this.els.modal.innerHTML;
    this.els.modal.innerHTML = '';
    if (had && this.modalOpener?.isConnected) this.modalOpener.focus();
    this.modalOpener = null;
    this.renderTip();
    if (this.pendingHomeHint && !this.state.homeHintShown) { this.pendingHomeHint = false; this.openHomeHint(); }
  }

  /** 무대 크기에 맞춰 병 크기와 층 위치를 맞춤 */
  layout() {
    const st = this.els.stage.getBoundingClientRect();
    // 병은 화면 너비에 맞춘다(칸이 손가락보다 작아지지 않게: 360px 화면에서 칸 약 69×44px).
    // 세로로 다 안 들어가면 보고 있는 층이 무대 가운데 오도록 위아래로 옮긴다(쓸기·▲▼로 층 이동).
    const w = Math.max(120, Math.min(st.width - 4, 460));
    this.scale = w / VB_W;
    const h = VB_H * this.scale;
    this.els.svg.setAttribute('width', String(Math.round(w)));
    this.els.svg.setAttribute('height', String(Math.round(h)));
    const box = LAYER_BOX[this.layer];
    // 하늘정원은 병 입구(손님 자리)까지 함께 보이게
    const y0 = (this.layer === 'sky' ? 20 : box.y0 - 30) * this.scale;
    const y1 = (box.y1 + 12) * this.scale;
    // 아래쪽 층 이름·▲▼ 띠(약 62px)를 뺀 공간 가운데에
    const avail = Math.max(80, st.height - 62);
    let off = avail / 2 - (y0 + y1) / 2;
    if (y1 - y0 > avail) off = -y0 + 4; // 무대가 아주 낮으면 위쪽부터
    off = h <= avail ? (avail - h) / 2 : Math.min(0, Math.max(avail - h, off));
    this.offsetY = off;
    this.applyTransform(0);
  }

  private applyTransform(dragY: number) {
    const rot = this.spin * 6;
    this.els.wrap.style.transform = `translate(-50%, ${this.offsetY + dragY}px) perspective(900px) rotateY(${rot}deg)`;
    this.els.svg.classList.toggle('spin-l', this.spin < 0);
    this.els.svg.classList.toggle('spin-r', this.spin > 0);
  }

  setLayer(l: LayerId) {
    this.layer = l;
    this.renderBottle();
    this.layout();
    this.renderTip();
  }
  layerStep(dir: 1 | -1) {
    const i = LAYER_IDS.indexOf(this.layer) + dir;
    if (i >= 0 && i < LAYER_IDS.length) this.setLayer(LAYER_IDS[i]);
  }

  setMode(m: Mode) {
    this.mode = this.mode === m ? 'view' : m;
    this.selPlaced = null;
    this.renderBottom();
    this.renderTray();
    this.renderBottle();
    this.layout();
    this.renderTip();
  }

  onClick(e: Event) {
    const el = (e.target as Element).closest('[data-act]') as HTMLElement | null;
    if (!el) return;
    const act = el.dataset.act!;
    switch (act) {
      case 'mode-water': return this.setMode('water');
      case 'mode-plant': return this.setMode('plant');
      case 'mode-decor': return this.setMode('decor');
      case 'layer-up': return this.layerStep(1);
      case 'layer-down': return this.layerStep(-1);
      case 'close-modal': return this.closeModal();
      case 'tut-skip': return this.skipTutorialStep();
      case 'tut-skip-all': return this.skipTutorialAll();
      case 'guide': this.guidePage = 0; return this.openGuide();
      case 'guide-next': this.guidePage++; return this.openGuide();
      case 'guide-prev': this.guidePage--; return this.openGuide();
      case 'modal-back': if (e.target === el) this.closeModal(); return;
    }
    this.onAction(act, el, e);
  }

  /** 이후 phase에서 늘어나는 버튼 동작 */
  onAction(act: string, el: HTMLElement, e: Event) {
    if (act === 'dtab-inv' || act === 'dtab-craft') { this.decorTab = act === 'dtab-inv' ? 'inv' : 'craft'; this.selPlaced = null; this.renderTray(); this.renderTip(); return; }
    if (act.startsWith('craft:')) {
      const id = act.slice(6);
      const r = craftItem(this.state, id);
      if (!r.ok) { this.toast(t('notEnough')); return; }
      this.sfx('craft');
      this.toast(t('made', { name: L(ITEM_BY_ID[id].name) }));
      this.selItem = id;
      this.decorTab = 'inv';
      this.commit();
      return;
    }
    if (act === 'rotate-sel' && this.selPlaced) return this.doRotate(this.selPlaced.layer, this.selPlaced.idx);
    if (act === 'store-sel' && this.selPlaced) {
      pickUpItem(this.state, this.selPlaced.layer, this.selPlaced.idx);
      this.selPlaced = null;
      this.commit();
      return;
    }
    this.onAction2(act, el, e);
  }
  /** phase 6~9 동작 */
  onAction2(act: string, _el: HTMLElement, _e: Event) {
    if (act === 'guest') return this.openGuest();
    if (act.startsWith('neighbor:')) return this.openResident(act.slice(9));
    if (act === 'give') {
      if (giveToGuest(this.state).ok) {
        this.sfx('give');
        advanceTutorial(this.state, TUT.GIVE);
        this.commit();
        if (this.state.guest) this.checkHome(); else this.closeModal();
      }
      return;
    }
    if (act === 'check-home') return this.checkHome();
    if (act.startsWith('feed:')) {
      const id = act.slice(5);
      const r = feedResident(this.state, id);
      if (!r.ok && r.reason === 'max') { this.toast(t('maxIntimacy')); return; }
      if (r.ok) {
        this.sfx('give');
        if (r.gift) this.toast(t('giftFromNeighbor', { name: L(NEIGHBOR_BY_ID[id].name), plant: L(PLANT_BY_ID[r.gift].name) }));
        else this.toast(t('chatIntimacy'));
        this.closeModal();
        this.commit();
      }
      return;
    }
    this.onAction3(act);
  }
  /** phase 7~9 동작 */
  onAction3(act: string) {
    if (act === 'dex') { this.dexSel = null; return this.openDex(); }
    if (act === 'dex-nb' || act === 'dex-pl') { this.dexTab = act === 'dex-nb' ? 'nb' : 'pl'; this.dexSel = null; return this.openDex(); }
    if (act.startsWith('dexsel:')) { this.dexSel = act.slice(7); return this.openDex(); }
    this.onAction4(act);
  }
  /** phase 8~9 동작 */
  onAction4(act: string) {
    const s = this.state;
    switch (act) {
      case 'menu': return this.openMenu();
      case 'inventory': return this.openInventory();
      case 'lid': return this.openLid();
      case 'home-hint': return this.openHomeHint();
      case 'key-export': return this.openKeyExport();
      case 'key-import': return this.openKeyImport();
      case 'install': this.installEvt?.prompt?.(); this.installEvt = null; return;
      case 'lang': s.lang = s.lang === 'ko' ? 'en' : 'ko'; setLang(s.lang); document.documentElement.lang = s.lang; this.commit(); return this.openMenu();
      case 'sound': s.sound = !s.sound; this.commit(); return this.openMenu();
      case 'big-text': s.bigText = !s.bigText; this.commit(); this.openMenu(); (this.root.querySelector('[data-act=big-text]') as HTMLElement | null)?.focus(); return;
      case 'calm': s.calm = !s.calm; this.commit(); this.openMenu(); (this.root.querySelector('[data-act=calm]') as HTMLElement | null)?.focus(); return;
      case 'key-copy': {
        const ta = this.root.querySelector('#key-out') as HTMLTextAreaElement;
        ta.select();
        const done = () => this.toast(t('copied'));
        if (navigator.clipboard) navigator.clipboard.writeText(ta.value).then(done, () => { document.execCommand('copy'); done(); });
        else { document.execCommand('copy'); done(); }
        return;
      }
      case 'key-apply': {
        const val = (this.root.querySelector('#key-in') as HTMLTextAreaElement).value;
        const ns = importKey(val, this.clock());
        if (!ns) { this.toast(t('importBad')); return; }
        this.state = ns;
        setLang(ns.lang);
        document.documentElement.lang = ns.lang;
        this.selSeed = null; this.selItem = null; this.selPlaced = null; this.mode = 'view'; this.layer = 'soil';
        this.closeModal();
        this.commit();
        this.toast(t('importOk'));
        return;
      }
    }
    this.onAction5(act);
  }
  /** phase 9 동작 */
  onAction5(act: string) {
    const s = this.state;
    if (act === 'photo') { void this.openPhoto(); return; }
    if (act === 'photo-save') return this.savePhoto();
    if (act === 'photo-share') { void this.sharePhoto(); return; }
    if (act === 'frame') { const f = framesFor(s); this.photoFrame = f[(f.indexOf(this.photoFrame) + 1) % f.length]; void this.openPhoto(); return; }
    if (act === 'shop') return this.openShop();
    if (act.startsWith('buy:')) { void this.buy(act.slice(4)); return; }
    if (act === 'mock-yes' || act === 'mock-no') { const r = this.pendingConfirm; this.pendingConfirm = null; r?.(act === 'mock-yes'); return; }
    if (act.startsWith('use:')) {
      const id = act.slice(4);
      if (id === 'classic') s.shop.bottle = 'classic';
      else if (id === 'sunny') s.shop.windowBg = 'sunny';
      else if (id === 'bottle_gourd') s.shop.bottle = 'gourd';
      else if (id === 'bottle_lamp') s.shop.bottle = 'lamp';
      else if (id === 'window_rainy') s.shop.windowBg = 'rainy';
      else if (id === 'window_snowy') s.shop.windowBg = 'snowy';
      this.commit();
      return this.openShop();
    }
    if (act === 'ad-seedbag') { void this.adSeedBag(); return; }
    if (act === 'ad-water' && FEATURE_FLAGS.rewardedFastGrow) {
      void this.ads.showRewarded('water_plus').then((r) => { if (r.rewarded) { s.waterCharges++; this.toast(t('waterPlus')); this.commit(); } });
      return;
    }
    if (act === 'seed-share') return this.openSeedShare();
    if (act.startsWith('share-seed:')) {
      const r = createSeedGift(s, act.slice(11));
      if (!r.ok) return;
      this.commit();
      return this.openSeedShare(seedLink(location.href, r.code));
    }
    if (act === 'link-share') {
      const v = (this.root.querySelector('#key-out') as HTMLTextAreaElement).value;
      navigator.share?.({ title: t('title'), url: v }).catch(() => {});
    }
  }

  checkHome() {
    const r = tryMoveIn(this.state, this.clock());
    if (!r.ok) return;
    if (r.movedIn) { this.closeModal(); this.commit(); this.celebrateMoveIn(r.id); return; }
    this.sfx('hint');
    if (r.seedGift) this.toast(t('guestSeed', { plant: L(PLANT_BY_ID[r.seedGift].name) }));
    this.commit();
    this.openGuest(r.hint);
  }

  /** 칸 탭: 모드별 동작 */
  handleCell(layer: LayerId, idx: number) {
    const s = this.state;
    if (!s.layers[layer].open) { const ls = layerStatus(s, layer); this.toast(t('lockNeed', { r: ls.needResidents, h: ls.needHarvests })); return; }
    const cell = s.layers[layer].cells[idx];
    const now = this.clock();
    const p = cell.plant;
    if (cell.item && this.isDoubleTap(`${layer}:${idx}`)) { this.doRotate(layer, idx); return; }
    if (this.mode === 'water' && s.tutorial === TUT.WATER && layer === 'soil') {
      this.wakeBangul();
      return;
    }
    if (p && isRipe(p, this.now()) && this.mode !== 'decor') return this.doHarvest(layer, idx);
    if (this.mode === 'water') {
      if (!p) return;
      const r = waterPlant(s, layer, idx, now);
      if (r.ok) {
        this.sfx('water');
        const pt = this.cellPt(layer, idx);
        if (pt) this.fx.drops(pt);
        this.toast(t('watered'));
        this.commit();
      }
      else this.toast(t(r.reason === 'noWater' ? 'noWater' : r.reason === 'already' ? 'alreadyWatered' : 'ripeNoWater'));
      return;
    }
    if (this.mode === 'plant') {
      if (p || cell.item) { if (p) this.toastGrowing(layer, idx); else this.toast(t('occupied')); return; }
      if (this.selSeed) this.doPlant(layer, idx, this.selSeed);
      return;
    }
    if (this.mode === 'decor') return this.decorTapCell(layer, idx);
    if (p) return this.toastGrowing(layer, idx);
    if (s.tutorial === TUT.WATER) this.toast(t('waterFirst'));
  }

  /** phase 5 */
  decorTapCell(layer: LayerId, idx: number) {
    const cell = this.state.layers[layer].cells[idx];
    if (cell.item) {
      this.selPlaced = { layer, idx };
      this.selItem = null;
      this.renderTray();
      this.renderBottle();
      return;
    }
    if (this.selPlaced) {
      const r = moveItem(this.state, this.selPlaced, { layer, idx });
      if (!r.ok) { this.toast(t('occupied')); return; }
      this.selPlaced = { layer, idx };
      this.sfx('place');
      this.commit();
      return;
    }
    if (this.selItem) this.doPlace(this.selItem, layer, idx);
    else if (cell.plant) this.toastGrowing(layer, idx);
  }

  doPlace(itemId: string, layer: LayerId, idx: number) {
    const r = placeItem(this.state, itemId, layer, idx);
    if (!r.ok) { this.toast(t(r.reason === 'occupied' ? 'occupied' : 'layerLockedToast')); return; }
    if ((this.state.items[itemId] ?? 0) <= 0) this.selItem = null;
    this.sfx('place');
    this.toast(t('placed'));
    this.commit();
  }

  doRotate(layer: LayerId, idx: number) {
    if (rotateItem(this.state, layer, idx).ok) { this.sfx('rotate'); this.commit(); }
  }

  /** 두 번 탭 확인(같은 칸을 350ms 안에) */
  isDoubleTap(key: string): boolean {
    const now = performance.now();
    const dbl = this.lastTap.key === key && now - this.lastTap.at < 350;
    this.lastTap = dbl ? { key: '', at: 0 } : { key, at: now };
    return dbl;
  }

  toastGrowing(layer: LayerId, idx: number) {
    const p = this.state.layers[layer].cells[idx].plant!;
    this.toast(t('growing', { name: L(PLANT_BY_ID[p.id].name), t: formatDuration(remainingMs(p, this.now()), this.state.lang) }));
  }

  doPlant(layer: LayerId, idx: number, plantId: string) {
    const r = plantSeed(this.state, layer, idx, plantId, this.clock());
    if (!r.ok) { this.toast(t(r.reason === 'occupied' ? 'occupied' : r.reason === 'noSeed' ? 'noSeeds' : 'layerLockedToast')); return; }
    this.sfx('plant');
    this.toast(t('planted', { name: L(PLANT_BY_ID[plantId].name), t: formatDuration(growMs(plantId), this.state.lang) }));
    if ((this.state.seeds[plantId] ?? 0) <= 0) this.selSeed = null;
    this.commit();
    const g = this.els.svg.querySelector(`[data-cell="${layer}:${idx}"] .plant`);
    this.fx.svgAnim(g, [{ transform: 'translateY(-14px) scale(.3)', opacity: 0 }, { transform: 'scale(1.25,.8)', opacity: 1, offset: 0.55 }, { transform: 'none' }], 560);
    const pt = this.cellPt(layer, idx);
    if (pt) this.fx.burst({ x: pt.x, y: pt.y + 14 }, { colors: ['#b98a5e', '#d9b48f', '#8a6a4e'], n: 7, spread: 22, size: 5, up: 14 });
  }

  doHarvest(layer: LayerId, idx: number) {
    const pt = this.cellPt(layer, idx);
    const plantId = this.state.layers[layer].cells[idx].plant?.id;
    const r = harvestPlant(this.state, layer, idx, this.clock());
    if (!r.ok) return;
    this.sfx('harvest');
    if (pt && plantId) this.harvestFx(pt, plantId, r.gain.materials as Mats);
    const name = L(PLANT_BY_ID[r.gain.plantId].name);
    const mats = Object.entries(r.gain.materials as Mats).map(([k, v]) => `${MATERIALS[k as keyof typeof MATERIALS].icon}+${v}`).join(' ');
    const seedN = Object.values(r.gain.seeds).reduce((a, b) => a + b, 0);
    this.toast(`${t('harvested', { name })} ${mats} · 🌱+${seedN}`);
    advanceTutorial(this.state, TUT.HARVEST);
    this.afterHarvest();
    this.commit();
  }
  /** 거두기: 식물이 튀어 오르고, 재료 아이콘이 상태바로·씨앗이 [심기] 버튼으로 날아감 */
  harvestFx(pt: { x: number; y: number }, plantId: string, mats: Mats) {
    this.fx.popUp(pt, this.miniPlant(plantId));
    this.fx.burst(pt, { colors: ['#fff6b0', '#ffffff', PLANT_BY_ID[plantId].color], shape: 'star', n: 6, spread: 24 });
    const target = () => this.fx.centerOf(this.els.status.querySelector('.mats'));
    let i = 0;
    for (const [k, v] of Object.entries(mats) as [keyof typeof MATERIALS, number][]) {
      for (let j = 0; j < Math.min(v, 3); j++, i++) {
        const to = target();
        if (!to) break;
        void this.fx.fly(pt, to, `<b class="fly-ico">${MATERIALS[k].icon}</b>`, 120 + i * 90).then(() => {
          this.fx.bump(this.els.status.querySelector('.mats'));
          if (j === 0) this.sfx('pop');
        });
      }
    }
    const seedTo = this.fx.centerOf(this.els.bottom.querySelector('[data-act=mode-plant]'));
    if (seedTo) void this.fx.fly(pt, seedTo, '<b class="fly-ico">🌱</b>', 200 + i * 90).then(() => this.fx.bump(this.els.bottom.querySelector('[data-act=mode-plant]')));
  }

  /** 층 열기 확인 */
  afterHarvest() {
    for (const id of checkUnlocks(this.state)) {
      this.sfx('unlock');
      this.toast(t('layerOpened', { name: L(LAYER_BY_ID[id].name) }));
      setTimeout(() => this.playUnlock(id), this.fx.enabled ? 900 : 0);
    }
  }

  /** 층 열기 연출: 그 층으로 병을 옮기고, 빛이 쓸고 지나가며 안개가 걷히고, 큰 글자 */
  playUnlock(id: LayerId) {
    if (this.els.modal.innerHTML) { setTimeout(() => this.playUnlock(id), 600); return; }
    this.setLayer(id);
    setTimeout(() => {
      const bg = this.els.svg.querySelector(`[data-layer-bg="${id}"]`);
      if (bg) {
        const a = this.root.getBoundingClientRect(), b = bg.getBoundingClientRect();
        this.fx.sweep({ x: b.left - a.left, y: b.top - a.top, w: b.width, h: b.height });
        this.fx.burst({ x: b.left - a.left + b.width / 2, y: b.top - a.top + b.height / 2 }, { colors: ['#fff6b0', '#d7f5d0', '#ffffff'], shape: 'star', n: 14, spread: 90 });
      }
      this.fx.banner(t('layerOpened', { name: L(LAYER_BY_ID[id].name) }), t('layerOpenedSub'));
    }, 480);
  }

  pendingHomeHint = false;
  installEvt: (Event & { prompt?: () => void }) | null = null;

  openMenu() {
    const s = this.state;
    this.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('settings'))}</h2>
      <div class="list">
        <button class="pill" data-act="lang">${esc(t('language'))}: ${s.lang === 'ko' ? '한국어' : 'English'}</button>
        <button class="pill" data-act="sound" aria-pressed="${s.sound}">${esc(t('sound'))}: ${esc(t(s.sound ? 'on' : 'off'))}</button>
      </div>
      <h3>${esc(t('a11y'))}</h3><div class="list">
        <button class="pill" data-act="big-text" aria-pressed="${s.bigText}">${esc(t('bigText'))}: ${esc(t(s.bigText ? 'on' : 'off'))}</button>
        <button class="pill" data-act="calm" aria-pressed="${s.calm}">${esc(t('calm'))}: ${esc(t(s.calm ? 'on' : 'off'))}</button>
      </div>
      <h3>${esc(t('guideHelp'))}</h3><div class="list"><button class="pill" data-act="guide">${esc(t('guide'))}</button>${s.tutorial < TUT.DONE ? `<button class="pill" data-act="tut-skip-all">${esc(t('tutSkipAll'))}</button>` : ''}</div>
      <h3>${esc(t('bottleKey'))}</h3><p>${esc(t('bottleKeyDesc'))}</p>
      <div class="list"><button class="pill primary" data-act="key-export">${esc(t('bottleKey'))}</button><button class="pill" data-act="key-import">${esc(t('importKey'))}</button></div>
      <h3>${esc(t('homeScreen'))}</h3><div class="list"><button class="pill" data-act="home-hint">${esc(t('homeScreen'))}</button></div>
      <div id="menu-more"></div>
      <p><small>${esc(t('privacy'))}<br>${esc(t('credits'))}</small></p>`);
    this.menuMore();
  }
  menuMore() {
    const el = this.root.querySelector('#menu-more');
    if (!el) return;
    el.innerHTML = `<h3>${esc(t('seedShare'))}</h3><p>${esc(t('seedShareDesc'))}</p><div class="list"><button class="pill" data-act="seed-share">${esc(t('seedShare'))}</button></div>
      <h3>${esc(t('shop'))}</h3><div class="list"><button class="pill" data-act="shop">${esc(t('shop'))}</button></div>`;
  }

  // ───────── 수익화(Mock) ─────────
  ads = new MockAdProvider((ms) => this.showAdOverlay(ms));
  shopProvider = new MockPurchaseProvider((id) => this.confirmMockPurchase(id));
  private pendingConfirm: ((ok: boolean) => void) | null = null;

  showAdOverlay(ms: number): Promise<void> {
    this.openModal(`<h2>${esc(t('adPlaying'))}</h2><p><span class="badge">Mock</span></p><p>⏳</p>`, true);
    return new Promise((r) => setTimeout(() => { this.closeModal(); r(); }, ms));
  }

  confirmMockPurchase(id: string): Promise<boolean> {
    const p = CATALOG.find((x) => x.id === id)!;
    this.openModal(`<h2>${esc(L(p.name))}</h2><p><span class="badge">${esc(t('sampleData'))}</span></p>
      <p>${esc(t('confirmBuy', { name: L(p.name), price: p.priceKrw.toLocaleString('ko-KR') }))}</p><p>${esc(t('mockPurchase'))}</p>
      <div class="actions"><button class="pill" data-act="mock-no">${esc(t('close'))}</button><button class="pill primary" data-act="mock-yes">${esc(t('buy'))}</button></div>`, true);
    return new Promise((r) => { this.pendingConfirm = r; });
  }

  openShop() {
    const s = this.state;
    const today = dayKey(this.now());
    const usable: Record<string, () => boolean> = {
      bottle_gourd: () => s.shop.bottle === 'gourd', bottle_lamp: () => s.shop.bottle === 'lamp',
      window_rainy: () => s.shop.windowBg === 'rainy', window_snowy: () => s.shop.windowBg === 'snowy',
    };
    const rows = CATALOG.map((p) => {
      const owned = s.shop.owned.includes(p.id);
      let btn = `<button class="pill primary" data-act="buy:${p.id}">${esc(t('buy'))}</button>`;
      if (owned) btn = usable[p.id] ? `<button class="pill" data-act="use:${p.id}">${esc(t(usable[p.id]() ? 'inUse' : 'use'))}</button>` : `<span class="badge">${esc(t('owned'))}</span>`;
      return `<div class="shop-item"><div>${esc(L(p.name))}<small>${esc(L(p.desc))} · ${p.priceKrw.toLocaleString('ko-KR')}원</small></div>${btn}</div>`;
    }).join('');
    const bagUsed = s.shop.lastSeedBagDay >= today;
    const ads = FEATURE_FLAGS.rewardedSeedBag ? `<div class="shop-item"><div>🎁 ${esc(t('seedBag'))}<small>${esc(t('watchAd'))}</small></div>
      <button class="pill" data-act="ad-seedbag" ${bagUsed ? 'disabled' : ''}>${esc(bagUsed ? t('adToday') : t('watchAd'))}</button></div>` : '';
    const fast = FEATURE_FLAGS.rewardedFastGrow ? `<div class="shop-item"><div>💧 ${esc(t('fastGrow'))}</div><button class="pill" data-act="ad-water">${esc(t('watchAd'))}</button></div>` : '';
    this.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('shop'))}</h2>
      <p><span class="badge">${esc(t('sampleData'))}</span></p><p><small>${esc(t('shopNote'))}</small></p>${ads}${fast}${rows}
      <div class="actions"><button class="pill" data-act="use:classic">${esc(t('classicBottle'))}</button><button class="pill" data-act="use:sunny">${esc(t('sunnyWindow'))}</button></div>`);
  }

  async buy(id: string) {
    const r = await this.shopProvider.purchase(id);
    if (!r.ok) { this.openShop(); return; }
    const s = this.state;
    if (!s.shop.owned.includes(id)) s.shop.owned.push(id);
    if (id === 'supporter' && !s.shop.owned.includes('remove_ads')) s.shop.owned.push('remove_ads');
    if (id === 'bottle_gourd') s.shop.bottle = 'gourd';
    if (id === 'bottle_lamp') s.shop.bottle = 'lamp';
    if (id === 'window_rainy') s.shop.windowBg = 'rainy';
    if (id === 'window_snowy') s.shop.windowBg = 'snowy';
    this.sfx('coin');
    this.commit();
    this.openShop();
  }

  async adSeedBag() {
    const today = dayKey(this.now());
    if (this.state.shop.lastSeedBagDay >= today) return;
    const r = await this.ads.showRewarded('seed_bag');
    if (!r.rewarded) return;
    const id = pick(this.state, seasonSeedPool(this.season()));
    addCount(this.state.seeds, id, 1);
    this.state.shop.lastSeedBagDay = today;
    this.commit();
    this.toast(t('seedBagGot', { plant: L(PLANT_BY_ID[id].name) }));
    this.openShop();
  }

  // ───────── 씨앗 나눔 ─────────
  openSeedShare(link?: string) {
    const s = this.state;
    if (link) {
      this.openModal(`<h2>${esc(t('linkReady'))}</h2><p>${esc(t('seedShareDesc'))}</p><textarea readonly id="key-out">${esc(link)}</textarea>
        <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button>
        ${'share' in navigator ? `<button class="pill" data-act="link-share">${esc(t('share'))}</button>` : ''}
        <button class="pill primary" data-act="key-copy">${esc(t('copy'))}</button></div>`, true);
      return;
    }
    const seeds = PLANTS.filter((p) => (s.seeds[p.id] ?? 0) > 0);
    this.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('seedShare'))}</h2><p>${esc(t('pickSeedToShare'))}</p>
      ${seeds.length ? `<div class="dex-grid">${seeds.map((p) => `<button class="dex-card" data-act="share-seed:${p.id}">${this.miniPlant(p.id)}<br>${esc(L(p.name))} ×${s.seeds[p.id]}</button>`).join('')}</div>` : `<p>${esc(t('noSeeds'))}</p>`}`);
  }

  /** URL ?seed=코드 로 들어왔을 때 */
  claimSeed(code: string) {
    const r = claimSeedGift(this.state, code);
    if (r.ok) { this.sfx('chime'); this.toast(t('seedReceived', { plant: L(PLANT_BY_ID[r.plantId].name) })); this.commit(); }
    else this.toast(t(r.reason === 'used' ? 'seedUsed' : 'seedBad'));
  }

  // ───────── 병 사진 ─────────
  photoFrame: FrameId = 'plain';
  photoBlob: Blob | null = null;
  private photoUrl = '';

  async openPhoto() {
    this.openModal(`<h2>${esc(t('photoTitle'))}</h2><p>${esc(t('photoMaking'))}</p>`);
    const day = Math.floor((this.now() - this.state.createdAt) / 86400_000) + 1;
    const now = this.now();
    try {
      this.photoBlob = await renderPhoto(this.state, { now, season: this.season(), weather: this.weather(), night: isNight(now), guestId: null }, this.photoFrame,
        t('photoLabel', { n: day }), `StarRoad · ${t('title')}${this.state.shop.owned.includes('supporter') ? ' ✦' : ''}`);
    } catch {
      this.closeModal();
      return;
    }
    this.sfx('shutter');
    this.state.stats.photos++;
    this.onChange();
    if (this.photoUrl) URL.revokeObjectURL(this.photoUrl);
    const url = (this.photoUrl = URL.createObjectURL(this.photoBlob));
    const frames = framesFor(this.state);
    this.openModal(`<h2>${esc(t('photoTitle'))}</h2><img class="photo-preview" alt="${esc(t('photoTitle'))}" src="${url}">
      <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button>
      ${frames.length > 1 ? `<button class="pill" data-act="frame">${esc(t('frameName', { f: this.photoFrame }))}</button>` : ''}
      <button class="pill" data-act="photo-save">${esc(t('save'))}</button>
      ${'share' in navigator ? `<button class="pill primary" data-act="photo-share">${esc(t('share'))}</button>` : ''}</div>`);
  }

  savePhoto() {
    if (!this.photoBlob) return;
    const a = document.createElement('a');
    const href = URL.createObjectURL(this.photoBlob);
    a.href = href;
    a.download = 'glass-bottle-village.png';
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(href), 10_000);
    this.toast(t('photoSaved'));
  }

  async sharePhoto() {
    if (!this.photoBlob) return;
    const file = new File([this.photoBlob], 'glass-bottle-village.png', { type: 'image/png' });
    const data = { files: [file], title: t('title') };
    try {
      if (navigator.canShare?.(data)) await navigator.share(data);
      else this.savePhoto();
    } catch { /* 사용자가 취소 */ }
  }

  openHomeHint() {
    this.state.homeHintShown = true;
    this.onChange();
    this.openModal(`<h2>${esc(t('homeScreen'))}</h2><p>${esc(t('homeScreenDesc'))}</p>
      <div class="actions">${this.installEvt ? `<button class="pill" data-act="install">${esc(t('install'))}</button>` : ''}
      <button class="pill" data-act="key-export">${esc(t('bottleKey'))}</button>
      <button class="pill primary" data-act="close-modal">${esc(t('ok'))}</button></div>`, true);
  }

  openKeyExport() {
    const key = exportKey(this.state);
    this.openModal(`<h2>${esc(t('bottleKey'))}</h2><p>${esc(t('bottleKeyDesc'))}</p>
      <textarea readonly aria-label="${esc(t('bottleKey'))}" id="key-out">${esc(key)}</textarea>
      <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button><button class="pill primary" data-act="key-copy">${esc(t('copy'))}</button></div>`, true);
  }

  openKeyImport() {
    this.openModal(`<h2>${esc(t('importKey'))}</h2><p>${esc(t('importConfirm'))}</p>
      <textarea id="key-in" aria-label="${esc(t('importKey'))}" placeholder="${esc(t('importPlaceholder'))}"></textarea>
      <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button><button class="pill primary" data-act="key-apply">${esc(t('importKey'))}</button></div>`, true);
  }

  openInventory() {
    const s = this.state;
    const mats = MATERIAL_IDS.map((m) => `<span class="chip">${MATERIALS[m].icon} ${esc(L(MATERIALS[m].name))} ${s.materials[m]}</span>`).join('');
    const seeds = Object.entries(s.seeds).map(([id, n]) => `<span class="chip">🌱 ${esc(L(PLANT_BY_ID[id].name))} ${n}</span>`).join('') || '—';
    const prod = Object.entries(s.produce).map(([id, n]) => `<span class="chip">🧺 ${esc(L(PLANT_BY_ID[id].name))} ${n}</span>`).join('') || '—';
    const items = Object.entries(s.items).map(([id, n]) => `<span class="chip">🪑 ${esc(L(ITEM_BY_ID[id].name))} ${n}</span>`).join('') || '—';
    this.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('inventory'))}</h2>
      <h3>${esc(t('materials'))}</h3><div class="list">${mats}</div>
      <h3>${esc(t('seeds'))}</h3><div class="list">${seeds}</div>
      <h3>${esc(t('produce'))}</h3><div class="list">${prod}</div>
      <h3>${esc(t('tabInv'))}</h3><div class="list">${items}</div>`);
  }

  /** 하루 마무리: 뚜껑 닫기 + 다음 수확 시각 + 자동 저장 */
  openLid() {
    this.commit();
    const nh = nextHarvestAt(this.state, this.clock());
    const lang = this.state.lang;
    const rc = ripeCount(this.state, this.clock());
    const next = (nh ? t('nextHarvest', { clock: formatClock(nh, lang), t: formatDuration(nh - this.now(), lang) }) : t('noNextHarvest')) + (rc ? ' ' + t('ripeWaiting', { n: rc }) : '');
    this.sfx('lid');
    this.openModal(`<div class="lid"><svg viewBox="0 0 120 160" aria-hidden="true"><path d="M36 50v14c0 10-26 12-26 34v40q0 12 12 12h76q12 0 12-12V98c0-22-26-24-26-34V50z" fill="#e3f1fb" stroke="#c9dfe8" stroke-width="3"/>
      <path d="M12 120c20-8 40 4 54-2s30-6 44 0v20q0 12-12 12H22q-10 0-10-12z" fill="#d9b48f"/><rect x="38" y="30" width="44" height="22" rx="6" fill="#d9b089"/><path d="M28 80c-2 20-2 40 0 56" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity=".8"/></svg>
      <h2>${esc(t('lidClosed'))}</h2><p>${esc(next)}</p><p><small>✓ ${esc(t('saved'))}</small></p>
      <div class="actions" style="justify-content:center"><button class="pill primary" data-act="close-modal">${esc(t('reopen'))}</button></div></div>`, true);
  }

  dexTab: 'nb' | 'pl' = 'nb';
  dexSel: string | null = null;

  openDex() {
    const s = this.state;
    const tabs = `<div class="tabs" role="tablist"><button role="tab" data-act="dex-nb" aria-selected="${this.dexTab === 'nb'}">${esc(t('dexNeighbors'))} ${NEIGHBORS.filter((n) => s.neighbors[n.id].status === 'resident').length}/${NEIGHBORS.length}</button>
      <button role="tab" data-act="dex-pl" aria-selected="${this.dexTab === 'pl'}">${esc(t('dexPlants'))} ${PLANTS.filter((p) => s.plantDex[p.id]?.harvested).length}/${PLANTS.length}</button></div>`;
    const d = defs(this.season());
    let grid = '', detail = '';
    if (this.dexTab === 'nb') {
      grid = NEIGHBORS.map((n) => {
        const st = s.neighbors[n.id].status;
        return `<button class="dex-card ${st === 'unknown' ? 'unk' : ''}" data-act="dexsel:${n.id}" aria-label="${esc(st === 'unknown' ? t('notMet') : L(n.name))}">
          <svg viewBox="-22 -40 44 46" aria-hidden="true">${d}${neighborArt(n.id, 0, 0, 1)}</svg><br>${esc(st === 'unknown' ? '???' : L(n.name))}<br><small>${esc(st === 'resident' ? t('resident') : st === 'met' ? t('met') : t('notMet'))}</small></button>`;
      }).join('');
      const sel = this.dexSel && NEIGHBOR_BY_ID[this.dexSel];
      if (sel && s.neighbors[sel.id].status !== 'unknown') {
        const ns = s.neighbors[sel.id];
        const row = (k: HintKey, label: string) => `<span>${esc(label)}</span><span>${ns.hints.includes(k) ? esc(this.hintText(sel.id, k)) : esc(t('unknownTaste'))}</span>`;
        detail = `<div class="dex-detail"><b>${esc(L(sel.name))}</b><p>${esc(L(sel.desc))}</p>
          <p>${esc(t('guestWants', { plant: L(PLANT_BY_ID[sel.wantPlant].name) }))}</p>
          <div class="taste">${row('layer', t('hintLayer'))}${row('plant', t('hintPlant'))}${row('decor', t('hintDecor'))}</div>
          ${ns.status === 'resident' ? `<p>${esc(t('intimacy'))} <span class="hearts">${'♥'.repeat(Math.ceil(ns.intimacy / 2))}${'♡'.repeat(5 - Math.ceil(ns.intimacy / 2))}</span></p>` : ''}</div>`;
      }
    } else {
      grid = PLANTS.map((p) => {
        const known = !!s.plantDex[p.id]?.harvested || !!s.plantDex[p.id]?.planted;
        return `<button class="dex-card ${known ? '' : 'unk'}" data-act="dexsel:${p.id}" aria-label="${esc(known ? L(p.name) : t('undiscovered'))}">
          <svg viewBox="-22 -44 44 48" aria-hidden="true">${plantArt(p, 3, 0, 0, 1.05)}</svg><br>${esc(known ? L(p.name) : '???')}${p.seasons.length ? `<br><small>${esc(L(SEASON_NAME[p.seasons[0]]))}</small>` : ''}</button>`;
      }).join('');
      const p = this.dexSel ? PLANT_BY_ID[this.dexSel] : null;
      if (p) {
        const known = !!s.plantDex[p.id]?.planted;
        detail = `<div class="dex-detail"><b>${esc(known ? L(p.name) : '???')}</b>${known ? `<p>${esc(L(p.desc))}</p>` : `<p>${esc(t('undiscovered'))}</p>`}
          <p>${esc(t('grow'))}: ${esc(formatDuration(growMs(p.id), s.lang))}${p.seasons.length ? ` · ${esc(t('seasonOnly', { s: L(SEASON_NAME[p.seasons[0]]) }))}` : ''}</p>
          <p>${Object.entries(p.yields).map(([k, v]) => `${MATERIALS[k as keyof typeof MATERIALS].icon}${v}`).join(' ')} · ${esc(t('harvestedN', { n: s.plantDex[p.id]?.harvested ?? 0 }))}</p></div>`;
      }
    }
    this.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('btnDex'))}</h2>${tabs}${detail}<div class="dex-grid" style="margin-top:10px">${grid}</div>`);
  }

  wakeBangul() {
    const s = this.state;
    s.neighbors.bangul.status = 'met';
    s.guest = { id: 'bangul', arrivedAt: this.now(), gifted: false };
    advanceTutorial(s, TUT.WATER);
    const pt = this.cellPt('soil', 0);
    if (pt) this.fx.drops(pt);
    this.sfx('water');
    this.toast(t('bangulWake'));
    this.setMode('view');
    this.setLayer('sky');
    this.commit();
    this.pendingArrival = 'bangul';
    setTimeout(() => this.playArrival(), this.fx.enabled ? 500 : 0);
  }

  /** 위아래 쓸기 = 층 이동, 좌우 쓸기 = 병 돌려 보기(연출), 탭 = 칸 */
  bindStageGestures() {
    const stage = this.els.stage;
    let sx = 0, sy = 0, active = false, axis: '' | 'x' | 'y' = '', id = -1;
    stage.addEventListener('pointerdown', (e) => {
      if ((e.target as Element).closest('button, .fog')) return;
      // 두 손가락(확대·실수 터치)이면 쓸기·탭을 모두 취소
      if (active && e.pointerId !== id) { active = false; axis = 'x'; this.spin = 0; this.els.wrap.classList.remove('dragging'); this.applyTransform(0); return; }
      if (this.mode === 'decor') {
        const hit = this.hitTest(e.clientX, e.clientY);
        if (hit?.kind === 'cell') {
          const it = this.state.layers[hit.layer].cells[hit.idx].item;
          if (it) {
            this.beginDrag('placed', it.id, e, this.miniItem(it.id), { layer: hit.layer, idx: hit.idx });
            return;
          }
        }
      }
      active = true; axis = ''; sx = e.clientX; sy = e.clientY; id = e.pointerId;
    });
    stage.addEventListener('pointermove', (e) => {
      if (!active || e.pointerId !== id) return;
      const dx = e.clientX - sx, dy = e.clientY - sy;
      if (!axis && Math.hypot(dx, dy) > 12) axis = Math.abs(dy) > Math.abs(dx) ? 'y' : 'x';
      if (axis === 'y') { this.els.wrap.classList.add('dragging'); this.applyTransform(dy * 0.5); }
      if (axis === 'x') { this.spin = Math.max(-3, Math.min(3, dx / 40)); this.els.wrap.classList.add('dragging'); this.applyTransform(0); }
    });
    const end = (e: PointerEvent) => {
      if (!active || e.pointerId !== id) return;
      active = false;
      this.els.wrap.classList.remove('dragging');
      const dx = e.clientX - sx, dy = e.clientY - sy;
      if (axis === 'y' && Math.abs(dy) > 40) {
        // 손가락을 아래로 끌면 위층이 내려온다
        this.layerStep(dy > 0 ? 1 : -1);
        this.layout();
      } else if (axis === 'x') {
        this.spin = 0;
        this.applyTransform(0);
      } else if (!axis) {
        this.onStageTap(e);
      } else {
        this.applyTransform(0);
      }
      void dx;
    };
    stage.addEventListener('pointerup', end);
    stage.addEventListener('pointercancel', (e) => { end(e); this.spin = 0; this.applyTransform(0); });
  }

  onStageTap(e: PointerEvent) {
    const hit = this.hitTest(e.clientX, e.clientY);
    if (!hit) return;
    if (hit.kind === 'cell') this.handleCell(hit.layer, hit.idx);
    else if (hit.kind === 'guest') this.onAction('guest', this.els.stage, e);
    else if (hit.kind === 'neighbor') this.onAction('neighbor:' + hit.id, this.els.stage, e);
  }

  hitTest(x: number, y: number): { kind: 'cell'; layer: LayerId; idx: number } | { kind: 'guest' } | { kind: 'neighbor'; id: string } | null {
    const el = document.elementFromPoint(x, y);
    if (!el || !this.els.svg.contains(el)) return null;
    if (el.closest('[data-guest]')) return { kind: 'guest' };
    const nb = el.closest('[data-neighbor]') as SVGElement | null;
    if (nb && this.mode === 'view') return { kind: 'neighbor', id: nb.dataset.neighbor! };
    const c = el.closest('[data-cell]') as SVGElement | null;
    if (!c) return null;
    const [layer, idx] = c.dataset.cell!.split(':');
    return { kind: 'cell', layer: layer as LayerId, idx: Number(idx) };
  }

  /** 트레이 카드 끌어다 놓기(씨앗·가구). 조금만 움직이면 '고르기'로 처리 */
  bindTrayDrag() {
    const tray = this.els.tray;
    tray.addEventListener('pointerdown', (e) => {
      const card = (e.target as Element).closest('[data-seed],[data-item]') as HTMLElement | null;
      if (!card) return;
      const kind = card.dataset.seed ? 'seed' : 'item';
      const id = (card.dataset.seed || card.dataset.item)!;
      this.beginDrag(kind, id, e, card.querySelector('svg')?.outerHTML ?? '');
    });
  }

  beginDrag(kind: 'seed' | 'item' | 'placed', id: string, e: PointerEvent, art: string, from?: { layer: LayerId; idx: number }) {
    const ghost = document.createElement('div');
    ghost.className = 'ghost';
    ghost.innerHTML = art;
    ghost.style.display = 'none';
    document.body.appendChild(ghost);
    this.drag = { kind, id, from, ghost, sx: e.clientX, sy: e.clientY, moved: false, pid: e.pointerId };
    // 트레이에서 옆으로 미는 것은 '목록 넘기기', 위로 끄는 것만 '끌어다 놓기'(오작동 방지)
    const row = kind === 'placed' ? null : (e.target as Element).closest('.row') as HTMLElement | null;
    const scroll0 = row?.scrollLeft ?? 0;
    let scrolling = false;
    const move = (ev: PointerEvent) => {
      const d = this.drag;
      if (!d || ev.pointerId !== d.pid) return;
      const dx = ev.clientX - d.sx, dy = ev.clientY - d.sy;
      if (scrolling) { ev.preventDefault(); if (row) row.scrollLeft = scroll0 - dx; return; }
      if (!d.moved && Math.hypot(dx, dy) > 10) {
        if (row && Math.abs(dx) > Math.abs(dy) * 1.2) { scrolling = true; return; }
        d.moved = true; d.ghost.style.display = 'block';
      }
      if (!d.moved) return;
      ev.preventDefault();
      d.ghost.style.left = ev.clientX + 'px';
      d.ghost.style.top = ev.clientY + 'px';
      this.els.svg.querySelectorAll('.cell.drop').forEach((c) => c.classList.remove('drop'));
      const hit = this.hitTest(ev.clientX, ev.clientY);
      if (hit?.kind === 'cell') this.els.svg.querySelector(`[data-cell="${hit.layer}:${hit.idx}"]`)?.classList.add('drop');
    };
    const up = (ev: PointerEvent) => {
      const d = this.drag;
      if (!d || ev.pointerId !== d.pid) return;
      window.removeEventListener('pointermove', move);
      window.removeEventListener('pointerup', up);
      window.removeEventListener('pointercancel', up);
      d.ghost.remove();
      this.drag = null;
      if (scrolling) return;
      if (!d.moved) { this.onDragTap(d.kind, d.id, d.from); return; }
      const hit = this.hitTest(ev.clientX, ev.clientY);
      if (hit?.kind === 'cell') this.onDrop(d.kind, d.id, hit.layer, hit.idx, d.from);
      else this.renderBottle();
    };
    window.addEventListener('pointermove', move, { passive: false });
    window.addEventListener('pointerup', up);
    window.addEventListener('pointercancel', up);
  }

  onDragTap(kind: 'seed' | 'item' | 'placed', id: string, _from?: { layer: LayerId; idx: number }) {
    if (kind === 'seed') {
      this.selSeed = this.selSeed === id ? null : id;
      if (this.selSeed) this.toast(t('seedPick', { name: L(PLANT_BY_ID[id].name) }));
      this.renderTray();
      this.renderTip();
    } else if (kind === 'item') {
      this.selItem = this.selItem === id ? null : id;
      this.selPlaced = null;
      this.renderTray();
      this.renderTip();
    } else if (kind === 'placed' && _from) {
      this.handleCell(_from.layer, _from.idx);
    }
  }

  onDrop(kind: 'seed' | 'item' | 'placed', id: string, layer: LayerId, idx: number, _from?: { layer: LayerId; idx: number }) {
    if (kind === 'seed') this.doPlant(layer, idx, id);
    else if (kind === 'item') this.doPlace(id, layer, idx);
    else if (kind === 'placed' && _from) {
      const r = moveItem(this.state, _from, { layer, idx });
      if (!r.ok) { this.toast(t('occupied')); this.renderBottle(); return; }
      this.selPlaced = { layer, idx };
      this.sfx('place');
      this.commit();
    }
  }

  toast(msg: string) {
    // 한 번에 두 개까지만(화면을 가리지 않게), 오래된 것부터 지움
    while (this.els.toasts.children.length >= 2) this.els.toasts.firstElementChild!.remove();
    const d = document.createElement('div');
    d.className = 'toast';
    d.textContent = msg;
    this.els.toasts.appendChild(d);
    setTimeout(() => d.remove(), 2600);
  }
}
