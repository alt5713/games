/**
 * The in-game canvas: draws the night garden, board, hand tray and dragged piece,
 * and turns pointer drags into moves. Effects (particles, Momo) plug in via hooks.
 */
import { canPlaceAnywhere, placementCells } from '../core/board';
import { CELL_COUNT, CELLS, hexToPixel } from '../core/hex';
import { shapeOf, type Piece } from '../core/pieces';
import type { GameState } from '../core/game';
import { drawGem, drawStar, hexPath } from './draw';
import { pieceCentroid, slotAt, snapAnchor, type Snap } from './drag';
import { cellCenter, computeLayout, dragLift, slotCenter, type Layout } from './layout';
import { FX, PALETTE, THEMES, type Theme, type ThemeId } from './theme';
import { rgba } from './color';
import { JUICE, approach, constellationEdges, litLinks, settleScale } from './juice';

export interface DragState {
  slot: number;
  pointerId: number;
  pointerType: string;
  /** Pointer position. */
  x: number;
  y: number;
  snap: Snap | null;
}

export interface ViewHooks {
  /** Called when the player drops a piece on a legal spot. Return false to reject. */
  onDrop(slot: number, anchor: number): boolean;
  onPick?(slot: number): void;
  onCancel?(slot: number): void;
  /** The drag snapped to a different anchor (or lost its snap). */
  onSnap?(anchor: number | null): void;
  /** Cells that would bloom if the current snap were played (for preview glow). */
  previewBloom?(slot: number, cells: number[]): number[];
  /** True while overlay effects need full-rate frames. */
  isBusy?(): boolean;
  /** Extra drawing on top of the board (particles, Momo). */
  drawOverlay?(ctx: CanvasRenderingContext2D, l: Layout, t: number): void;
}

export interface ViewOptions {
  glyphs: boolean;
  theme: ThemeId;
}

interface BgStar {
  x: number;
  y: number;
  r: number;
  p: number;
}

export class GameView {
  readonly canvas: HTMLCanvasElement;
  private ctx: CanvasRenderingContext2D;
  layout: Layout;
  private dpr = 1;
  state: GameState | null = null;
  drag: DragState | null = null;
  hooks: ViewHooks | null = null;
  opts: ViewOptions = { glyphs: true, theme: 'night' };
  /** Cells to highlight as a hint. */
  hint: number[] = [];
  /** Cells currently fading out after a bloom: index → start time. */
  fading = new Map<number, { color: number; t0: number }>();
  /** Slot → time a piece arrived (deal-in animation). */
  private dealtAt: number[] = [0, 0, 0];
  /** Just-planted cells → time planted (settle pop). */
  planted = new Map<number, number>();
  /** Light beams across bloomed lines. */
  beams: { a: number; b: number; t0: number }[] = [];
  /** Constellations drawing their links. */
  links: { edges: [number, number][]; t0: number }[] = [];
  /** Keyboard play: picked slot and cursor cell (null when not in use). */
  kb: { slot: number; anchor: number } | null = null;
  /** Large-text setting scales canvas labels too. */
  textScale = 1;
  /** Reduced motion: no pops, waves, beams or link drawing. */
  reduced = false;
  /** Eased on-screen offset of the ghost preview from its snap target. */
  private ghost: { anchor: number; dx: number; dy: number } | null = null;
  private lastFrameAt = 0;
  /** Floating score labels. */
  floaters: { text: string; x: number; y: number; t0: number; color: string; size: number }[] = [];
  private stars: BgStar[] = [];
  private bgCache: HTMLCanvasElement | null = null;
  private bgKey = '';
  private gridCache: HTMLCanvasElement | null = null;
  private raf = 0;
  private running = false;
  interactive = true;
  private lastRender = 0;
  private frameSum = 0;
  private frameCount = 0;
  /** Upper bound for the canvas pixel ratio (lowered on slow devices). */
  maxDpr = 2;

  constructor(canvas: HTMLCanvasElement) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d')!;
    this.layout = computeLayout(window.innerWidth, window.innerHeight);
    for (let i = 0; i < 70; i++) this.stars.push({ x: Math.random(), y: Math.random() * 0.8, r: 0.4 + Math.random() * 1.3, p: Math.random() * 6.28 });
    this.resize();
    window.addEventListener('resize', () => this.resize());
    canvas.addEventListener('pointerdown', (e) => this.onDown(e));
    window.addEventListener('pointermove', (e) => this.onMove(e));
    window.addEventListener('pointerup', (e) => this.onUp(e));
    window.addEventListener('pointercancel', (e) => this.onUp(e, true));
    canvas.addEventListener('lostpointercapture', (e) => {
      if (this.drag && e.pointerId === this.drag.pointerId) this.cancelDrag();
    });
    // Losing focus (app switch, notification shade) may swallow pointerup.
    window.addEventListener('blur', () => this.cancelDrag());
  }

  get theme(): Theme {
    return THEMES[this.opts.theme];
  }

  resize(): void {
    const w = window.innerWidth;
    const h = window.innerHeight;
    // Rotation / window resize mid-drag: the layout moves under the finger, so the
    // shard goes back to the tray instead of landing somewhere unexpected.
    if (this.drag && (w !== this.layout.width || h !== this.layout.height)) this.cancelDrag();
    this.dpr = Math.min(this.maxDpr, window.devicePixelRatio || 1);
    this.canvas.width = Math.round(w * this.dpr);
    this.canvas.height = Math.round(h * this.dpr);
    this.canvas.style.width = `${w}px`;
    this.canvas.style.height = `${h}px`;
    this.layout = computeLayout(w, h, ...safeAreaInsets());
    this.bgCache = null;
  }

  start(): void {
    if (this.running) return;
    this.running = true;
    const loop = (t: number) => {
      if (!this.running) return;
      this.raf = requestAnimationFrame(loop);
      const busy = this.isBusy();
      // Idle screens (only twinkles and Momo's slow bob) redraw at ~20 fps to save battery.
      if (!busy && t - this.lastRender < 48) return;
      if (busy) this.trackFrame(t - this.lastRender);
      this.lastRender = t;
      this.render(t);
    };
    this.raf = requestAnimationFrame(loop);
  }

  /** True while something moves fast enough to need every frame. */
  isBusy(): boolean {
    return (
      !!this.drag || this.fading.size > 0 || this.floaters.length > 0 || this.planted.size > 0 ||
      this.beams.length > 0 || this.links.length > 0 || !!this.hooks?.isBusy?.()
    );
  }

  /**
   * Adaptive resolution: if busy frames average over ~26 ms (slow phone), lower the
   * canvas pixel ratio one step (2 → 1.5 → 1). Never raises it again during a session.
   */
  private trackFrame(dt: number): void {
    if (dt <= 0 || dt > 200) return;
    this.frameSum += dt;
    this.frameCount++;
    if (this.frameCount < 90) return;
    const avg = this.frameSum / this.frameCount;
    this.frameSum = 0;
    this.frameCount = 0;
    if (avg > 26 && this.maxDpr > 1) {
      this.maxDpr = this.maxDpr > 1.5 ? 1.5 : 1;
      this.resize();
    }
  }

  stop(): void {
    this.running = false;
    cancelAnimationFrame(this.raf);
  }

  get isRunning(): boolean {
    return this.running;
  }

  /** Drops the current drag without planting (the shard returns to the tray). */
  cancelDrag(): void {
    const d = this.drag;
    if (!d) return;
    this.drag = null;
    this.ghost = null;
    this.hooks?.onCancel?.(d.slot);
  }

  /** Planting pop for these cells. */
  markPlanted(cells: readonly number[], now = performance.now()): void {
    if (this.reduced) return;
    for (const i of cells) this.planted.set(i, now);
  }

  /** Light streaks along bloomed lines. */
  addBeams(ends: readonly [number, number][], now = performance.now()): void {
    if (this.reduced) return;
    for (const [a, b] of ends) this.beams.push({ a, b, t0: now });
  }

  /** New constellations draw their star links one by one. */
  addConstellations(groups: readonly (readonly number[])[], now = performance.now()): void {
    for (const g of groups) this.links.push({ edges: constellationEdges(g), t0: this.reduced ? now - JUICE.linkDrawMs : now });
  }

  /** Clears transient effects (new round). */
  clearEffects(): void {
    this.fading.clear();
    this.planted.clear();
    this.beams = [];
    this.links = [];
    this.floaters = [];
    this.ghost = null;
  }

  markDealt(): void {
    const now = performance.now();
    this.dealtAt = [now, now + 70, now + 140];
  }

  // ---------------------------------------------------------------- input

  private toLocal(e: PointerEvent): { x: number; y: number } {
    const r = this.canvas.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  }

  private onDown(e: PointerEvent): void {
    if (!this.interactive || !this.state || this.state.over || this.drag) return;
    const p = this.toLocal(e);
    const slot = slotAt(this.layout, p.x, p.y);
    if (slot < 0 || !this.state.hand[slot]) return;
    e.preventDefault();
    this.canvas.setPointerCapture?.(e.pointerId);
    this.drag = { slot, pointerId: e.pointerId, pointerType: e.pointerType, x: p.x, y: p.y, snap: null };
    this.hint = [];
    this.updateSnap();
    this.hooks?.onPick?.(slot);
  }

  private onMove(e: PointerEvent): void {
    if (!this.drag || e.pointerId !== this.drag.pointerId) return;
    const p = this.toLocal(e);
    this.drag.x = p.x;
    this.drag.y = p.y;
    this.updateSnap();
  }

  private onUp(e: PointerEvent, cancelled = false): void {
    const d = this.drag;
    if (!d || e.pointerId !== d.pointerId) return;
    this.drag = null;
    if (!cancelled && d.snap && this.hooks?.onDrop(d.slot, d.snap.anchor)) return;
    this.hooks?.onCancel?.(d.slot);
  }

  /** Where the dragged piece's centroid is drawn. */
  dragCentroid(d: DragState): { x: number; y: number } {
    return { x: d.x, y: d.y - dragLift(this.layout, d.pointerType) };
  }

  private updateSnap(): void {
    const d = this.drag;
    if (!d || !this.state) return;
    const piece = this.state.hand[d.slot];
    if (!piece) return;
    const c = this.dragCentroid(d);
    const prev = d.snap?.anchor ?? null;
    d.snap = snapAnchor(this.layout, this.state.board, piece, c.x, c.y);
    const next = d.snap?.anchor ?? null;
    if (next !== prev) {
      // Ghost slides from where it was shown to the new anchor instead of jumping.
      if (next !== null && prev !== null && this.ghost && !this.reduced) {
        const a = cellCenter(this.layout, prev);
        const b = cellCenter(this.layout, next);
        this.ghost = { anchor: next, dx: this.ghost.dx + a.x - b.x, dy: this.ghost.dy + a.y - b.y };
      } else {
        this.ghost = next === null ? null : { anchor: next, dx: 0, dy: 0 };
      }
      this.hooks?.onSnap?.(next);
    }
  }

  // ---------------------------------------------------------------- render

  private background(): HTMLCanvasElement {
    const l = this.layout;
    const key = `${l.width}x${l.height}@${this.dpr}:${this.opts.theme}`;
    if (this.bgCache && this.bgKey === key) return this.bgCache;
    const cv = document.createElement('canvas');
    cv.width = this.canvas.width;
    cv.height = this.canvas.height;
    const ctx = cv.getContext('2d')!;
    ctx.scale(this.dpr, this.dpr);
    const th = this.theme;
    const g = ctx.createLinearGradient(0, 0, 0, l.height);
    g.addColorStop(0, th.skyTop);
    g.addColorStop(1, th.skyBottom);
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, l.width, l.height);
    // soft moon glow
    const mg = ctx.createRadialGradient(l.column.x + l.column.w * 0.86, l.hudHeight * 1.3, 4, l.column.x + l.column.w * 0.86, l.hudHeight * 1.3, l.column.w * 0.35);
    mg.addColorStop(0, rgba(PALETTE.moon, 0.35));
    mg.addColorStop(1, rgba(PALETTE.moon, 0));
    ctx.fillStyle = mg;
    ctx.fillRect(0, 0, l.width, l.height);
    // static star field (a few extra stars twinkle live on top)
    ctx.fillStyle = PALETTE.starlight;
    for (const s of this.stars) {
      ctx.globalAlpha = 0.25 + 0.4 * (0.5 + 0.5 * Math.sin(s.p * 3));
      ctx.beginPath();
      ctx.arc(l.width * s.x, l.hudHeight * 0.2 + l.height * s.y, s.r, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.globalAlpha = 1;
    // tray
    ctx.fillStyle = 'rgba(255,255,255,0.05)';
    const t = l.tray;
    ctx.beginPath();
    ctx.roundRect(t.x + 8, t.y + 8, t.w - 16, t.h - 16, 22);
    ctx.fill();
    this.bgCache = cv;
    this.bgKey = key;
    this.gridCache = null;
    return cv;
  }

  /** Sky + board ground + empty cells in one cached layer (one blit per frame). */
  private grid(): HTMLCanvasElement {
    const bg = this.background();
    if (this.gridCache) return this.gridCache;
    const l = this.layout;
    const th = this.theme;
    const cv = document.createElement('canvas');
    cv.width = this.canvas.width;
    cv.height = this.canvas.height;
    const ctx = cv.getContext('2d')!;
    ctx.drawImage(bg, 0, 0);
    ctx.scale(this.dpr, this.dpr);
    // garden ground behind the board
    ctx.fillStyle = th.ground;
    hexPath(ctx, l.boardCx, l.boardCy, l.cell * 8.2, true);
    ctx.fill();
    // empty cells
    for (let i = 0; i < CELL_COUNT; i++) {
      const p = cellCenter(l, i);
      hexPath(ctx, p.x, p.y, l.cell * 0.9);
      ctx.fillStyle = th.cellEmpty;
      ctx.fill();
      ctx.lineWidth = 1;
      ctx.strokeStyle = th.cellRim;
      ctx.stroke();
    }
    this.gridCache = cv;
    return cv;
  }

  render(t: number): void {
    const ctx = this.ctx;
    const l = this.layout;
    const dpr = this.dpr;
    const st = this.state;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.drawImage(st ? this.grid() : this.background(), 0, 0);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    // a handful of live twinkles
    ctx.fillStyle = PALETTE.starlight;
    for (let i = 0; i < this.stars.length; i += 6) {
      const s = this.stars[i];
      const k = 0.5 + 0.5 * Math.sin(t / 700 + s.p);
      ctx.globalAlpha = 0.2 + 0.8 * k;
      drawStar(ctx, l.width * s.x, l.hudHeight * 0.2 + l.height * s.y, s.r * (1.5 + 2 * k));
    }
    ctx.globalAlpha = 1;
    if (!st) {
      this.hooks?.drawOverlay?.(ctx, l, t);
      return;
    }
    const glyph = this.opts.glyphs;
    // Keyboard play shows its own ghost at the cursor (see src/ui/keyboard.ts).
    const kb = !this.drag && this.kb && st.hand[this.kb.slot] ? this.kb : null;
    const piece = this.drag ? st.hand[this.drag.slot] : kb ? st.hand[kb.slot] : null;
    const activeSlot = this.drag?.slot ?? kb?.slot ?? -1;
    let activeSnap: Snap | null = this.drag?.snap ?? null;
    if (kb && piece) {
      const cells = placementCells(st.board, piece, kb.anchor);
      activeSnap = cells ? { anchor: kb.anchor, cells } : null;
    }

    // reachable cells glow while dragging ("미리 빛남")
    if (piece) {
      const reach = reachableCells(st, piece);
      ctx.fillStyle = this.theme.glow;
      ctx.globalAlpha = 0.12 + 0.06 * Math.sin(t / 220);
      for (const i of reach) {
        const p = cellCenter(l, i);
        hexPath(ctx, p.x, p.y, l.cell * 0.82);
        ctx.fill();
      }
      ctx.globalAlpha = 1;
    }

    const dt = this.lastFrameAt ? Math.min(100, t - this.lastFrameAt) : 16;
    this.lastFrameAt = t;

    // resting star pattern: faint links between neighbouring lit shards of one colour
    const rest = litLinks(st.board.color, st.board.lit);
    if (rest.length) {
      ctx.strokeStyle = FX.constellationLine;
      ctx.lineWidth = Math.max(1.5, l.cell * 0.09);
      ctx.lineCap = 'round';
      ctx.globalAlpha = 0.32 + 0.1 * Math.sin(t / 600);
      ctx.beginPath();
      for (const [a, b] of rest) {
        const p = cellCenter(l, a);
        const q = cellCenter(l, b);
        ctx.moveTo(p.x, p.y);
        ctx.lineTo(q.x, q.y);
      }
      ctx.stroke();
      ctx.globalAlpha = 1;
    }

    // planted shards; constellation (lit) shards get a starlight halo and a twinkle
    for (let i = 0; i < CELL_COUNT; i++) {
      const c = st.board.color[i];
      if (!c) continue;
      const p = cellCenter(l, i);
      if (st.board.lit[i]) {
        ctx.fillStyle = this.theme.glow;
        ctx.globalAlpha = 0.28 + 0.12 * Math.sin(t / 400 + i);
        hexPath(ctx, p.x, p.y, l.cell * 1.02);
        ctx.fill();
        ctx.globalAlpha = 1;
      }
      const t0 = this.planted.get(i);
      let size = l.cell;
      if (t0 !== undefined) {
        const k = (t - t0) / JUICE.settleMs;
        if (k >= 1) this.planted.delete(i);
        else size = l.cell * settleScale(k);
      }
      drawGem(ctx, c, p.x, p.y, size, glyph, dpr);
    }
    ctx.fillStyle = PALETTE.starlight;
    ctx.strokeStyle = this.theme.glow;
    ctx.lineWidth = 2;
    for (let i = 0; i < CELL_COUNT; i++) {
      if (!st.board.lit[i] || !st.board.color[i]) continue;
      const p = cellCenter(l, i);
      ctx.globalAlpha = 0.55 + 0.35 * Math.sin(t / 500 + i);
      hexPath(ctx, p.x, p.y, l.cell * 0.86);
      ctx.stroke();
      ctx.globalAlpha = 1;
      const k = 0.5 + 0.5 * Math.sin(t / 300 + i * 1.7);
      drawStar(ctx, p.x + l.cell * 0.42, p.y - l.cell * 0.45, l.cell * (0.12 + 0.12 * k));
    }
    // fading (just bloomed) shards
    // (the bloom wave has not reached a cell yet → it still shows in full)
    for (const [i, f] of this.fading) {
      const k = (t - f.t0) / JUICE.fadeMs;
      const p = cellCenter(l, i);
      if (k < 0) {
        drawGem(ctx, f.color, p.x, p.y, l.cell, glyph, dpr);
        continue;
      }
      if (k >= 1) {
        this.fading.delete(i);
        continue;
      }
      const lift = this.reduced ? 0 : k * l.cell * 0.4;
      const grow = this.reduced ? 1 : 1 + 0.3 * Math.sin(Math.min(1, k * 1.6) * Math.PI);
      drawGem(ctx, f.color, p.x, p.y - lift, l.cell * grow, glyph, dpr, 1 - k);
    }

    // light beams along bloomed lines
    if (this.beams.length) {
      this.beams = this.beams.filter((b) => t - b.t0 < JUICE.beamMs);
      ctx.lineCap = 'round';
      for (const b of this.beams) {
        const k = (t - b.t0) / JUICE.beamMs;
        if (k < 0) continue;
        const p = cellCenter(l, b.a);
        const q = cellCenter(l, b.b);
        const ext = l.cell * 0.9;
        const len = Math.hypot(q.x - p.x, q.y - p.y) || 1;
        const ux = (q.x - p.x) / len;
        const uy = (q.y - p.y) / len;
        ctx.strokeStyle = this.theme.glow;
        ctx.globalAlpha = (1 - k) * 0.85;
        ctx.lineWidth = l.cell * (0.9 - 0.6 * k);
        ctx.beginPath();
        ctx.moveTo(p.x - ux * ext, p.y - uy * ext);
        ctx.lineTo(q.x + ux * ext, q.y + uy * ext);
        ctx.stroke();
      }
      ctx.globalAlpha = 1;
    }

    // new constellations: links draw one by one, then glow and fade into the resting pattern
    if (this.links.length) {
      this.links = this.links.filter((c) => t - c.t0 < JUICE.linkDrawMs + JUICE.linkHoldMs);
      ctx.strokeStyle = FX.constellationLine;
      ctx.fillStyle = FX.constellationLine;
      ctx.lineCap = 'round';
      for (const c of this.links) {
        const age = t - c.t0;
        if (age < 0 || !c.edges.length) continue;
        const shown = Math.min(c.edges.length, (age / JUICE.linkDrawMs) * c.edges.length);
        const fade = age < JUICE.linkDrawMs ? 1 : 1 - (age - JUICE.linkDrawMs) / JUICE.linkHoldMs;
        ctx.globalAlpha = Math.max(0, fade);
        ctx.lineWidth = Math.max(2, l.cell * 0.16);
        ctx.beginPath();
        for (let e = 0; e < Math.ceil(shown); e++) {
          const [a, b] = c.edges[e];
          const p = cellCenter(l, a);
          const q = cellCenter(l, b);
          const part = Math.min(1, shown - e);
          ctx.moveTo(p.x, p.y);
          ctx.lineTo(p.x + (q.x - p.x) * part, p.y + (q.y - p.y) * part);
        }
        ctx.stroke();
        for (let e = 0; e < Math.floor(shown); e++) {
          const q = cellCenter(l, c.edges[e][1]);
          drawStar(ctx, q.x, q.y, l.cell * 0.32);
        }
        const first = cellCenter(l, c.edges[0][0]);
        drawStar(ctx, first.x, first.y, l.cell * 0.32);
      }
      ctx.globalAlpha = 1;
    }

    // hint
    if (this.hint.length) {
      ctx.strokeStyle = this.theme.glow;
      ctx.lineWidth = 3;
      ctx.globalAlpha = 0.5 + 0.5 * Math.sin(t / 160);
      for (const i of this.hint) {
        const p = cellCenter(l, i);
        hexPath(ctx, p.x, p.y, l.cell * 0.8);
        ctx.stroke();
      }
      ctx.globalAlpha = 1;
    }

    // ghost + bloom preview
    if (piece && activeSnap) {
      const snap = activeSnap;
      const bloom = this.hooks?.previewBloom?.(activeSlot, snap.cells) ?? [];
      if (bloom.length) {
        ctx.fillStyle = this.theme.glow;
        ctx.strokeStyle = this.theme.glow;
        ctx.lineWidth = 3;
        const pulse = 0.5 + 0.5 * Math.sin(t / 120);
        for (const i of bloom) {
          const p = cellCenter(l, i);
          hexPath(ctx, p.x, p.y, l.cell * 0.9);
          ctx.globalAlpha = 0.25 + 0.2 * pulse;
          ctx.fill();
          ctx.globalAlpha = 0.7 + 0.3 * pulse;
          ctx.stroke();
        }
        ctx.globalAlpha = 1;
      }
      const gh = this.ghost && this.ghost.anchor === snap.anchor ? this.ghost : null;
      if (gh) {
        gh.dx = approach(gh.dx, 0, dt);
        gh.dy = approach(gh.dy, 0, dt);
      }
      for (const i of snap.cells) {
        const p = cellCenter(l, i);
        drawGem(ctx, piece.color, p.x + (gh?.dx ?? 0), p.y + (gh?.dy ?? 0), l.cell, glyph, dpr, kb ? 0.7 : 0.45);
      }
    }

    // keyboard cursor: a bright ring; dashed outline of the shard where it would not fit
    if (kb && piece) {
      const cur = cellCenter(l, kb.anchor);
      ctx.strokeStyle = PALETTE.white;
      ctx.lineWidth = 3;
      ctx.globalAlpha = 0.75 + 0.25 * Math.sin(t / 200);
      hexPath(ctx, cur.x, cur.y, l.cell * 0.98);
      ctx.stroke();
      if (!activeSnap) {
        ctx.setLineDash([4, 4]);
        ctx.lineWidth = 2;
        const a = CELLS[kb.anchor];
        for (const o of shapeOf(piece).cells) {
          const p = hexToPixel(a.q + o.q, a.r + o.r, l.cell);
          hexPath(ctx, l.boardCx + p.x, l.boardCy + p.y, l.cell * 0.8);
          ctx.stroke();
        }
        ctx.setLineDash([]);
      }
      ctx.globalAlpha = 1;
    }

    // tray pieces
    for (let s = 0; s < st.hand.length; s++) {
      const hp = st.hand[s];
      if (!hp || this.drag?.slot === s) continue;
      const fits = canPlaceAnywhere(st.board, hp);
      const k = Math.min(1, Math.max(0, (t - this.dealtAt[s]) / 260));
      const c = slotCenter(l, s);
      if (kb?.slot === s) {
        // picked with the keyboard: highlight its tray slot
        const r = l.slots[s];
        ctx.strokeStyle = this.theme.glow;
        ctx.lineWidth = 3;
        ctx.beginPath();
        ctx.roundRect(r.x + 10, r.y + 14, r.w - 20, r.h - 28, 16);
        ctx.stroke();
      }
      const scale = 0.6 + 0.4 * easeOutBack(k);
      this.drawPieceAt(hp, c.x, c.y, l.trayCell * scale, fits ? 1 : 0.32);
    }

    this.hooks?.drawOverlay?.(ctx, l, t);
    this.drawFloaters(ctx, t);

    // dragged piece on top
    if (piece && this.drag) {
      const c = this.dragCentroid(this.drag);
      this.drawPieceAt(piece, c.x, c.y, l.cell, this.drag.snap ? 0.95 : 0.8);
    }
  }

  floatText(text: string, x: number, y: number, color: string = FX.scoreText, size = 22, delay = 0): void {
    this.floaters.push({ text, x, y, t0: performance.now() + delay, color, size });
  }

  private drawFloaters(ctx: CanvasRenderingContext2D, t: number): void {
    if (!this.floaters.length) return;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    this.floaters = this.floaters.filter((f) => t - f.t0 < 1100);
    for (const f of this.floaters) {
      const k = (t - f.t0) / 1100;
      if (k < 0) continue;
      ctx.globalAlpha = k < 0.75 ? 1 : 1 - (k - 0.75) / 0.25;
      ctx.font = `800 ${Math.round(f.size * this.textScale)}px system-ui, sans-serif`;
      ctx.lineWidth = 4;
      ctx.strokeStyle = FX.textOutline;
      const y = f.y - k * 40;
      // keep the label inside the play column
      const half = ctx.measureText(f.text).width / 2 + 6;
      const col = this.layout.column;
      const x = Math.min(col.x + col.w - half, Math.max(col.x + half, f.x));
      ctx.strokeText(f.text, x, y);
      ctx.fillStyle = f.color;
      ctx.fillText(f.text, x, y);
    }
    ctx.globalAlpha = 1;
  }

  /** Draws a piece with its centroid at (x, y) using hex size `size`. */
  drawPieceAt(piece: Piece, x: number, y: number, size: number, alpha = 1): void {
    const cen = pieceCentroid(piece, size);
    for (const o of shapeOf(piece).cells) {
      const p = hexToPixel(o.q, o.r, size);
      drawGem(this.ctx, piece.color, x - cen.x + p.x, y - cen.y + p.y, size, this.opts.glyphs, this.dpr, alpha);
    }
  }
}

/** Safe-area insets (top, bottom) from CSS env() via custom properties on :root. */
function safeAreaInsets(): [number, number] {
  const cs = getComputedStyle(document.documentElement);
  const px = (name: string) => Math.max(0, parseFloat(cs.getPropertyValue(name)) || 0);
  return [px('--sat'), px('--sab')];
}

/** Union of all cells a piece could cover anywhere on the board. */
export function reachableCells(st: GameState, piece: Piece): Set<number> {
  const out = new Set<number>();
  for (let a = 0; a < CELLS.length; a++) {
    const cells = placementCells(st.board, piece, a);
    if (cells) for (const i of cells) out.add(i);
  }
  return out;
}

function easeOutBack(k: number): number {
  const c1 = 1.70158;
  const c3 = c1 + 1;
  return 1 + c3 * (k - 1) ** 3 + c1 * (k - 1) ** 2;
}
