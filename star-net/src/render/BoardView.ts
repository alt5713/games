import 'pixi.js/unsafe-eval';
import { Application, Container, Graphics, Rectangle, Text } from 'pixi.js';
import type { ScoredPattern } from '../core/types.ts';
import { CELLS } from '../core/types.ts';
import { MOTION, PATTERN_LINE, STARS, THEME } from '../content/theme.ts';
import { boardLayout, cellAt, cellCenter, type BoardLayout } from './layout.ts';
import { drawCloth, drawFocus, drawFog, drawHoop, drawLock, drawPatternOver, drawPatternUnder, drawStar, popupSpots } from './art.ts';
import { PixiPen } from './pens.ts';
import { Tweens, easeBack, easeOut, pulse } from './tween.ts';
import { EMPTY_SNAPSHOT, boardChanged, hostSize, type BoardRenderer, type BoardSnapshot, type BoardViewOptions, type RendererKind } from './board.ts';

export class PixiBoardView implements BoardRenderer {
  readonly app = new Application();
  kind: RendererKind = 'pixi-webgl';
  private host: HTMLElement | null = null;
  private readonly root = new Container();
  private readonly hoop = new Graphics();
  private readonly highlight = new Container();
  private readonly cellLayer = new Container();
  private readonly stitches = new Container();
  private readonly overlay = new Graphics();
  private readonly popups = new Container();
  private cells: Container[] = [];
  private readonly tweens = new Tweens();
  private layout: BoardLayout = boardLayout(1, 1);
  private snapshot: BoardSnapshot = EMPTY_SNAPSHOT;
  private readonly options: BoardViewOptions;
  private time = 0;
  private size = { width: 0, height: 0 };

  constructor(options: BoardViewOptions) {
    this.options = options;
  }

  get canvas(): HTMLCanvasElement {
    return this.app.canvas;
  }

  async mount(host: HTMLElement): Promise<void> {
    this.host = host;
    const { width, height } = hostSize(host);
    await this.app.init({
      width,
      height,
      backgroundAlpha: 0,
      antialias: true,
      autoDensity: true,
      resolution: Math.min(2, window.devicePixelRatio || 1),
      preference: 'webgl',
    });
    const name = this.app.renderer.name;
    this.kind = name === 'webgpu' ? 'pixi-webgpu' : name === 'canvas' ? 'pixi-canvas' : 'pixi-webgl';
    this.app.canvas.setAttribute('aria-hidden', 'true');
    this.app.canvas.addEventListener('webglcontextlost', (e) => {
      e.preventDefault();
      console.error('[star-net] WebGL context lost on the board canvas');
      this.options.onContextLost?.();
    });
    host.appendChild(this.app.canvas);
    this.root.addChild(this.hoop, this.highlight, this.cellLayer, this.stitches, this.overlay, this.popups);
    this.app.stage.addChild(this.root);
    this.app.stage.eventMode = 'static';
    this.app.stage.on('pointertap', (e) => {
      if (!this.snapshot.interactive) return;
      const i = cellAt(this.layout, e.global.x, e.global.y);
      if (i >= 0) this.options.onCellTap(i);
    });
    this.app.ticker.add((ticker) => this.tick(ticker.deltaMS));
    this.resize();
  }

  resize(): void {
    if (!this.host) return;
    const { width, height } = hostSize(this.host);
    if (width === this.size.width && height === this.size.height) return;
    this.size = { width, height };
    this.app.renderer.resize(width, height);
    this.layout = boardLayout(width, height);
    this.app.stage.hitArea = new Rectangle(0, 0, width, height);
    this.root.pivot.set(this.layout.cx, this.layout.cy);
    this.root.position.set(this.layout.cx, this.layout.cy);
    const pen = new PixiPen(this.hoop.clear());
    drawHoop(pen, this.layout);
    drawCloth(pen, this.layout);
    this.clearHighlights();
    this.rebuildCells();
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
    const pen = new PixiPen(g);
    const s = this.layout.cell * 0.34;
    if (kind) drawStar(pen, kind, s);
    else drawFog(pen, s);
    c.addChild(g);
    c.alpha = this.snapshot.dim ? 0.35 : 1;
  }

  private paintAll(): void {
    for (let i = 0; i < CELLS; i++) this.paintCell(i);
    this.paintOverlay();
  }

  private paintOverlay(): void {
    const pen = new PixiPen(this.overlay.clear());
    const cell = this.layout.cell;
    for (const i of this.snapshot.locks) {
      const { x, y } = cellCenter(this.layout, i);
      drawLock(pen, x, y, cell);
    }
    if (this.snapshot.showFocus && this.snapshot.interactive) {
      const { x, y } = cellCenter(this.layout, this.snapshot.focus);
      drawFocus(pen, x, y, cell);
    }
  }

  update(next: BoardSnapshot): void {
    const changed = boardChanged(this.snapshot, next);
    const dimChanged = next.dim !== this.snapshot.dim;
    this.snapshot = { ...next, board: next.board.slice(), locks: next.locks.slice() };
    if (changed || dimChanged) this.paintAll();
    else this.paintOverlay();
    if (changed && next.dim) this.clearHighlights();
  }

  clearHighlights(): void {
    this.highlight.removeChildren().forEach((c) => c.destroy());
    this.stitches.removeChildren().forEach((c) => c.destroy());
  }

  animateShake(changed: number[], transformed: number[], patterns: ScoredPattern[]): void {
    this.clearHighlights();
    const reduce = this.options.reduceMotion();
    const stagger = reduce ? 0 : MOTION.staggerMs;
    changed.forEach((i, n) => {
      const c = this.cells[i];
      if (!c) return;
      if (reduce) {
        c.scale.set(1);
        return;
      }
      c.scale.set(0.01);
      c.rotation = -0.6;
      this.tweens.add(MOTION.popMs, n * stagger, (p) => {
        c.scale.set(Math.max(0.01, easeBack(p)));
        c.rotation = -0.6 * (1 - easeOut(p));
      });
    });
    for (const i of transformed) this.flash(i, changed.length * stagger + 120);
    if (!reduce) {
      this.tweens.add(320, 0, (p) => {
        this.root.rotation = Math.sin(p * Math.PI * 3) * 0.025 * (1 - p);
      });
    }
    this.showPatterns(patterns, reduce ? 0 : changed.length * stagger + 220);
  }

  animateRedraw(changed: number[]): void {
    this.animateShake(changed, [], []);
  }

  private flash(i: number, delay: number): void {
    const { x, y } = cellCenter(this.layout, i);
    const g = new Graphics().circle(0, 0, this.layout.cell * 0.46).fill({ color: THEME.white, alpha: 0.6 });
    g.position.set(x, y);
    g.alpha = 0;
    this.popups.addChild(g);
    this.tweens.add(500, delay, (p) => (g.alpha = p < 0.3 ? p / 0.3 : 1 - (p - 0.3) / 0.7), () => g.destroy());
  }

  private bloom(i: number, delay: number): void {
    const c = this.cells[i];
    const kind = this.snapshot.board[i];
    if (!c || !kind) return;
    const g = new Graphics().circle(0, 0, this.layout.cell * 0.42).fill({ color: STARS[kind].glow, alpha: 0.5 });
    const { x, y } = cellCenter(this.layout, i);
    g.position.set(x, y);
    g.alpha = 0;
    this.highlight.addChild(g);
    this.tweens.add(MOTION.bloomMs, delay, (p) => {
      c.scale.set(1 + 0.18 * pulse(p));
      g.alpha = 0.25 + 0.75 * pulse(p);
    }, () => {
      c.scale.set(1);
      g.alpha = 0.25;
    });
  }

  private showPatterns(patterns: ScoredPattern[], delay: number): void {
    const reduce = this.options.reduceMotion();
    const spots = popupSpots(patterns, this.layout);
    patterns.forEach((p, n) => {
      const under = new Graphics();
      const over = new Graphics();
      drawPatternUnder(new PixiPen(under), p.type, p.cells, this.layout);
      drawPatternOver(new PixiPen(over), p.type, p.cells, this.layout);
      under.alpha = 0;
      over.alpha = 0;
      this.highlight.addChild(under);
      this.stitches.addChild(over);
      const d = delay + (reduce ? 0 : n * MOTION.patternStaggerMs);
      this.tweens.add(reduce ? 1 : MOTION.patternFadeMs, d, (k) => {
        under.alpha = k;
        over.alpha = k;
      });
      if (!reduce) for (const i of p.cells) this.bloom(i, d);
      const { x, y } = spots[n] ?? { x: 0, y: 0 };
      this.popup(`+${p.score.toLocaleString()}`, x, y, d);
    });
  }

  private popup(text: string, x: number, y: number, delay: number): void {
    const size = Math.max(16, this.layout.cell * PATTERN_LINE.popupSizeRatio);
    const label = new Text({
      text,
      style: {
        fontFamily: 'system-ui, sans-serif',
        fontWeight: '900',
        fontSize: size,
        fill: THEME.thread.color,
        stroke: { color: THEME.thread.outline, width: Math.max(4, size * 0.24), join: 'round' },
      },
    });
    label.anchor.set(0.5);
    label.position.set(x, y);
    label.alpha = 0;
    this.popups.addChild(label);
    const reduce = this.options.reduceMotion();
    this.tweens.add(reduce ? 900 : MOTION.popupMs, delay, (p) => {
      label.alpha = p < 0.15 ? p / 0.15 : p > 0.75 ? (1 - p) / 0.25 : 1;
      if (!reduce) label.y = y - easeOut(p) * this.layout.cell * 0.6;
    }, () => label.destroy());
  }

  private tick(dt: number): void {
    this.time += dt;
    this.tweens.tick(dt);
    if (!this.tweens.active) {
      const k = this.options.reduceMotion() ? 1 : 1 + Math.sin(this.time / 600) * 0.04;
      this.cells.forEach((c, i) => c.scale.set(this.snapshot.locks.includes(i) ? k : 1));
    }
  }

  destroy(): void {
    try {
      this.app.destroy(true, { children: true });
    } catch {
      this.host?.querySelector('canvas')?.remove();
    }
  }
}
