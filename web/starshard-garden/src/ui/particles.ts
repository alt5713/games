/** Lightweight particle system for blooms: flowers, starlight sparks and rings. */
import { drawFlower, drawStar } from './draw';
import { FX } from './theme';

type Kind = 'flower' | 'spark' | 'ring';

interface Particle {
  kind: Kind;
  x: number;
  y: number;
  vx: number;
  vy: number;
  t0: number;
  life: number;
  size: number;
  color: string;
  rot: number;
  spin: number;
}

export const MAX_PARTICLES = 240;

export class Particles {
  private list: Particle[] = [];
  reduced = false;

  get count(): number {
    return this.list.length;
  }

  clear(): void {
    this.list = [];
  }

  private push(p: Particle): void {
    if (this.list.length >= MAX_PARTICLES) this.list.shift();
    this.list.push(p);
  }

  /** A flower opening on a bloomed cell, plus a few sparks. */
  bloomAt(x: number, y: number, size: number, color: string, now: number, delay = 0): void {
    this.push({ kind: 'flower', x, y, vx: 0, vy: -size * 0.01, t0: now + delay, life: 900, size, color, rot: Math.random() * 6, spin: (Math.random() - 0.5) * 0.004 });
    if (this.reduced) return;
    for (let i = 0; i < 3; i++) {
      const a = Math.random() * Math.PI * 2;
      const sp = size * (0.02 + Math.random() * 0.03);
      this.push({ kind: 'spark', x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - size * 0.02, t0: now + delay, life: 700 + Math.random() * 500, size: size * (0.18 + Math.random() * 0.15), color: FX.spark, rot: 0, spin: 0 });
    }
  }

  ring(x: number, y: number, size: number, color: string, now: number): void {
    if (this.reduced) return;
    this.push({ kind: 'ring', x, y, vx: 0, vy: 0, t0: now, life: 700, size, color, rot: 0, spin: 0 });
  }

  /** Starlight shower for big moments. */
  shower(cx: number, cy: number, spread: number, now: number, n = 26): void {
    if (this.reduced) return;
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2;
      const r = Math.random() * spread;
      this.push({ kind: 'spark', x: cx + Math.cos(a) * r, y: cy + Math.sin(a) * r, vx: (Math.random() - 0.5) * 0.6, vy: -0.4 - Math.random() * 0.9, t0: now + Math.random() * 300, life: 900 + Math.random() * 700, size: 3 + Math.random() * 5, color: Math.random() < 0.5 ? FX.spark : FX.sparkAlt, rot: 0, spin: 0 });
    }
  }

  draw(ctx: CanvasRenderingContext2D, now: number): void {
    if (!this.list.length) return;
    this.list = this.list.filter((p) => now - p.t0 < p.life);
    for (const p of this.list) {
      const age = now - p.t0;
      if (age < 0) continue;
      const k = age / p.life;
      const x = p.x + p.vx * age * 0.06;
      const y = p.y + p.vy * age * 0.06;
      ctx.globalAlpha = k < 0.7 ? 1 : Math.max(0, 1 - (k - 0.7) / 0.3);
      if (p.kind === 'flower') {
        const grow = Math.min(1, k * 3);
        drawFlower(ctx, x, y, p.size * (0.3 + 0.7 * grow), p.color, p.rot + p.spin * age);
      } else if (p.kind === 'spark') {
        ctx.fillStyle = p.color;
        drawStar(ctx, x, y, p.size * (1 - k * 0.5));
      } else {
        ctx.strokeStyle = p.color;
        ctx.lineWidth = 3 * (1 - k);
        ctx.beginPath();
        ctx.arc(x, y, p.size * (0.3 + k * 2.2), 0, Math.PI * 2);
        ctx.stroke();
      }
    }
    ctx.globalAlpha = 1;
  }
}
