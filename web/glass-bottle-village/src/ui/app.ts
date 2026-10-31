import type { LayerId, SaveState, SeasonId, WeatherId } from '../core/types';
import { bottleSVG, VB_H, VB_W, neighborArt, defs } from './art';
import { ICONS } from './icons';
import { LAYER_IDS, LAYER_BY_ID } from '../data/layers';
import { MATERIALS, MATERIAL_IDS } from '../data/materials';
import { NEIGHBOR_BY_ID } from '../data/neighbors';
import { seasonOf, SEASON_TINT } from '../core/season';
import { weatherFor, isNight, WEATHER_ICON } from '../core/weather';
import { effectiveNow, formatClock } from '../core/time';
import { L, SEASON_NAME, WEATHER_NAME, LAYER_SHORT, setLang, t } from '../i18n';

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
  private offsetY = 0;

  constructor(root: HTMLElement, state: SaveState, clock: () => number = Date.now) {
    this.root = root;
    this.state = state;
    this.clock = clock;
    setLang(state.lang);
    this.build();
    this.renderAll();
    window.addEventListener('resize', () => this.layout());
  }

  now(): number { return effectiveNow(this.state, this.clock()); }
  season(): SeasonId { return seasonOf(this.now()); }
  weather(): WeatherId { return weatherFor(this.now(), this.season()); }

  build() {
    this.root.innerHTML = `
      <header class="status" role="banner"></header>
      <main class="stage" aria-label="${esc(t('title'))}">
        <div class="window"><div class="sill"></div></div>
        <div class="bottle-wrap"><svg class="bottle-svg" viewBox="0 0 ${VB_W} ${VB_H}" role="img"></svg></div>
        <div class="bubble-slot"></div>
        <div class="layer-nav">
          <button class="icon-btn" data-act="layer-up" aria-label="${esc(t('layerUp'))}">${ICONS.up}</button>
          <button class="icon-btn" data-act="layer-down" aria-label="${esc(t('layerDown'))}">${ICONS.down}</button>
        </div>
        <div class="layer-name" aria-live="polite"></div>
        <div class="tip" hidden></div>
      </main>
      <section class="tray" hidden></section>
      <nav class="bottom" aria-label="menu"></nav>
      <div class="toast-wrap" aria-live="polite"></div>
      <div class="modal-slot"></div>`;
    const q = <T extends Element>(s: string) => this.root.querySelector(s) as T;
    this.els = {
      status: q('.status'), stage: q('.stage'), wrap: q('.bottle-wrap'), svg: q('.bottle-svg'), bubble: q('.bubble-slot'),
      tray: q('.tray'), bottom: q('.bottom'), tip: q('.tip'), layerName: q('.layer-name'), toasts: q('.toast-wrap'), modal: q('.modal-slot'),
    };
    this.root.addEventListener('click', (e) => this.onClick(e));
    this.bindStageGestures();
  }

  renderAll() {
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
    this.els.svg.innerHTML = bottleSVG(this.state, {
      now, season, weather: this.weather(), night, selectedLayer: this.layer,
      guestId: this.state.guest?.id ?? null,
    });
    this.els.svg.setAttribute('aria-label', `${t('title')} · ${L(LAYER_SHORT[this.layer])}`);
    this.els.stage.className = `stage mode-${this.mode}`;
    const idx = LAYER_IDS.indexOf(this.layer);
    this.els.layerName.innerHTML = `${esc(L(LAYER_BY_ID[this.layer].name))}${this.state.layers[this.layer].open ? '' : ' 🔒'}<span class="layer-dots">${LAYER_IDS.map((_, i) => `<i class="${i === LAYER_IDS.length - 1 - idx ? 'on' : ''}"></i>`).join('')}</span>`;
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
    this.els.tray.hidden = this.mode === 'view';
  }

  renderBubble() {
    const g = this.state.guest;
    if (!g) { this.els.bubble.innerHTML = ''; return; }
    const n = NEIGHBOR_BY_ID[g.id];
    this.els.bubble.innerHTML = `<button class="bubble" data-act="guest" aria-label="${esc(t('guestHere', { name: L(n.name) }))}">
      <svg viewBox="-20 -40 40 46">${defs(this.season())}${neighborArt(g.id, 0, 0, 1)}</svg><span>${esc(t('guestHere', { name: L(n.name) }))}</span></button>`;
  }

  renderTip() {
    this.els.tip.hidden = true;
  }

  /** 무대 크기에 맞춰 병 크기와 층 위치를 맞춤 */
  layout() {
    const st = this.els.stage.getBoundingClientRect();
    const w = Math.min(st.width - 8, 460, (st.height * 1.25 * VB_W) / VB_H);
    this.scale = w / VB_W;
    const h = VB_H * this.scale;
    this.els.svg.setAttribute('width', String(Math.round(w)));
    this.els.svg.setAttribute('height', String(Math.round(h)));
    // 위층일수록 병 위쪽(마개)이 보이도록, 층 순서에 맞춰 위아래로 옮긴다
    const overflow = Math.max(0, h - st.height + 6);
    const fromTop = LAYER_IDS.length - 1 - LAYER_IDS.indexOf(this.layer);
    let off = -overflow * (fromTop / (LAYER_IDS.length - 1));
    if (overflow === 0) off = (st.height - h) / 2;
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
  }
  layerStep(dir: 1 | -1) {
    const i = LAYER_IDS.indexOf(this.layer) + dir;
    if (i >= 0 && i < LAYER_IDS.length) this.setLayer(LAYER_IDS[i]);
  }

  setMode(m: Mode) {
    this.mode = this.mode === m ? 'view' : m;
    this.renderBottom();
    this.renderTray();
    this.renderBottle();
    this.layout();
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
    }
  }

  /** 위아래 쓸기 = 층 이동, 좌우 쓸기 = 병 돌려 보기(연출), 탭 = 칸 */
  bindStageGestures() {
    const stage = this.els.stage;
    let sx = 0, sy = 0, active = false, axis: '' | 'x' | 'y' = '', id = -1;
    stage.addEventListener('pointerdown', (e) => {
      if ((e.target as Element).closest('button, .fog')) return;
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

  onStageTap(_e: PointerEvent) {
    // phase 4에서 칸 탭 처리
  }

  toast(msg: string) {
    const d = document.createElement('div');
    d.className = 'toast';
    d.textContent = msg;
    this.els.toasts.appendChild(d);
    setTimeout(() => d.remove(), 2600);
  }
}
