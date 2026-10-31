/**
 * 손맛 연출(juice). 화면 위에 겹친 투명 층에 작은 조각을 띄워 Web Animations API로 움직인다.
 * - transform·opacity만 움직여 60fps를 지킨다(레이아웃·페인트 최소화).
 * - 한 번에 띄우는 조각 수를 제한하고, 끝나면 바로 지운다.
 * - prefers-reduced-motion 또는 '움직임 줄이기' 설정이면 조각 연출은 건너뛰고 글·색 변화만 남긴다.
 */
export type Pt = { x: number; y: number };

const MAX_LIVE = 60;

export function prefersReducedMotion(): boolean {
  try { return window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch { return false; }
}

export class Fx {
  readonly layer: HTMLElement;
  /** 앱 설정의 '움직임 줄이기' */
  calm = false;
  /** 저사양 모드: 조각 수를 절반으로 */
  lite = false;
  private live = 0;

  constructor(private root: HTMLElement) {
    this.layer = document.createElement('div');
    this.layer.className = 'fx-layer';
    this.layer.setAttribute('aria-hidden', 'true');
    root.appendChild(this.layer);
  }

  get enabled(): boolean {
    return !this.calm && !prefersReducedMotion() && typeof Element !== 'undefined' && 'animate' in Element.prototype;
  }

  /** 화면 요소의 가운데(앱 기준 좌표) */
  centerOf(el: Element | null, dy = 0): Pt | null {
    if (!el) return null;
    const a = this.root.getBoundingClientRect();
    const b = el.getBoundingClientRect();
    if (!b.width && !b.height) return null;
    return { x: b.left - a.left + b.width / 2, y: b.top - a.top + b.height / 2 + dy };
  }

  private count(n: number): number {
    return Math.max(1, Math.round(this.lite ? n / 2 : n));
  }

  private spawn(html: string, cls: string, p: Pt): HTMLElement | null {
    if (this.live >= MAX_LIVE) return null;
    const el = document.createElement('span');
    el.className = 'fx ' + cls;
    el.innerHTML = html;
    el.style.left = p.x + 'px';
    el.style.top = p.y + 'px';
    this.layer.appendChild(el);
    this.live++;
    return el;
  }

  private play(el: HTMLElement | null, frames: Keyframe[], opts: KeyframeAnimationOptions): Promise<void> {
    if (!el) return Promise.resolve();
    const done = () => { if (el.isConnected) { el.remove(); this.live--; } };
    try {
      const anim = el.animate(frames, { fill: 'forwards', ...opts });
      return anim.finished.then(done, done);
    } catch {
      done();
      return Promise.resolve();
    }
  }

  /** 사방으로 튀는 조각(흙·반짝이·꽃잎) */
  burst(p: Pt, o: { n?: number; colors: string[]; spread?: number; size?: number; shape?: 'dot' | 'star' | 'petal'; up?: number; dur?: number }) {
    if (!this.enabled) return;
    const n = this.count(o.n ?? 8);
    for (let i = 0; i < n; i++) {
      const a = (Math.PI * 2 * i) / n + Math.random() * 0.6;
      const d = (o.spread ?? 26) * (0.6 + Math.random() * 0.6);
      const size = (o.size ?? 6) * (0.7 + Math.random() * 0.6);
      const color = o.colors[i % o.colors.length];
      const html = o.shape === 'star'
        ? `<svg viewBox="-5 -5 10 10" width="${size * 2}" height="${size * 2}"><path d="M0,-5 L1.3,-1.3 5,0 1.3,1.3 0,5 -1.3,1.3 -5,0 -1.3,-1.3Z" fill="${color}"/></svg>`
        : o.shape === 'petal'
          ? `<i style="width:${size}px;height:${size * 1.5}px;background:${color};border-radius:60% 0 60% 0"></i>`
          : `<i style="width:${size}px;height:${size}px;background:${color};border-radius:50%"></i>`;
      const el = this.spawn(html, 'p', p);
      const dx = Math.cos(a) * d, dy = Math.sin(a) * d - (o.up ?? 10);
      void this.play(el, [
        { transform: 'translate(-50%,-50%) scale(.4)', opacity: 1 },
        { transform: `translate(calc(-50% + ${dx * 0.7}px), calc(-50% + ${dy * 0.7}px)) scale(1) rotate(${Math.random() * 180}deg)`, opacity: 1, offset: 0.55 },
        { transform: `translate(calc(-50% + ${dx}px), calc(-50% + ${dy + 8}px)) scale(.6) rotate(${Math.random() * 360}deg)`, opacity: 0 },
      ], { duration: (o.dur ?? 650) * (0.8 + Math.random() * 0.4), easing: 'cubic-bezier(.2,.8,.3,1)' });
    }
  }

  /** 물방울이 위에서 떨어지고 물결이 퍼짐 */
  drops(p: Pt) {
    if (!this.enabled) return;
    const n = this.count(5);
    for (let i = 0; i < n; i++) {
      const el = this.spawn('<i class="drop"></i>', 'p', { x: p.x - 12 + i * 6, y: p.y - 46 });
      void this.play(el, [
        { transform: 'translate(-50%,-50%) scaleY(1.3)', opacity: 0 },
        { transform: 'translate(-50%,-50%) scaleY(1.3)', opacity: 1, offset: 0.1 },
        { transform: 'translate(-50%, calc(-50% + 40px)) scaleY(1)', opacity: 0.9, offset: 0.85 },
        { transform: 'translate(-50%, calc(-50% + 44px)) scale(1.4,.3)', opacity: 0 },
      ], { duration: 520, delay: i * 70, easing: 'cubic-bezier(.5,0,1,1)' });
    }
    this.ring(p, '#9fd3f0', 420);
  }

  /** 퍼지는 고리(물결·반짝임) */
  ring(p: Pt, color: string, delay = 0, size = 46) {
    if (!this.enabled) return;
    const el = this.spawn(`<i class="ring" style="border-color:${color};width:${size}px;height:${size}px"></i>`, 'p', p);
    void this.play(el, [
      { transform: 'translate(-50%,-50%) scale(.2)', opacity: 0.9 },
      { transform: 'translate(-50%,-50%) scale(1)', opacity: 0 },
    ], { duration: 600, delay, easing: 'ease-out' });
  }

  /** 그림 하나가 위로 튀어 오르며 사라짐(거두기) */
  popUp(p: Pt, svgHtml: string) {
    if (!this.enabled) return;
    const el = this.spawn(svgHtml, 'pop', p);
    void this.play(el, [
      { transform: 'translate(-50%,-80%) scale(1)', opacity: 1 },
      { transform: 'translate(-50%,-150%) scale(1.25)', opacity: 1, offset: 0.35 },
      { transform: 'translate(-50%,-190%) scale(.9)', opacity: 0 },
    ], { duration: 700, easing: 'cubic-bezier(.2,.9,.3,1.2)' });
  }

  /** 아이콘이 곡선을 그리며 목표(상태바 재료 칩)로 날아감 */
  fly(from: Pt, to: Pt, html: string, delay = 0): Promise<void> {
    if (!this.enabled) return Promise.resolve();
    const el = this.spawn(html, 'fly', from);
    const dx = to.x - from.x, dy = to.y - from.y;
    const side = (Math.random() - 0.5) * 80;
    return this.play(el, [
      { transform: 'translate(-50%,-50%) scale(.6)', opacity: 0 },
      { transform: `translate(calc(-50% + ${side * 0.4}px), calc(-50% - 30px)) scale(1.2)`, opacity: 1, offset: 0.25 },
      { transform: `translate(calc(-50% + ${dx * 0.6 + side}px), calc(-50% + ${dy * 0.55 - 20}px)) scale(1)`, opacity: 1, offset: 0.7 },
      { transform: `translate(calc(-50% + ${dx}px), calc(-50% + ${dy}px)) scale(.5)`, opacity: 0.2 },
    ], { duration: 800, delay, easing: 'cubic-bezier(.4,0,.6,1)' });
  }

  /** 요소를 살짝 통통 튀게(칩·버튼) */
  bump(el: Element | null, scale = 1.18) {
    if (!el || !this.enabled) return;
    try { (el as HTMLElement).animate([{ transform: 'scale(1)' }, { transform: `scale(${scale})` }, { transform: 'scale(1)' }], { duration: 300, easing: 'ease-out' }); } catch { /* 무시 */ }
  }

  /** SVG 요소 애니메이션(심기 쏙·성장 통통) */
  svgAnim(el: Element | null, frames: Keyframe[], dur = 500, delay = 0) {
    if (!el || !this.enabled) return;
    const s = (el as SVGGElement).style;
    s.transformBox = 'fill-box';
    s.transformOrigin = '50% 100%';
    try { (el as SVGGElement).animate(frames, { duration: dur, delay, easing: 'cubic-bezier(.3,1.4,.5,1)', fill: 'backwards' }); } catch { /* 무시 */ }
  }

  /** 꽃잎 색종이(이사 축하) */
  confetti(colors: string[]) {
    if (!this.enabled) return;
    const W = this.root.clientWidth;
    const n = this.count(28);
    for (let i = 0; i < n; i++) {
      const x = (W * (i + 0.5)) / n + (Math.random() - 0.5) * 20;
      const size = 6 + Math.random() * 6;
      const el = this.spawn(`<i style="width:${size}px;height:${size * 1.4}px;background:${colors[i % colors.length]};border-radius:60% 0 60% 0"></i>`, 'p', { x, y: -12 });
      const fall = this.root.clientHeight * (0.55 + Math.random() * 0.35);
      const sway = (Math.random() - 0.5) * 90;
      void this.play(el, [
        { transform: 'translate(-50%,0) rotate(0deg)', opacity: 1 },
        { transform: `translate(calc(-50% + ${sway}px), ${fall * 0.5}px) rotate(${200 + Math.random() * 200}deg)`, opacity: 1, offset: 0.5 },
        { transform: `translate(calc(-50% - ${sway * 0.5}px), ${fall}px) rotate(${500 + Math.random() * 300}deg)`, opacity: 0 },
      ], { duration: 1600 + Math.random() * 900, delay: Math.random() * 400, easing: 'cubic-bezier(.3,.2,.6,1)' });
    }
  }

  /** 가운데 큰 글자 띠(층 열기). 움직임 줄이기여도 글은 보여 준다(정보이므로). */
  banner(text: string, sub = '') {
    const el = document.createElement('div');
    el.className = 'fx-banner';
    el.setAttribute('role', 'status');
    el.innerHTML = `<b></b>${sub ? '<small></small>' : ''}`;
    (el.querySelector('b') as HTMLElement).textContent = text;
    if (sub) (el.querySelector('small') as HTMLElement).textContent = sub;
    this.layer.appendChild(el);
    const remove = () => el.remove();
    if (!this.enabled) { setTimeout(remove, 2200); return; }
    try {
      el.animate([
        { transform: 'translate(-50%,-50%) scale(.6)', opacity: 0 },
        { transform: 'translate(-50%,-50%) scale(1.06)', opacity: 1, offset: 0.15 },
        { transform: 'translate(-50%,-50%) scale(1)', opacity: 1, offset: 0.8 },
        { transform: 'translate(-50%,-60%) scale(1)', opacity: 0 },
      ], { duration: 2200, easing: 'ease-out', fill: 'forwards' }).finished.then(remove, remove);
    } catch { setTimeout(remove, 2200); }
  }

  /** 짧은 말풍선(손님 도착 대사) */
  say(p: Pt, text: string, ms = 2600) {
    const el = document.createElement('div');
    el.className = 'fx-say';
    el.textContent = text;
    el.style.left = p.x + 'px';
    el.style.top = p.y + 'px';
    this.layer.appendChild(el);
    const remove = () => el.remove();
    if (!this.enabled) { setTimeout(remove, ms); return; }
    try {
      el.animate([
        { transform: 'translate(-50%,-100%) scale(.5)', opacity: 0 },
        { transform: 'translate(-50%,-100%) scale(1.05)', opacity: 1, offset: 0.08 },
        { transform: 'translate(-50%,-100%) scale(1)', opacity: 1, offset: 0.88 },
        { transform: 'translate(-50%,-110%) scale(.95)', opacity: 0 },
      ], { duration: ms, easing: 'ease-out', fill: 'forwards' }).finished.then(remove, remove);
    } catch { setTimeout(remove, ms); }
  }

  /** 열린 층에 빛이 쓸고 지나가며 안개가 걷힘 */
  sweep(rect: { x: number; y: number; w: number; h: number }) {
    if (!this.enabled) return;
    const el = document.createElement('div');
    el.className = 'fx-sweep';
    Object.assign(el.style, { left: rect.x + 'px', top: rect.y + 'px', width: rect.w + 'px', height: rect.h + 'px' });
    this.layer.appendChild(el);
    const remove = () => el.remove();
    try {
      el.animate([{ opacity: 1 }, { opacity: 0.9, offset: 0.3 }, { opacity: 0 }], { duration: 1400, easing: 'ease-out', fill: 'forwards' }).finished.then(remove, remove);
    } catch { remove(); }
  }
}
