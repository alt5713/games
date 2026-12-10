import type { PatternType, StarKind } from '../core/types.ts';
import { CELLS, SIZE } from '../core/types.ts';
import { PATTERN_LINE, STARS, THEME } from '../content/theme.ts';
import { cellCenter, type BoardLayout } from './layout.ts';

export interface Fill {
  color: string;
  alpha?: number;
}

export interface Stroke {
  color: string;
  width: number;
  alpha?: number;
  cap?: 'round' | 'butt';
  join?: 'round' | 'miter';
}

export interface Style {
  fill?: Fill;
  stroke?: Stroke;
}

export interface Pen {
  poly(points: number[], closed: boolean, style: Style): void;
  circle(x: number, y: number, r: number, style: Style): void;
  rrect(x: number, y: number, w: number, h: number, r: number, style: Style): void;
}

export function starPoints(n: number, outer: number, inner: number, rotation = -Math.PI / 2, cx = 0, cy = 0): number[] {
  const pts: number[] = [];
  for (let i = 0; i < n * 2; i++) {
    const r = i % 2 === 0 ? outer : inner;
    const a = rotation + (i * Math.PI) / n;
    pts.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return pts;
}

export function arcPoints(cx: number, cy: number, r: number, a0: number, a1: number, steps = 16): number[] {
  const pts: number[] = [];
  for (let i = 0; i <= steps; i++) {
    const a = a0 + ((a1 - a0) * i) / steps;
    pts.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return pts;
}

function longStarPoints(cx: number, cy: number, tall: number, wide: number, inner: number): number[] {
  const pts: number[] = [];
  for (let i = 0; i < 8; i++) {
    const a = -Math.PI / 2 + (i * Math.PI) / 4;
    const r = i % 2 === 1 ? inner : i % 4 === 0 ? tall : wide;
    pts.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return pts;
}

export function crescentPoints(r: number, cx = 0, cy = 0, rotation = 0): number[] {
  const d = r * 0.58;
  const r2 = r * 0.86;
  const x = (d * d + r * r - r2 * r2) / (2 * d);
  const y = Math.sqrt(Math.max(0, r * r - x * x));
  const a = Math.atan2(y, x);
  const b = Math.atan2(y, x - d);
  const raw: number[] = [];
  const steps = 26;
  for (let i = 0; i <= steps; i++) {
    const t = a + ((2 * Math.PI - 2 * a) * i) / steps;
    raw.push(Math.cos(t) * r, Math.sin(t) * r);
  }
  for (let i = 0; i <= steps; i++) {
    const t = 2 * Math.PI - b + ((2 * b - 2 * Math.PI) * i) / steps;
    raw.push(d + Math.cos(t) * r2, Math.sin(t) * r2);
  }
  const cos = Math.cos(rotation);
  const sin = Math.sin(rotation);
  const pts: number[] = [];
  for (let i = 0; i < raw.length; i += 2) {
    const px = raw[i] as number;
    const py = raw[i + 1] as number;
    pts.push(cx + px * cos - py * sin, cy + px * sin + py * cos);
  }
  return pts;
}

function body(pen: Pen, pts: number[], color: string, edge: string, s: number): void {
  pen.poly(pts, true, { stroke: { color: edge, width: s * 0.2, join: 'round' } });
  pen.poly(pts, true, { fill: { color }, stroke: { color, width: s * 0.1, join: 'round' } });
}

export function drawFace(pen: Pen, x: number, y: number, f: number): void {
  const c = THEME.face;
  pen.circle(x - f * 0.42, y - f * 0.08, f * 0.13, { fill: { color: c } });
  pen.circle(x + f * 0.42, y - f * 0.08, f * 0.13, { fill: { color: c } });
  pen.poly(arcPoints(x, y + f * 0.02, f * 0.3, Math.PI * 0.15, Math.PI * 0.85, 10), false, {
    stroke: { color: c, width: f * 0.11, cap: 'round', join: 'round' },
  });
}

function sparkle(pen: Pen, x: number, y: number, r: number, color: string): void {
  pen.poly(starPoints(4, r, r * 0.25, -Math.PI / 2, x, y), true, { fill: { color } });
}

export function drawGlow(pen: Pen, kind: StarKind, s: number, x = 0, y = 0, strength = 1): void {
  const glow = STARS[kind].glow;
  pen.circle(x, y, s * 1.25, { fill: { color: glow, alpha: 0.07 * strength } });
  pen.circle(x, y, s * 0.95, { fill: { color: glow, alpha: 0.1 * strength } });
}

export function drawStar(pen: Pen, kind: StarKind, s: number, x = 0, y = 0, glow = true): void {
  const look = STARS[kind];
  const { color, edge } = look;
  if (glow) drawGlow(pen, kind, s, x, y);
  switch (look.shape) {
    case 'roundStar':
      body(pen, starPoints(5, s * 0.86, s * 0.5, -Math.PI / 2, x, y + s * 0.04), color, edge, s);
      sparkle(pen, x + s * 0.78, y - s * 0.72, s * 0.2, THEME.white);
      sparkle(pen, x - s * 0.86, y - s * 0.3, s * 0.12, color);
      drawFace(pen, x, y + s * 0.1, s * 0.42);
      break;
    case 'crescent':
      body(pen, crescentPoints(s * 0.86, x + s * 0.06, y, -0.35), color, edge, s);
      sparkle(pen, x + s * 0.62, y - s * 0.55, s * 0.14, color);
      drawFace(pen, x - s * 0.42, y + s * 0.12, s * 0.3);
      break;
    case 'meteor': {
      const hx = x + s * 0.26;
      const hy = y + s * 0.26;
      const tails: [number, number, number][] = [
        [-0.3, 0.12, 1.0],
        [0, 0.15, 1.15],
        [0.3, 0.1, 0.9],
      ];
      for (const [off, w, len] of tails) {
        const ox = hx + off * s * 0.42;
        const oy = hy - off * s * 0.42;
        pen.poly([ox, oy, ox - s * len * 0.92, oy - s * len * 0.92], false, { stroke: { color: edge, width: s * (w + 0.1), cap: 'round' } });
      }
      for (const [off, w, len] of tails) {
        const ox = hx + off * s * 0.42;
        const oy = hy - off * s * 0.42;
        pen.poly([ox, oy, ox - s * len * 0.92, oy - s * len * 0.92], false, { stroke: { color, width: s * w, cap: 'round', alpha: 0.95 } });
      }
      pen.circle(hx, hy, s * 0.5, { fill: { color }, stroke: { color: edge, width: s * 0.09 } });
      drawFace(pen, hx, hy + s * 0.02, s * 0.32);
      break;
    }
    case 'twin': {
      const a = starPoints(6, s * 0.56, s * 0.34, -Math.PI / 2, x - s * 0.3, y - s * 0.26);
      const b = starPoints(6, s * 0.48, s * 0.29, -Math.PI / 2 + 0.3, x + s * 0.38, y + s * 0.34);
      pen.poly(a, true, { stroke: { color: edge, width: s * 0.2, join: 'round' } });
      pen.poly(b, true, { stroke: { color: edge, width: s * 0.2, join: 'round' } });
      pen.poly(a, true, { fill: { color }, stroke: { color, width: s * 0.1, join: 'round' } });
      pen.poly(b, true, { fill: { color }, stroke: { color, width: s * 0.1, join: 'round' } });
      drawFace(pen, x - s * 0.3, y - s * 0.22, s * 0.24);
      drawFace(pen, x + s * 0.38, y + s * 0.37, s * 0.2);
      break;
    }
    case 'longStar':
      pen.circle(x, y, s * 0.82, { stroke: { color: look.glow, width: s * 0.07, alpha: 0.75 } });
      pen.circle(x, y, s * 0.82, { stroke: { color: edge, width: s * 0.02, alpha: 0.6 } });
      body(pen, longStarPoints(x, y, s * 1.08, s * 0.62, s * 0.17), color, edge, s * 0.8);
      drawFace(pen, x, y + s * 0.04, s * 0.27);
      break;
  }
}

export function drawFog(pen: Pen, s: number, x = 0, y = 0): void {
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    pen.circle(x + Math.cos(a) * s * 0.5, y + Math.sin(a) * s * 0.5, s * 0.07, { fill: { color: THEME.cloth.fog, alpha: 0.45 } });
  }
  pen.circle(x, y, s * 0.22, { fill: { color: THEME.cloth.fog, alpha: 0.18 } });
}

export function drawHoop(pen: Pen, layout: BoardLayout): void {
  const { cx, cy, hoop } = layout;
  const w = THEME.wood;
  pen.circle(cx, cy + hoop * 0.04, hoop * 1.04, { fill: { color: THEME.black, alpha: 0.28 } });
  pen.circle(cx, cy, hoop, { fill: { color: w.base }, stroke: { color: w.line, width: Math.max(2, hoop * 0.014) } });
  pen.circle(cx, cy, hoop * 0.955, { stroke: { color: w.light, width: hoop * 0.03, alpha: 0.65 } });
  for (let i = 0; i < 6; i++) {
    const a0 = (i / 6) * Math.PI * 2 + 0.2;
    pen.poly(arcPoints(cx, cy, hoop * (0.925 + (i % 2) * 0.02), a0, a0 + 0.55, 10), false, {
      stroke: { color: w.dark, width: Math.max(1, hoop * 0.006), alpha: 0.55, cap: 'round' },
    });
  }
  pen.circle(cx, cy, hoop * 0.9, { fill: { color: w.dark }, stroke: { color: w.line, width: Math.max(2, hoop * 0.012) } });
  const bw = hoop * 0.2;
  const bh = hoop * 0.15;
  pen.rrect(cx - bw / 2, cy - hoop * 1.09, bw, bh, hoop * 0.03, { fill: { color: w.base }, stroke: { color: w.line, width: Math.max(2, hoop * 0.012) } });
  pen.rrect(cx - bw * 0.22, cy - hoop * 1.16, bw * 0.44, hoop * 0.08, hoop * 0.02, { fill: { color: w.screw }, stroke: { color: w.line, width: Math.max(1.5, hoop * 0.01) } });
  pen.circle(cx, cy - hoop * 1.015, hoop * 0.03, { fill: { color: w.screw }, stroke: { color: w.line, width: Math.max(1, hoop * 0.008) } });
}

export function drawCloth(pen: Pen, layout: BoardLayout): void {
  const { cx, cy, hoop, cell, originX, originY } = layout;
  const c = THEME.cloth;
  pen.circle(cx, cy, hoop * 0.88, { fill: { color: c.base }, stroke: { color: c.deep, width: hoop * 0.03 } });
  pen.circle(cx, cy, hoop * 0.6, { fill: { color: c.weave, alpha: 0.18 } });
  const step = cell / 3;
  for (let x = cx - hoop; x <= cx + hoop; x += step) {
    for (let y = cy - hoop; y <= cy + hoop; y += step) {
      if ((x - cx) ** 2 + (y - cy) ** 2 < (hoop * 0.84) ** 2) pen.circle(x, y, Math.max(0.8, cell * 0.012), { fill: { color: c.weave, alpha: 0.9 } });
    }
  }
  const span = cell * SIZE;
  const dash = cell * 0.06;
  const grid = { stroke: { color: c.grid, width: Math.max(1, cell * 0.014), alpha: c.gridAlpha, cap: 'round' as const } };
  for (let k = 1; k < SIZE; k++) {
    for (let d = cell * 0.08; d < span - cell * 0.08; d += dash * 2.4) {
      const e = Math.min(span, d + dash);
      pen.poly([originX + k * cell, originY + d, originX + k * cell, originY + e], false, grid);
      pen.poly([originX + d, originY + k * cell, originX + e, originY + k * cell], false, grid);
    }
  }
  for (let i = 0; i < CELLS; i++) {
    const { x, y } = cellCenter(layout, i);
    const k = cell * 0.05;
    pen.poly([x - k, y - k, x + k, y + k], false, { stroke: { color: c.grid, width: Math.max(1, cell * 0.012), alpha: 0.22 } });
    pen.poly([x + k, y - k, x - k, y + k], false, { stroke: { color: c.grid, width: Math.max(1, cell * 0.012), alpha: 0.22 } });
  }
}

export function drawLock(pen: Pen, x: number, y: number, cell: number): void {
  const t = THEME.thread;
  const r = cell * 0.44;
  pen.circle(x, y, r, { stroke: { color: t.outline, width: cell * 0.07, alpha: 0.9 } });
  for (let i = 0; i < 12; i++) {
    const a0 = (i / 12) * Math.PI * 2;
    pen.poly(arcPoints(x, y, r, a0, a0 + (Math.PI * 2) / 12 * 0.62, 4), false, { stroke: { color: t.color, width: cell * 0.04, cap: 'round' } });
  }
  const px = x + cell * 0.33;
  const py = y - cell * 0.33;
  pen.poly([px, py, px - cell * 0.17, py + cell * 0.17], false, { stroke: { color: THEME.paper.light, width: cell * 0.035, cap: 'round' } });
  pen.circle(px, py, cell * 0.075, { fill: { color: THEME.lantern.glow }, stroke: { color: t.outline, width: cell * 0.022 } });
  pen.circle(x - cell * 0.36, y + cell * 0.3, cell * 0.05, { fill: { color: t.color }, stroke: { color: t.outline, width: cell * 0.018 } });
}

export function drawFocus(pen: Pen, x: number, y: number, cell: number): void {
  pen.rrect(x - cell * 0.48, y - cell * 0.48, cell * 0.96, cell * 0.96, cell * 0.18, {
    stroke: { color: THEME.paper.light, width: Math.max(3, cell * 0.035), alpha: 0.95 },
  });
}

function stitch(pen: Pen, pts: number[], cell: number, dashed: boolean, closed = false): void {
  const w = cell * PATTERN_LINE.widthRatio;
  const o = cell * PATTERN_LINE.outlineRatio;
  const t = THEME.thread;
  pen.poly(pts, closed, { stroke: { color: t.outline, width: w + o * 2, cap: 'round', join: 'round', alpha: 0.92 } });
  if (!dashed) {
    pen.poly(pts, closed, { stroke: { color: t.color, width: w, cap: 'round', join: 'round' } });
    return;
  }
  const dash = cell * PATTERN_LINE.dashRatio;
  const gap = cell * PATTERN_LINE.gapRatio;
  const n = pts.length / 2;
  const segs = closed ? n : n - 1;
  for (let s = 0; s < segs; s++) {
    const ax = pts[s * 2] as number;
    const ay = pts[s * 2 + 1] as number;
    const bx = pts[((s + 1) % n) * 2] as number;
    const by = pts[((s + 1) % n) * 2 + 1] as number;
    const len = Math.hypot(bx - ax, by - ay);
    for (let d = 0; d < len; d += dash + gap) {
      const t0 = d / len;
      const t1 = Math.min(1, (d + dash) / len);
      pen.poly([ax + (bx - ax) * t0, ay + (by - ay) * t0, ax + (bx - ax) * t1, ay + (by - ay) * t1], false, {
        stroke: { color: t.color, width: w, cap: 'round' },
      });
    }
  }
}

function memberTiles(pen: Pen, pts: { x: number; y: number }[], cell: number): void {
  const t = THEME.thread;
  for (const q of pts) {
    pen.rrect(q.x - cell * 0.44, q.y - cell * 0.44, cell * 0.88, cell * 0.88, cell * 0.2, {
      fill: { color: t.color, alpha: 0.16 },
      stroke: { color: t.color, width: Math.max(1.5, cell * 0.022), alpha: 0.75 },
    });
  }
}

function patternLinks(type: PatternType, cells: number[]): [number, number][] {
  if (type === 'line') return cells.slice(1).map((c, i) => [cells[i] as number, c]);
  const set = new Set(cells);
  const links: [number, number][] = [];
  for (const i of cells) {
    const right = i % SIZE < SIZE - 1 ? i + 1 : -1;
    const down = i + SIZE < CELLS ? i + SIZE : -1;
    for (const j of [right, down]) if (j >= 0 && set.has(j)) links.push([i, j]);
  }
  return links;
}

function bounds(pts: { x: number; y: number }[]): { x0: number; y0: number; x1: number; y1: number } {
  const xs = pts.map((q) => q.x);
  const ys = pts.map((q) => q.y);
  return { x0: Math.min(...xs), y0: Math.min(...ys), x1: Math.max(...xs), y1: Math.max(...ys) };
}

export function drawPatternUnder(pen: Pen, type: PatternType, cells: number[], layout: BoardLayout): void {
  const cell = layout.cell;
  const pts = cells.map((i) => cellCenter(layout, i));
  if (type === 'cluster') memberTiles(pen, pts, cell);
  else for (const q of pts) pen.circle(q.x, q.y, cell * 0.42, { fill: { color: THEME.thread.color, alpha: 0.14 } });
}

export function drawPatternOver(pen: Pen, type: PatternType, cells: number[], layout: BoardLayout): void {
  const cell = layout.cell;
  const gapR = cell * 0.31;
  const t = THEME.thread;
  if (type === 'ring') {
    const { x0, y0, x1, y1 } = bounds(cells.map((i) => cellCenter(layout, i)));
    const m = cell * 0.47;
    const r = cell * 0.34;
    const frame = [
      ...arcPoints(x1 + m - r, y0 - m + r, r, -Math.PI / 2, 0, 6),
      ...arcPoints(x1 + m - r, y1 + m - r, r, 0, Math.PI / 2, 6),
      ...arcPoints(x0 - m + r, y1 + m - r, r, Math.PI / 2, Math.PI, 6),
      ...arcPoints(x0 - m + r, y0 - m + r, r, Math.PI, Math.PI * 1.5, 6),
    ];
    stitch(pen, frame, cell, true, true);
  }
  for (const [i, j] of patternLinks(type, cells)) {
    const p = cellCenter(layout, i);
    const q = cellCenter(layout, j);
    const len = Math.hypot(q.x - p.x, q.y - p.y);
    const ux = (q.x - p.x) / len;
    const uy = (q.y - p.y) / len;
    const ax = p.x + ux * gapR;
    const ay = p.y + uy * gapR;
    const bx = q.x - ux * gapR;
    const by = q.y - uy * gapR;
    stitch(pen, [ax, ay, bx, by], cell, false);
    for (const [kx, ky] of [[ax, ay], [bx, by]] as const) pen.circle(kx, ky, cell * 0.055, { fill: { color: t.color }, stroke: { color: t.outline, width: cell * 0.022 } });
  }
}

export function patternCenter(cells: number[], layout: BoardLayout): { x: number; y: number } {
  const pts = cells.map((i) => cellCenter(layout, i));
  return { x: pts.reduce((s, q) => s + q.x, 0) / pts.length, y: pts.reduce((s, q) => s + q.y, 0) / pts.length };
}

export function popupSpots(patterns: { cells: number[] }[], layout: BoardLayout): { x: number; y: number }[] {
  const spots: { x: number; y: number }[] = [];
  for (const p of patterns) {
    const c = patternCenter(p.cells, layout);
    let y = c.y;
    while (spots.some((q) => Math.abs(q.x - c.x) < layout.cell * 0.7 && Math.abs(q.y - y) < layout.cell * 0.34)) y -= layout.cell * 0.36;
    spots.push({ x: c.x, y });
  }
  return spots;
}
