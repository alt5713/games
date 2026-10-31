/** Canvas drawing primitives: hex paths, gem tiles (cached sprites), colour-blind glyphs, flowers. */
import { FX, GEM, GEM_DARK, GEM_LIGHT, GLYPH_INK } from './theme';

const SQRT3 = Math.sqrt(3);

export function hexPath(ctx: CanvasRenderingContext2D, x: number, y: number, r: number, flat = false): void {
  ctx.beginPath();
  for (let i = 0; i < 6; i++) {
    const a = (Math.PI / 180) * (60 * i - (flat ? 0 : 30));
    const px = x + r * Math.cos(a);
    const py = y + r * Math.sin(a);
    if (i === 0) ctx.moveTo(px, py);
    else ctx.lineTo(px, py);
  }
  ctx.closePath();
}

/** Small shape drawn inside each gem so colours can be told apart without hue (colour-blind aid). */
export function glyphPath(ctx: CanvasRenderingContext2D, color: number, x: number, y: number, s: number): void {
  ctx.beginPath();
  switch (color) {
    case 1: // circle
      ctx.arc(x, y, s * 0.8, 0, Math.PI * 2);
      break;
    case 2: // triangle
      ctx.moveTo(x, y - s);
      ctx.lineTo(x + s * 0.95, y + s * 0.7);
      ctx.lineTo(x - s * 0.95, y + s * 0.7);
      ctx.closePath();
      break;
    case 3: // diamond
      ctx.moveTo(x, y - s);
      ctx.lineTo(x + s * 0.75, y);
      ctx.lineTo(x, y + s);
      ctx.lineTo(x - s * 0.75, y);
      ctx.closePath();
      break;
    case 4: // four-point sparkle
      for (let i = 0; i < 8; i++) {
        const a = (Math.PI / 4) * i - Math.PI / 2;
        const rr = i % 2 === 0 ? s * 1.05 : s * 0.35;
        const px = x + rr * Math.cos(a);
        const py = y + rr * Math.sin(a);
        if (i === 0) ctx.moveTo(px, py);
        else ctx.lineTo(px, py);
      }
      ctx.closePath();
      break;
    default: // ring
      ctx.arc(x, y, s * 0.85, 0, Math.PI * 2);
      ctx.moveTo(x + s * 0.45, y);
      ctx.arc(x, y, s * 0.45, 0, Math.PI * 2, true);
  }
}

const spriteCache = new Map<string, HTMLCanvasElement>();

/** A pastel gem hex tile, rendered once per (colour, size, glyph, dpr) and cached. */
export function gemSprite(color: number, r: number, glyph: boolean, dpr: number): HTMLCanvasElement {
  const key = `${color}|${Math.round(r * 10)}|${glyph ? 1 : 0}|${dpr}`;
  const hit = spriteCache.get(key);
  if (hit) return hit;
  if (spriteCache.size > 200) spriteCache.clear();
  const pad = 2;
  const w = Math.ceil((SQRT3 * r + pad * 2) * dpr);
  const h = Math.ceil((2 * r + pad * 2) * dpr);
  const cv = document.createElement('canvas');
  cv.width = w;
  cv.height = h;
  const ctx = cv.getContext('2d')!;
  ctx.scale(dpr, dpr);
  const cx = w / dpr / 2;
  const cy = h / dpr / 2;
  const base = GEM[color];
  const dark = GEM_DARK[color];
  const rr = r * 0.94;
  hexPath(ctx, cx, cy, rr);
  const g = ctx.createLinearGradient(cx - rr, cy - rr, cx + rr, cy + rr);
  g.addColorStop(0, GEM_LIGHT[color]);
  g.addColorStop(0.3, base);
  g.addColorStop(1, dark);
  ctx.fillStyle = g;
  ctx.fill();
  // inner facet
  hexPath(ctx, cx, cy - rr * 0.06, rr * 0.62);
  ctx.fillStyle = 'rgba(255,255,255,0.28)';
  ctx.fill();
  // rim
  hexPath(ctx, cx, cy, rr);
  ctx.lineWidth = Math.max(1, r * 0.08);
  ctx.strokeStyle = 'rgba(255,255,255,0.75)';
  ctx.stroke();
  // star-shard sparkle (a tiny four-point star, the game's motif)
  ctx.fillStyle = 'rgba(255,255,255,0.92)';
  drawStar(ctx, cx - rr * 0.36, cy - rr * 0.4, Math.max(1.4, r * 0.2));
  if (glyph) {
    glyphPath(ctx, color, cx, cy + rr * 0.04, rr * 0.3);
    ctx.fillStyle = GLYPH_INK;
    ctx.fill('evenodd');
  }
  spriteCache.set(key, cv);
  return cv;
}

export function drawGem(ctx: CanvasRenderingContext2D, color: number, x: number, y: number, r: number, glyph: boolean, dpr: number, alpha = 1): void {
  const sp = gemSprite(color, r, glyph, dpr);
  const w = sp.width / dpr;
  const h = sp.height / dpr;
  if (alpha !== 1) ctx.globalAlpha = alpha;
  ctx.drawImage(sp, x - w / 2, y - h / 2, w, h);
  if (alpha !== 1) ctx.globalAlpha = 1;
}

/** Five-petal flower used for bloom effects and decoration. */
export function drawFlower(ctx: CanvasRenderingContext2D, x: number, y: number, r: number, color: string, rot = 0): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(rot);
  ctx.fillStyle = color;
  for (let i = 0; i < 5; i++) {
    ctx.rotate((Math.PI * 2) / 5);
    ctx.beginPath();
    ctx.ellipse(0, -r * 0.55, r * 0.32, r * 0.55, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.fillStyle = FX.flowerCenter;
  ctx.beginPath();
  ctx.arc(0, 0, r * 0.28, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
}

export function drawStar(ctx: CanvasRenderingContext2D, x: number, y: number, r: number): void {
  ctx.beginPath();
  for (let i = 0; i < 8; i++) {
    const a = (Math.PI / 4) * i;
    const rr = i % 2 === 0 ? r : r * 0.3;
    ctx.lineTo(x + rr * Math.cos(a), y + rr * Math.sin(a));
  }
  ctx.closePath();
  ctx.fill();
}

/**
 * Tutorial hand: a rounded fingertip that presses on the shard, glides to the target
 * and lifts, on a 1.9 s loop. With reduced motion it rests on the shard and pulses.
 */
export function drawFingerGuide(
  ctx: CanvasRenderingContext2D,
  from: { x: number; y: number },
  to: { x: number; y: number },
  cell: number,
  now: number,
  reduced: boolean,
): void {
  const cycle = 1900;
  const k = reduced ? 0.05 : (now % cycle) / cycle;
  const ease = (x: number) => (x < 0.5 ? 2 * x * x : 1 - (-2 * x + 2) ** 2 / 2);
  let m = 0;
  let press = 0;
  let alpha = 1;
  if (k < 0.15) press = k / 0.15;
  else if (k < 0.7) {
    press = 1;
    m = ease((k - 0.15) / 0.55);
  } else if (k < 0.85) {
    press = 1 - (k - 0.7) / 0.15;
    m = 1;
  } else {
    m = 1;
    alpha = 1 - (k - 0.85) / 0.15;
  }
  if (reduced) alpha = 0.75 + 0.25 * Math.sin(now / 400);
  const x = from.x + (to.x - from.x) * m;
  const y = from.y + (to.y - from.y) * m;
  const s = Math.max(18, cell * 1.25);
  ctx.save();
  ctx.globalAlpha = alpha;
  // touch ripple
  ctx.strokeStyle = FX.finger;
  ctx.lineWidth = 2;
  ctx.globalAlpha = alpha * 0.6 * press;
  ctx.beginPath();
  ctx.arc(x, y, s * (0.45 + 0.25 * press), 0, Math.PI * 2);
  ctx.stroke();
  ctx.globalAlpha = alpha;
  // finger: a tilted rounded bar with a fingertip at (x, y)
  ctx.translate(x, y + s * 0.1 * press);
  ctx.rotate(-0.35);
  ctx.fillStyle = FX.finger;
  ctx.strokeStyle = FX.textOutline;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.roundRect(-s * 0.22, -s * 0.1, s * 0.44, s * 1.15, s * 0.22);
  ctx.fill();
  ctx.stroke();
  ctx.beginPath();
  ctx.roundRect(-s * 0.12, s * 0.02, s * 0.24, s * 0.22, s * 0.08);
  ctx.strokeStyle = FX.textOutline;
  ctx.lineWidth = 1.2;
  ctx.stroke();
  ctx.restore();
}
