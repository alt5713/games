import { Graphics } from 'pixi.js';
import type { StarKind } from '../core/types.ts';
import { STAR_COLORS } from './palette.ts';

export function starPoints(n: number, outer: number, inner: number, rotation = -Math.PI / 2, cx = 0, cy = 0): number[] {
  const pts: number[] = [];
  for (let i = 0; i < n * 2; i++) {
    const r = i % 2 === 0 ? outer : inner;
    const a = rotation + (i * Math.PI) / n;
    pts.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  }
  return pts;
}

export function crescentPoints(r: number): number[] {
  const d = r * 0.55;
  const r2 = r * 0.88;
  const x = (d * d + r * r - r2 * r2) / (2 * d);
  const y = Math.sqrt(Math.max(0, r * r - x * x));
  const a = Math.atan2(y, x);
  const b = Math.atan2(y, x - d);
  const pts: number[] = [];
  const steps = 24;
  for (let i = 0; i <= steps; i++) {
    const t = a + ((2 * Math.PI - 2 * a) * i) / steps;
    pts.push(Math.cos(t) * r, Math.sin(t) * r);
  }
  for (let i = 0; i <= steps; i++) {
    const t = 2 * Math.PI - b + ((2 * b - 2 * Math.PI) * i) / steps;
    pts.push(d + Math.cos(t) * r2, Math.sin(t) * r2);
  }
  return pts;
}

export function drawStar(g: Graphics, kind: StarKind, s: number): void {
  const color = STAR_COLORS[kind];
  g.circle(0, 0, s * 1.05).fill({ color, alpha: 0.12 });
  switch (kind) {
    case 'dew':
      g.poly(starPoints(4, s * 0.85, s * 0.22)).fill({ color });
      g.circle(0, 0, s * 0.16).fill({ color: 0xffffff });
      break;
    case 'crescent':
      g.poly(crescentPoints(s * 0.78)).fill({ color });
      g.rotation = -0.5;
      break;
    case 'meteor':
      for (let i = 0; i < 3; i++) {
        g.moveTo(-s * 0.2 - i * s * 0.12, s * 0.05 - i * s * 0.18)
          .lineTo(-s * 1.0 - i * s * 0.05, -s * 0.55 - i * s * 0.2)
          .stroke({ width: s * (0.13 - i * 0.03), color, alpha: 0.55 - i * 0.12, cap: 'round' });
      }
      g.poly(starPoints(5, s * 0.62, s * 0.28, -Math.PI / 2, s * 0.15, s * 0.18)).fill({ color });
      break;
    case 'twin':
      g.poly(starPoints(5, s * 0.5, s * 0.22, -Math.PI / 2, -s * 0.32, -s * 0.22)).fill({ color });
      g.poly(starPoints(5, s * 0.42, s * 0.18, -Math.PI / 2 + 0.3, s * 0.4, s * 0.3)).fill({ color, alpha: 0.9 });
      g.moveTo(-s * 0.32, -s * 0.22).lineTo(s * 0.4, s * 0.3).stroke({ width: s * 0.05, color, alpha: 0.5 });
      break;
    case 'polaris':
      g.circle(0, 0, s * 0.9).stroke({ width: s * 0.05, color: 0xfff1b8, alpha: 0.5 });
      g.poly(starPoints(4, s * 1.0, s * 0.16)).fill({ color });
      g.poly(starPoints(4, s * 0.55, s * 0.14, -Math.PI / 4)).fill({ color: 0xffe9a3 });
      g.circle(0, 0, s * 0.18).fill({ color: 0xffffff });
      break;
  }
}

export function drawFog(g: Graphics, s: number): void {
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    g.circle(Math.cos(a) * s * 0.55, Math.sin(a) * s * 0.55, s * 0.06).fill({ color: 0x8a93c0, alpha: 0.35 });
  }
}
