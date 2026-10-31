/**
 * Momo, the little garden keeper (original character): a round cream-coloured
 * gardener with a sprout cap, a star apron and a tiny watering can. Drawn with
 * canvas shapes only. Reacts to plays with a mood and a short speech bubble.
 */
import { MOMO } from './theme';

export type Mood = 'idle' | 'happy' | 'wow' | 'worry' | 'sleep';

export class Momo {
  mood: Mood = 'idle';
  private moodUntil = 0;
  speech = '';
  private speechUntil = 0;
  private jumpAt = -1e9;
  reducedMotion = false;
  /** Large-text setting. */
  textScale = 1;
  /** Where Momo is looking (-1..1 on each axis), eased toward the target. */
  private look = { x: 0, y: 0 };
  private lookTarget = { x: 0, y: 0 };

  /** Look toward a point given relative to Momo (e.g. the dragged shard). */
  lookAt(dx: number, dy: number): void {
    const len = Math.hypot(dx, dy);
    this.lookTarget = len < 1 ? { x: 0, y: 0 } : { x: dx / Math.max(len, 60), y: dy / Math.max(len, 60) };
  }

  get gaze(): { x: number; y: number } {
    return { ...this.look };
  }

  react(mood: Mood, speech: string, now: number, holdMs = 1600): void {
    this.mood = mood;
    this.moodUntil = mood === 'sleep' || mood === 'worry' ? Infinity : now + holdMs;
    if (speech) {
      this.speech = speech;
      this.speechUntil = now + 1900;
    }
    if (mood === 'happy' || mood === 'wow') this.jumpAt = now;
  }

  /** True while jumping or showing a speech bubble (needs full-rate frames). */
  isActive(now: number): boolean {
    return now - this.jumpAt < 600 || now < this.speechUntil;
  }

  reset(): void {
    this.mood = 'idle';
    this.moodUntil = 0;
    this.speech = '';
  }

  /** Clears a lasting mood (e.g. worry) once the danger has passed. */
  calm(): void {
    if (this.mood === 'worry') this.mood = 'idle';
  }

  draw(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, t: number, bubbleMaxW = 200): void {
    if (t > this.moodUntil) this.mood = 'idle';
    const jumpK = (t - this.jumpAt) / 520;
    let dy = 0;
    if (!this.reducedMotion) {
      dy = Math.sin(t / 600) * size * 0.025;
      if (jumpK >= 0 && jumpK < 1) dy -= Math.sin(jumpK * Math.PI) * size * 0.28;
      if (this.mood === 'sleep') dy = Math.sin(t / 1200) * size * 0.015;
    }
    this.look.x += (this.lookTarget.x - this.look.x) * 0.2;
    this.look.y += (this.lookTarget.y - this.look.y) * 0.2;
    drawMomo(ctx, x, y + dy, size, this.mood, t, this.look);
    if (t < this.speechUntil && this.speech) drawBubble(ctx, x + size * 0.45, y - size * 0.85 + dy, this.speech, size * this.textScale, bubbleMaxW);
  }
}

export function drawMomo(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, mood: Mood, t: number, look = { x: 0, y: 0 }): void {
  const lx = look.x * 2.2;
  const ly = look.y * 1.8;
  const s = size / 100;
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(s, s);
  // shadow
  ctx.fillStyle = MOMO.shadow;
  ctx.beginPath();
  ctx.ellipse(0, 44, 30, 7, 0, 0, Math.PI * 2);
  ctx.fill();
  // feet
  ctx.fillStyle = MOMO.feet;
  for (const fx of [-13, 13]) {
    ctx.beginPath();
    ctx.ellipse(fx, 40, 9, 6, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  // body
  const body = ctx.createRadialGradient(-10, -6, 6, 0, 6, 46);
  body.addColorStop(0, MOMO.bodyLight);
  body.addColorStop(1, MOMO.bodyDark);
  ctx.fillStyle = body;
  ctx.beginPath();
  ctx.ellipse(0, 8, 36, 34, 0, 0, Math.PI * 2);
  ctx.fill();
  // apron
  ctx.fillStyle = MOMO.apron;
  ctx.beginPath();
  ctx.moveTo(-20, 16);
  ctx.quadraticCurveTo(0, 12, 20, 16);
  ctx.lineTo(16, 38);
  ctx.quadraticCurveTo(0, 44, -16, 38);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = MOMO.apronStar;
  star5(ctx, 0, 28, 6);
  // watering can (right hand)
  ctx.fillStyle = MOMO.can;
  ctx.beginPath();
  ctx.roundRect(28, 14, 16, 13, 3);
  ctx.fill();
  ctx.strokeStyle = MOMO.can;
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(44, 18);
  ctx.lineTo(54, 10);
  ctx.stroke();
  // arms
  ctx.fillStyle = MOMO.bodyDark;
  ctx.beginPath();
  ctx.ellipse(28, 18, 7, 6, 0, 0, Math.PI * 2);
  ctx.ellipse(-31, 16, 7, 6, 0, 0, Math.PI * 2);
  ctx.fill();
  // sprout cap
  ctx.fillStyle = MOMO.cap;
  ctx.beginPath();
  ctx.ellipse(0, -22, 30, 12, 0, Math.PI, 0);
  ctx.fill();
  ctx.strokeStyle = MOMO.capStem;
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(0, -32);
  ctx.quadraticCurveTo(2, -42, 0, -48);
  ctx.stroke();
  const sway = Math.sin(t / 700) * 0.15;
  ctx.fillStyle = MOMO.leaf;
  for (const dir of [-1, 1]) {
    ctx.save();
    ctx.translate(0, -47);
    ctx.rotate(dir * (0.7 + sway));
    ctx.beginPath();
    ctx.ellipse(0, -9, 6, 11, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }
  // face
  ctx.fillStyle = MOMO.cheek;
  ctx.globalAlpha = 0.8;
  ctx.beginPath();
  ctx.ellipse(-17, 6, 6, 4, 0, 0, Math.PI * 2);
  ctx.ellipse(17, 6, 6, 4, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.globalAlpha = 1;
  ctx.fillStyle = MOMO.face;
  ctx.strokeStyle = MOMO.face;
  ctx.lineWidth = 2.6;
  ctx.lineCap = 'round';
  const blink = mood === 'idle' && Math.floor(t / 180) % 22 === 0;
  if (mood === 'sleep' || blink) {
    for (const ex of [-11, 11]) {
      ctx.beginPath();
      ctx.arc(ex, -3, 4, 0.15 * Math.PI, 0.85 * Math.PI);
      ctx.stroke();
    }
  } else if (mood === 'happy') {
    for (const ex of [-11, 11]) {
      ctx.beginPath();
      ctx.arc(ex, -1, 4, 1.15 * Math.PI, 1.85 * Math.PI);
      ctx.stroke();
    }
  } else if (mood === 'wow') {
    ctx.fillStyle = MOMO.wowEye;
    star5(ctx, -11, -3, 6);
    star5(ctx, 11, -3, 6);
    ctx.fillStyle = MOMO.face;
  } else {
    for (const ex of [-11, 11]) {
      ctx.beginPath();
      ctx.ellipse(ex + lx, -3 + ly, 3.4, 4.4, 0, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.fillStyle = MOMO.eyeShine;
    ctx.beginPath();
    ctx.arc(-10 + lx, -4.5 + ly, 1.2, 0, Math.PI * 2);
    ctx.arc(12 + lx, -4.5 + ly, 1.2, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = MOMO.face;
  }
  // mouth
  ctx.beginPath();
  if (mood === 'worry') {
    ctx.arc(0, 12, 4, 1.15 * Math.PI, 1.85 * Math.PI);
    ctx.stroke();
    ctx.fillStyle = MOMO.tear;
    ctx.beginPath();
    ctx.ellipse(24, -10, 3, 5, 0, 0, Math.PI * 2);
    ctx.fill();
  } else if (mood === 'wow') {
    ctx.ellipse(0, 9, 3.5, 4.5, 0, 0, Math.PI * 2);
    ctx.fill();
  } else if (mood === 'sleep') {
    ctx.arc(0, 8, 2.5, 0, Math.PI * 2);
    ctx.stroke();
    ctx.fillStyle = MOMO.zzz;
    ctx.font = '700 14px system-ui, sans-serif';
    ctx.fillText('z', 26, -26 - (t / 60) % 8);
    ctx.font = '700 10px system-ui, sans-serif';
    ctx.fillText('z', 36, -38 - (t / 70) % 8);
  } else {
    ctx.arc(0, 5, 5, 0.15 * Math.PI, 0.85 * Math.PI);
    ctx.stroke();
  }
  ctx.restore();
}

function star5(ctx: CanvasRenderingContext2D, x: number, y: number, r: number): void {
  ctx.beginPath();
  for (let i = 0; i < 10; i++) {
    const a = -Math.PI / 2 + (Math.PI / 5) * i;
    const rr = i % 2 === 0 ? r : r * 0.45;
    ctx.lineTo(x + rr * Math.cos(a), y + rr * Math.sin(a));
  }
  ctx.closePath();
  ctx.fill();
}

function drawBubble(ctx: CanvasRenderingContext2D, x: number, y: number, text: string, size: number, maxW: number): void {
  const fs = Math.max(12, Math.round(size * 0.2));
  ctx.font = `700 ${fs}px system-ui, sans-serif`;
  const w = Math.min(maxW, ctx.measureText(text).width + 18);
  const h = fs + 14;
  ctx.fillStyle = MOMO.bubble;
  ctx.beginPath();
  ctx.roundRect(x, y - h, w, h, 10);
  ctx.moveTo(x + 10, y);
  ctx.lineTo(x + 4, y + 8);
  ctx.lineTo(x + 20, y);
  ctx.fill();
  ctx.fillStyle = MOMO.face;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, x + 9, y - h / 2, w - 18);
}
