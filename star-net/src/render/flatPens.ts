import type { Pen, Style } from './art.ts';

export class CanvasPen implements Pen {
  alpha = 1;

  private readonly ctx: CanvasRenderingContext2D;

  constructor(ctx: CanvasRenderingContext2D) {
    this.ctx = ctx;
  }

  private paint(style: Style): void {
    const c = this.ctx;
    if (style.fill) {
      c.globalAlpha = (style.fill.alpha ?? 1) * this.alpha;
      c.fillStyle = style.fill.color;
      c.fill();
    }
    if (style.stroke) {
      const s = style.stroke;
      c.globalAlpha = (s.alpha ?? 1) * this.alpha;
      c.strokeStyle = s.color;
      c.lineWidth = s.width;
      c.lineCap = s.cap ?? 'butt';
      c.lineJoin = s.join ?? 'miter';
      c.stroke();
    }
    c.globalAlpha = 1;
  }

  poly(points: number[], closed: boolean, style: Style): void {
    const c = this.ctx;
    c.beginPath();
    c.moveTo(points[0] as number, points[1] as number);
    for (let i = 2; i < points.length; i += 2) c.lineTo(points[i] as number, points[i + 1] as number);
    if (closed) c.closePath();
    this.paint(style);
  }

  circle(x: number, y: number, r: number, style: Style): void {
    this.ctx.beginPath();
    this.ctx.arc(x, y, Math.max(0, r), 0, Math.PI * 2);
    this.paint(style);
  }

  rrect(x: number, y: number, w: number, h: number, r: number, style: Style): void {
    this.ctx.beginPath();
    this.ctx.roundRect(x, y, w, h, r);
    this.paint(style);
  }
}

const n = (v: number) => (Math.round(v * 100) / 100).toString();

function attrs(style: Style): string {
  let out = '';
  out += style.fill ? ` fill="${style.fill.color}"${style.fill.alpha !== undefined && style.fill.alpha < 1 ? ` fill-opacity="${n(style.fill.alpha)}"` : ''}` : ' fill="none"';
  if (style.stroke) {
    const s = style.stroke;
    out += ` stroke="${s.color}" stroke-width="${n(s.width)}"`;
    if (s.alpha !== undefined && s.alpha < 1) out += ` stroke-opacity="${n(s.alpha)}"`;
    if (s.cap) out += ` stroke-linecap="${s.cap}"`;
    if (s.join) out += ` stroke-linejoin="${s.join}"`;
  }
  return out;
}

export class SvgPen implements Pen {
  private parts: string[] = [];

  poly(points: number[], closed: boolean, style: Style): void {
    const pts: string[] = [];
    for (let i = 0; i < points.length; i += 2) pts.push(`${n(points[i] as number)},${n(points[i + 1] as number)}`);
    this.parts.push(`<${closed ? 'polygon' : 'polyline'} points="${pts.join(' ')}"${attrs(style)}/>`);
  }

  circle(x: number, y: number, r: number, style: Style): void {
    this.parts.push(`<circle cx="${n(x)}" cy="${n(y)}" r="${n(Math.max(0, r))}"${attrs(style)}/>`);
  }

  rrect(x: number, y: number, w: number, h: number, r: number, style: Style): void {
    this.parts.push(`<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" rx="${n(r)}"${attrs(style)}/>`);
  }

  toString(): string {
    return this.parts.join('');
  }
}
