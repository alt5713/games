import type { Graphics } from 'pixi.js';
import type { Pen, Style } from './art.ts';

export class PixiPen implements Pen {
  private readonly g: Graphics;

  constructor(g: Graphics) {
    this.g = g;
  }

  private paint(style: Style): void {
    if (style.fill) this.g.fill({ color: style.fill.color, alpha: style.fill.alpha ?? 1 });
    if (style.stroke) {
      const s = style.stroke;
      this.g.stroke({ color: s.color, width: s.width, alpha: s.alpha ?? 1, cap: s.cap ?? 'butt', join: s.join ?? 'miter' });
    }
  }

  poly(points: number[], closed: boolean, style: Style): void {
    if (closed) {
      this.g.poly(points, true);
    } else {
      this.g.moveTo(points[0] as number, points[1] as number);
      for (let i = 2; i < points.length; i += 2) this.g.lineTo(points[i] as number, points[i + 1] as number);
    }
    this.paint(style);
  }

  circle(x: number, y: number, r: number, style: Style): void {
    this.g.circle(x, y, r);
    this.paint(style);
  }

  rrect(x: number, y: number, w: number, h: number, r: number, style: Style): void {
    this.g.roundRect(x, y, w, h, r);
    this.paint(style);
  }
}
