import { Application, Container, Graphics, Rectangle, Text } from 'pixi.js';
import type { Board, ScoredPattern } from '../core/types.ts';
import { CELLS } from '../core/types.ts';
import { boardLayout, cellAt, cellCenter, type BoardLayout } from './layout.ts';
import { FABRIC, FABRIC_DEEP, LOCK, STAR_COLORS, WOOD, WOOD_DARK, WOOD_LIGHT } from './palette.ts';
import { drawFog, drawStar } from './shapes.ts';

interface Tween {
  t: number;
  dur: number;
  delay: number;
  step: (p: number) => void;
  done?: () => void;
}

export interface BoardSnapshot {
  board: Board;
  locks: number[];
  focus: number;
  showFocus: boolean;
  interactive: boolean;
  dim: boolean;
}

export interface BoardViewOptions {
  onCellTap: (index: number) => void;
  reduceMotion: () => boolean;
}

const easeOut = (p: number) => 1 - (1 - p) ** 3;
const easeBack = (p: number) => 1 + 2.2 * (p - 1) ** 3 + 1.2 * (p - 1) ** 2;

export class BoardView {
  readonly app = new Application();
  private readonly root = new Container();
  private readonly hoop = new Graphics();
  private readonly fabric = new Graphics();
  private readonly highlight = new Container();
  private readonly cellLayer = new Container();
  private readonly overlay = new Graphics();
  private readonly popups = new Container();
  private cells: Container[] = [];
  private tweens: Tween[] = [];
  private layout: BoardLayout = boardLayout(1, 1);
  private snapshot: BoardSnapshot = { board: [], locks: [], focus: 0, showFocus: false, interactive: false, dim: true };
  private readonly options: BoardViewOptions;
  private time = 0;

  constructor(options: BoardViewOptions) {
    this.options = options;
  }

  async mount(host: HTMLElement): Promise<void> {
    await this.app.init({
      resizeTo: host,
      backgroundAlpha: 0,
      antialias: true,
      autoDensity: true,
      resolution: Math.min(2, window.devicePixelRatio || 1),
      preference: 'webgl',
    });
    this.app.canvas.setAttribute('aria-hidden', 'true');
    host.appendChild(this.app.canvas);
    this.root.addChild(this.hoop, this.fabric, this.highlight, this.cellLayer, this.overlay, this.popups);
    this.app.stage.addChild(this.root);
    this.app.stage.eventMode = 'static';
    this.app.stage.on('pointertap', (e) => {
      if (!this.snapshot.interactive) return;
      const i = cellAt(this.layout, e.global.x, e.global.y);
      if (i >= 0) this.options.onCellTap(i);
    });
    this.app.ticker.add((ticker) => this.tick(ticker.deltaMS));
    this.relayout();
    this.app.renderer.on('resize', () => this.relayout());
  }

  get canvasSize(): { width: number; height: number } {
    return { width: this.app.renderer.width / this.app.renderer.resolution, height: this.app.renderer.height / this.app.renderer.resolution };
  }

  private relayout(): void {
    const { width, height } = this.canvasSize;
    this.layout = boardLayout(width, height);
    this.app.stage.hitArea = new Rectangle(0, 0, width, height);
    this.root.pivot.set(this.layout.cx, this.layout.cy);
    this.root.position.set(this.layout.cx, this.layout.cy);
    this.drawHoop();
    this.rebuildCells();
  }

  private drawHoop(): void {
    const { cx, cy, hoop } = this.layout;
    const g = this.hoop.clear();
    g.circle(cx, cy + hoop * 0.03, hoop * 1.03).fill({ color: 0x000000, alpha: 0.25 });
    g.circle(cx, cy, hoop).fill({ color: WOOD_DARK });
    g.circle(cx, cy, hoop * 0.97).fill({ color: WOOD });
    g.circle(cx, cy, hoop * 0.95).stroke({ width: hoop * 0.012, color: WOOD_LIGHT, alpha: 0.7 });
    g.circle(cx, cy, hoop * 0.9).fill({ color: WOOD_DARK });
    g.roundRect(cx - hoop * 0.09, cy - hoop * 1.1, hoop * 0.18, hoop * 0.16, hoop * 0.03).fill({ color: WOOD_DARK });
    g.roundRect(cx - hoop * 0.06, cy - hoop * 1.16, hoop * 0.12, hoop * 0.08, hoop * 0.02).fill({ color: 0xc9b48a });
    const f = this.fabric.clear();
    f.circle(cx, cy, hoop * 0.88).fill({ color: FABRIC });
    f.circle(cx, cy, hoop * 0.88).stroke({ width: hoop * 0.02, color: FABRIC_DEEP });
    const step = this.layout.cell / 4;
    for (let x = cx - hoop; x <= cx + hoop; x += step) {
      for (let y = cy - hoop; y <= cy + hoop; y += step) {
        if ((x - cx) ** 2 + (y - cy) ** 2 < (hoop * 0.84) ** 2) f.circle(x, y, 0.9).fill({ color: 0x3a4478, alpha: 0.55 });
      }
    }
    for (let i = 0; i < CELLS; i++) {
      const { x, y } = cellCenter(this.layout, i);
      const k = this.layout.cell * 0.07;
      f.moveTo(x - k, y - k).lineTo(x + k, y + k).moveTo(x + k, y - k).lineTo(x - k, y + k).stroke({ width: 1.4, color: 0x56609a, alpha: 0.6 });
    }
  }

  private rebuildCells(): void {
    this.cellLayer.removeChildren().forEach((c) => c.destroy({ children: true }));
    this.cells = [];
    for (let i = 0; i < CELLS; i++) {
      const c = new Container();
      const { x, y } = cellCenter(this.layout, i);
      c.position.set(x, y);
      this.cellLayer.addChild(c);
      this.cells.push(c);
    }
    this.paintAll();
  }

  private paintCell(i: number): void {
    const c = this.cells[i];
    if (!c) return;
    c.removeChildren().forEach((g) => g.destroy());
    const kind = this.snapshot.board[i];
    const g = new Graphics();
    const s = this.layout.cell * 0.34;
    g.circle(0, 0, s * 1.08).fill({ color: FABRIC });
    if (kind) drawStar(g, kind, s);
    else drawFog(g, s);
    c.addChild(g);
    c.alpha = this.snapshot.dim ? 0.35 : 1;
  }

  private paintAll(): void {
    for (let i = 0; i < CELLS; i++) this.paintCell(i);
    this.paintOverlay();
  }

  private paintOverlay(): void {
    const o = this.overlay.clear();
    const cell = this.layout.cell;
    for (const i of this.snapshot.locks) {
      const { x, y } = cellCenter(this.layout, i);
      o.circle(x, y, cell * 0.44).stroke({ width: cell * 0.045, color: LOCK, alpha: 0.95 });
      o.circle(x, y, cell * 0.39).stroke({ width: cell * 0.015, color: LOCK, alpha: 0.5 });
      o.moveTo(x + cell * 0.3, y - cell * 0.3).lineTo(x + cell * 0.12, y - cell * 0.12).stroke({ width: cell * 0.03, color: 0xd9dbe6 });
      o.circle(x + cell * 0.32, y - cell * 0.32, cell * 0.06).fill({ color: 0xe86f6f });
    }
    if (this.snapshot.showFocus && this.snapshot.interactive) {
      const { x, y } = cellCenter(this.layout, this.snapshot.focus);
      o.roundRect(x - cell * 0.48, y - cell * 0.48, cell * 0.96, cell * 0.96, cell * 0.16).stroke({ width: 3, color: 0xffffff, alpha: 0.85 });
    }
  }

  update(next: BoardSnapshot): void {
    const boardChanged = next.board.some((k, i) => k !== this.snapshot.board[i]) || next.board.length !== this.snapshot.board.length;
    const dimChanged = next.dim !== this.snapshot.dim;
    this.snapshot = { ...next, board: next.board.slice(), locks: next.locks.slice() };
    if (boardChanged || dimChanged) this.paintAll();
    else this.paintOverlay();
    if (boardChanged && next.dim) this.clearHighlights();
  }

  clearHighlights(): void {
    this.highlight.removeChildren().forEach((c) => c.destroy());
  }

  animateShake(changed: number[], transformed: number[], patterns: ScoredPattern[]): void {
    this.clearHighlights();
    const reduce = this.options.reduceMotion();
    const stagger = reduce ? 0 : 28;
    changed.forEach((i, n) => {
      const c = this.cells[i];
      if (!c) return;
      if (reduce) {
        c.scale.set(1);
        return;
      }
      c.scale.set(0.01);
      c.rotation = -0.6;
      this.tween(260, n * stagger, (p) => {
        c.scale.set(Math.max(0.01, easeBack(p)));
        c.rotation = -0.6 * (1 - easeOut(p));
      });
    });
    for (const i of transformed) this.flash(i, changed.length * stagger + 120);
    if (!reduce) {
      this.tween(320, 0, (p) => {
        this.root.rotation = Math.sin(p * Math.PI * 3) * 0.025 * (1 - p);
      });
    }
    const after = reduce ? 0 : changed.length * stagger + 220;
    this.showPatterns(patterns, after);
  }

  animateRedraw(changed: number[]): void {
    this.animateShake(changed, [], []);
  }

  private flash(i: number, delay: number): void {
    const { x, y } = cellCenter(this.layout, i);
    const g = new Graphics().circle(0, 0, this.layout.cell * 0.46).fill({ color: 0xffffff, alpha: 0.6 });
    g.position.set(x, y);
    g.alpha = 0;
    this.popups.addChild(g);
    this.tween(500, delay, (p) => (g.alpha = p < 0.3 ? p / 0.3 : 1 - (p - 0.3) / 0.7), () => g.destroy());
  }

  private showPatterns(patterns: ScoredPattern[], delay: number): void {
    const cell = this.layout.cell;
    const reduce = this.options.reduceMotion();
    patterns.forEach((p, n) => {
      const g = new Graphics();
      const color = STAR_COLORS[p.kind];
      const pts = p.cells.map((i) => cellCenter(this.layout, i));
      if (p.type === 'line') {
        const a = pts[0];
        const b = pts[pts.length - 1];
        if (a && b) {
          const len = Math.hypot(b.x - a.x, b.y - a.y);
          const dash = cell * 0.12;
          for (let d = 0; d < len; d += dash * 2) {
            const t0 = d / len;
            const t1 = Math.min(1, (d + dash) / len);
            g.moveTo(a.x + (b.x - a.x) * t0, a.y + (b.y - a.y) * t0)
              .lineTo(a.x + (b.x - a.x) * t1, a.y + (b.y - a.y) * t1)
              .stroke({ width: cell * 0.07, color, alpha: 0.9, cap: 'round' });
          }
        }
      } else if (p.type === 'cluster') {
        for (const q of pts) g.circle(q.x, q.y, cell * 0.5).fill({ color, alpha: 0.18 });
      } else {
        const xs = pts.map((q) => q.x);
        const ys = pts.map((q) => q.y);
        const x0 = Math.min(...xs) - cell * 0.42;
        const y0 = Math.min(...ys) - cell * 0.42;
        g.roundRect(x0, y0, Math.max(...xs) - Math.min(...xs) + cell * 0.84, Math.max(...ys) - Math.min(...ys) + cell * 0.84, cell * 0.3).stroke({
          width: cell * 0.06,
          color,
          alpha: 0.95,
        });
      }
      g.alpha = 0;
      this.highlight.addChild(g);
      const d = delay + (reduce ? 0 : n * 160);
      this.tween(reduce ? 1 : 280, d, (k) => (g.alpha = k));
      const cx = pts.reduce((s, q) => s + q.x, 0) / pts.length;
      const cy = pts.reduce((s, q) => s + q.y, 0) / pts.length;
      this.popup(`+${p.score.toLocaleString()}`, cx, cy, color, d);
    });
  }

  private popup(text: string, x: number, y: number, color: number, delay: number): void {
    const label = new Text({
      text,
      style: {
        fontFamily: 'system-ui, sans-serif',
        fontWeight: '800',
        fontSize: Math.max(14, this.layout.cell * 0.28),
        fill: color,
        stroke: { color: 0x0b0f24, width: 4 },
      },
    });
    label.anchor.set(0.5);
    label.position.set(x, y);
    label.alpha = 0;
    this.popups.addChild(label);
    const reduce = this.options.reduceMotion();
    this.tween(reduce ? 900 : 1100, delay, (p) => {
      label.alpha = p < 0.15 ? p / 0.15 : p > 0.75 ? (1 - p) / 0.25 : 1;
      if (!reduce) label.y = y - easeOut(p) * this.layout.cell * 0.6;
    }, () => label.destroy());
  }

  private tween(dur: number, delay: number, step: (p: number) => void, done?: () => void): void {
    step(0);
    this.tweens.push({ t: 0, dur: Math.max(1, dur), delay, step, ...(done ? { done } : {}) });
  }

  private tick(dt: number): void {
    this.time += dt;
    const live: Tween[] = [];
    for (const tw of this.tweens) {
      if (tw.delay > 0) {
        tw.delay -= dt;
        live.push(tw);
        continue;
      }
      tw.t += dt;
      const p = Math.min(1, tw.t / tw.dur);
      tw.step(p);
      if (p < 1) live.push(tw);
      else tw.done?.();
    }
    this.tweens = live;
    if (!this.tweens.length) {
      const k = this.options.reduceMotion() ? 1 : 1 + Math.sin(this.time / 600) * 0.04;
      this.cells.forEach((c, i) => c.scale.set(this.snapshot.locks.includes(i) ? k : 1));
    }
  }

  destroy(): void {
    this.app.destroy(true, { children: true });
  }
}
