import type { PatternType, ScoredPattern } from '../core/types.ts';
import { CELLS } from '../core/types.ts';
import { MOTION, PATTERN_LINE, THEME } from '../content/theme.ts';
import { boardLayout, cellAt, cellCenter, type BoardLayout } from './layout.ts';
import { drawCloth, drawFocus, drawFog, drawHoop, drawLock, drawPatternOver, drawPatternUnder, drawStar, popupSpots } from './art.ts';
import { CanvasPen } from './flatPens.ts';
import { Tweens, easeBack, easeOut, pulse } from './tween.ts';
import { EMPTY_SNAPSHOT, boardChanged, hostSize, type BoardRenderer, type BoardSnapshot, type BoardViewOptions } from './board.ts';

interface CellState {
  scale: number;
  rot: number;
  flash: number;
}

interface ShownPattern {
  type: PatternType;
  cells: number[];
  alpha: number;
}

interface Popup {
  text: string;
  x: number;
  y: number;
  alpha: number;
}

export class CanvasBoardView implements BoardRenderer {
  readonly kind = 'canvas2d' as const;
  readonly canvas = document.createElement('canvas');
  private readonly ctx: CanvasRenderingContext2D;
  private readonly staticLayer = document.createElement('canvas');
  private host: HTMLElement | null = null;
  private layout: BoardLayout = boardLayout(1, 1);
  private snapshot: BoardSnapshot = EMPTY_SNAPSHOT;
  private cells: CellState[] = Array.from({ length: CELLS }, () => ({ scale: 1, rot: 0, flash: 0 }));
  private patterns: ShownPattern[] = [];
  private popups: Popup[] = [];
  private readonly tweens = new Tweens();
  private rootRot = 0;
  private dpr = 1;
  private size = { width: 0, height: 0 };
  private frame = 0;
  private last = 0;
  private time = 0;
  private readonly options: BoardViewOptions;

  constructor(options: BoardViewOptions) {
    this.options = options;
    const ctx = this.canvas.getContext('2d');
    if (!ctx) throw new Error('Canvas 2D context unavailable');
    this.ctx = ctx;
  }

  async mount(host: HTMLElement): Promise<void> {
    this.host = host;
    this.canvas.setAttribute('aria-hidden', 'true');
    this.canvas.dataset.renderer = this.kind;
    this.canvas.addEventListener('click', (e) => {
      if (!this.snapshot.interactive) return;
      const rect = this.canvas.getBoundingClientRect();
      const i = cellAt(this.layout, e.clientX - rect.left, e.clientY - rect.top);
      if (i >= 0) this.options.onCellTap(i);
    });
    host.appendChild(this.canvas);
    this.resize();
  }

  resize(): void {
    if (!this.host) return;
    const { width, height } = hostSize(this.host);
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    if (width === this.size.width && height === this.size.height && dpr === this.dpr) return;
    this.size = { width, height };
    this.dpr = dpr;
    this.layout = boardLayout(width, height);
    for (const c of [this.canvas, this.staticLayer]) {
      c.width = Math.round(width * dpr);
      c.height = Math.round(height * dpr);
    }
    this.canvas.style.width = `${width}px`;
    this.canvas.style.height = `${height}px`;
    const sctx = this.staticLayer.getContext('2d');
    if (sctx) {
      sctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      sctx.clearRect(0, 0, width, height);
      const pen = new CanvasPen(sctx);
      drawHoop(pen, this.layout);
      drawCloth(pen, this.layout);
    }
    this.patterns = [];
    this.popups = [];
    this.draw();
  }

  update(next: BoardSnapshot): void {
    const changed = boardChanged(this.snapshot, next);
    this.snapshot = { ...next, board: next.board.slice(), locks: next.locks.slice() };
    if (changed && next.dim) this.patterns = [];
    this.wake();
  }

  clearHighlights(): void {
    this.patterns = [];
    this.wake();
  }

  animateShake(changed: number[], transformed: number[], patterns: ScoredPattern[]): void {
    this.patterns = [];
    const reduce = this.options.reduceMotion();
    const stagger = reduce ? 0 : MOTION.staggerMs;
    if (!reduce) {
      changed.forEach((i, n) => {
        const c = this.cells[i];
        if (!c) return;
        c.scale = 0.01;
        c.rot = -0.6;
        this.tweens.add(MOTION.popMs, n * stagger, (p) => {
          c.scale = Math.max(0.01, easeBack(p));
          c.rot = -0.6 * (1 - easeOut(p));
        });
      });
      this.tweens.add(320, 0, (p) => (this.rootRot = Math.sin(p * Math.PI * 3) * 0.025 * (1 - p)));
    }
    for (const i of transformed) {
      const c = this.cells[i];
      if (c) this.tweens.add(500, changed.length * stagger + 120, (p) => (c.flash = p < 0.3 ? p / 0.3 : 1 - (p - 0.3) / 0.7));
    }
    const after = reduce ? 0 : changed.length * stagger + 220;
    const spots = popupSpots(patterns, this.layout);
    patterns.forEach((p, n) => {
      const shown: ShownPattern = { type: p.type, cells: p.cells.slice(), alpha: 0 };
      this.patterns.push(shown);
      const d = after + (reduce ? 0 : n * MOTION.patternStaggerMs);
      this.tweens.add(reduce ? 1 : MOTION.patternFadeMs, d, (k) => (shown.alpha = k));
      if (!reduce) {
        for (const i of p.cells) {
          const c = this.cells[i];
          if (c) this.tweens.add(MOTION.bloomMs, d, (k) => (c.scale = 1 + 0.18 * pulse(k)), () => (c.scale = 1));
        }
      }
      const { x, y } = spots[n] ?? { x: 0, y: 0 };
      const pop: Popup = { text: `+${p.score.toLocaleString()}`, x, y, alpha: 0 };
      this.popups.push(pop);
      this.tweens.add(reduce ? 900 : MOTION.popupMs, d, (k) => {
        pop.alpha = k < 0.15 ? k / 0.15 : k > 0.75 ? (1 - k) / 0.25 : 1;
        if (!reduce) pop.y = y - easeOut(k) * this.layout.cell * 0.6;
      }, () => (this.popups = this.popups.filter((q) => q !== pop)));
    });
    this.wake();
  }

  animateRedraw(changed: number[]): void {
    this.animateShake(changed, [], []);
  }

  private wake(): void {
    if (this.frame) return;
    this.last = performance.now();
    this.frame = requestAnimationFrame((t) => this.loop(t));
  }

  private loop(now: number): void {
    this.frame = 0;
    const dt = Math.min(64, now - this.last);
    this.last = now;
    this.time += dt;
    this.tweens.tick(dt);
    this.draw();
    const breathing = this.snapshot.locks.length > 0 && !this.options.reduceMotion();
    if (this.tweens.active || breathing) this.frame = requestAnimationFrame((t) => this.loop(t));
  }

  private draw(): void {
    const c = this.ctx;
    const { width, height } = this.size;
    const { cx, cy, cell } = this.layout;
    c.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    c.clearRect(0, 0, width, height);
    c.save();
    c.translate(cx, cy);
    c.rotate(this.rootRot);
    c.translate(-cx, -cy);
    c.drawImage(this.staticLayer, 0, 0, width, height);
    const pen = new CanvasPen(c);
    for (const p of this.patterns) {
      pen.alpha = p.alpha;
      drawPatternUnder(pen, p.type, p.cells, this.layout);
    }
    const breathe = this.options.reduceMotion() || this.tweens.active ? 1 : 1 + Math.sin(this.time / 600) * 0.04;
    const s = cell * 0.34;
    for (let i = 0; i < CELLS; i++) {
      const st = this.cells[i] as CellState;
      const { x, y } = cellCenter(this.layout, i);
      const kind = this.snapshot.board[i];
      c.save();
      c.translate(x, y);
      c.rotate(st.rot);
      const k = st.scale * (this.snapshot.locks.includes(i) ? breathe : 1);
      c.scale(k, k);
      pen.alpha = this.snapshot.dim ? 0.35 : 1;
      if (kind) drawStar(pen, kind, s);
      else if (this.snapshot.board.length) drawFog(pen, s);
      if (st.flash > 0) {
        pen.alpha = st.flash * 0.6;
        pen.circle(0, 0, cell * 0.46, { fill: { color: THEME.white } });
      }
      c.restore();
    }
    for (const p of this.patterns) {
      pen.alpha = p.alpha;
      drawPatternOver(pen, p.type, p.cells, this.layout);
    }
    pen.alpha = 1;
    for (const i of this.snapshot.locks) {
      const { x, y } = cellCenter(this.layout, i);
      drawLock(pen, x, y, cell);
    }
    if (this.snapshot.showFocus && this.snapshot.interactive) {
      const { x, y } = cellCenter(this.layout, this.snapshot.focus);
      drawFocus(pen, x, y, cell);
    }
    const size = Math.max(16, cell * PATTERN_LINE.popupSizeRatio);
    c.font = `900 ${size}px system-ui, sans-serif`;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.lineJoin = 'round';
    for (const p of this.popups) {
      c.globalAlpha = p.alpha;
      c.lineWidth = Math.max(4, size * 0.24);
      c.strokeStyle = THEME.thread.outline;
      c.strokeText(p.text, p.x, p.y);
      c.fillStyle = THEME.thread.color;
      c.fillText(p.text, p.x, p.y);
    }
    c.globalAlpha = 1;
    c.restore();
  }

  destroy(): void {
    if (this.frame) cancelAnimationFrame(this.frame);
    this.canvas.remove();
  }
}
