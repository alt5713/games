import Phaser from 'phaser';
import { ENEMIES, type EnemyId } from '../core/enemies';
import { UNIT_TYPES, UNITS, type UnitType } from '../core/units';

/** Generates every texture procedurally — the game ships no image assets. */
export class BootScene extends Phaser.Scene {
  constructor() {
    super('Boot');
  }

  create(): void {
    const g = this.add.graphics();
    this.makeDots(g);
    for (const t of UNIT_TYPES) {
      this.makeUnit(g, t, false);
      this.makeUnit(g, t, true);
    }
    for (const id of Object.keys(ENEMIES) as EnemyId[]) this.makeEnemy(g, id);
    g.destroy();
    document.getElementById('boot')?.remove();
    this.scene.start('Menu');
  }

  private makeDots(g: Phaser.GameObjects.Graphics): void {
    g.clear();
    for (let r = 8; r > 0; r--) g.fillStyle(0xffffff, 0.12 + (8 - r) * 0.11).fillCircle(8, 8, r);
    g.generateTexture('dot', 16, 16);
    g.clear();
    g.fillStyle(0xffffff, 1);
    g.fillPoints(starPoints(8, 8, 8, 2.5, 4), true);
    g.generateTexture('twinkle', 16, 16);
    g.clear();
    g.fillStyle(0xffffff, 1).fillPoints(starPoints(12, 12, 11, 5, 5), true);
    g.generateTexture('star', 24, 24);
  }

  /** `neon` = cosmetic skin from the starter pack (visual only). */
  private makeUnit(g: Phaser.GameObjects.Graphics, type: UnitType, neon: boolean): void {
    const c = UNITS[type].color;
    const S = 64;
    const cx = S / 2;
    const cy = S / 2;
    g.clear();
    g.fillStyle(neon ? 0x00fff0 : c, neon ? 0.18 : 0.25).fillCircle(cx, cy, 30);
    if (neon) g.lineStyle(2, 0x00fff0, 0.8).strokeCircle(cx, cy, 30);
    g.fillStyle(neon ? 0x1a1240 : c, 1);
    g.lineStyle(3, neon ? c : 0xffffff, 1);
    switch (type) {
      case 'beat': {
        const pts = starPoints(cx, cy, 27, 12, 5);
        g.fillPoints(pts, true).strokePoints(pts, true, true);
        break;
      }
      case 'chord':
        g.fillCircle(cx, cy, 22).strokeCircle(cx, cy, 22);
        g.lineStyle(3, 0xffffff, 0.5).strokeCircle(cx, cy, 14);
        break;
      case 'tempo': {
        const pts = polyPoints(cx, cy, 23, 6, Math.PI / 6);
        g.fillPoints(pts, true).strokePoints(pts, true, true);
        break;
      }
      case 'spark': {
        const pts = [new Phaser.Math.Vector2(cx, cy - 28), new Phaser.Math.Vector2(cx + 18, cy), new Phaser.Math.Vector2(cx, cy + 28), new Phaser.Math.Vector2(cx - 18, cy)];
        g.fillPoints(pts, true).strokePoints(pts, true, true);
        break;
      }
      case 'echo':
        g.fillCircle(cx, cy, 16).strokeCircle(cx, cy, 16);
        g.lineStyle(3, c, 1);
        g.beginPath().arc(cx, cy, 23, -0.9, 0.9).strokePath();
        g.beginPath().arc(cx, cy, 23, Math.PI - 0.9, Math.PI + 0.9).strokePath();
        g.lineStyle(2, c, 0.7);
        g.beginPath().arc(cx, cy, 29, -0.6, 0.6).strokePath();
        g.beginPath().arc(cx, cy, 29, Math.PI - 0.6, Math.PI + 0.6).strokePath();
        break;
    }
    // little face
    const eye = neon ? c : 0x1b1640;
    g.fillStyle(eye, 1).fillCircle(cx - 6, cy - 2, 3).fillCircle(cx + 6, cy - 2, 3);
    g.fillStyle(0xffffff, 1).fillCircle(cx - 5, cy - 3, 1).fillCircle(cx + 7, cy - 3, 1);
    g.lineStyle(2, eye, 1).beginPath().arc(cx, cy + 3, 4, 0.2, Math.PI - 0.2).strokePath();
    g.generateTexture(neon ? `unit_${type}_neon` : `unit_${type}`, S, S);
  }

  private makeEnemy(g: Phaser.GameObjects.Graphics, id: EnemyId): void {
    const d = ENEMIES[id];
    const S = d.boss ? 96 : 56;
    const cx = S / 2;
    const cy = S / 2;
    const r = S * 0.42;
    const shape = d.shape ?? 'spiky';
    const pts: Phaser.Math.Vector2[] = [];
    if (shape === 'cymbal') {
      // round metal disc with a domed bell and ridge rings
      for (let i = 0; i < 32; i++) {
        const a = (i / 32) * Math.PI * 2;
        pts.push(new Phaser.Math.Vector2(cx + Math.cos(a) * r, cy + Math.sin(a) * r * 0.82));
      }
    } else if (shape === 'wave') {
      // wobbly sound-wave outline
      const lobes = d.boss ? 9 : 6;
      for (let i = 0; i < 48; i++) {
        const a = (i / 48) * Math.PI * 2;
        const rr = r * (0.86 + 0.14 * Math.sin(a * lobes));
        pts.push(new Phaser.Math.Vector2(cx + Math.cos(a) * rr, cy + Math.sin(a) * rr));
      }
    } else {
      const spikes = d.boss ? 22 : 14;
      for (let i = 0; i < spikes * 2; i++) {
        const a = (i / (spikes * 2)) * Math.PI * 2;
        const rr = i % 2 === 0 ? r : r * (0.78 + 0.08 * Math.sin(i * 1.7));
        pts.push(new Phaser.Math.Vector2(cx + Math.cos(a) * rr, cy + Math.sin(a) * rr));
      }
    }
    g.clear();
    g.fillStyle(d.color, 1).fillPoints(pts, true);
    g.lineStyle(2, 0x000000, 0.35).strokePoints(pts, true, true);
    if (shape === 'cymbal') {
      g.lineStyle(2, 0xffffff, 0.45).strokeEllipse(cx, cy, r * 1.5, r * 1.2).strokeEllipse(cx, cy, r * 0.9, r * 0.7);
    } else if (shape === 'wave') {
      g.lineStyle(2, 0xffffff, 0.35);
      for (const k of [0.55, 0.75]) g.beginPath().arc(cx, cy, r * k, -2.4, -0.7).strokePath();
    }
    const e = d.boss ? 9 : 6;
    g.fillStyle(0xffffff, 1).fillCircle(cx - e * 1.3, cy - e * 0.4, e).fillCircle(cx + e * 1.3, cy - e * 0.4, e);
    g.fillStyle(0x140f2b, 1).fillCircle(cx - e * 1.1, cy - e * 0.2, e * 0.5).fillCircle(cx + e * 1.5, cy - e * 0.2, e * 0.5);
    // zig-zag "noise" mouth
    g.lineStyle(2, 0x140f2b, 1).beginPath();
    const mw = e * 3;
    for (let i = 0; i <= 6; i++) {
      const x = cx - mw / 2 + (mw * i) / 6;
      const y = cy + e * 1.2 + (i % 2 === 0 ? 0 : e * 0.5);
      if (i === 0) g.moveTo(x, y);
      else g.lineTo(x, y);
    }
    g.strokePath();
    g.generateTexture(`enemy_${id}`, S, S);
  }
}

function starPoints(cx: number, cy: number, outer: number, inner: number, n: number): Phaser.Math.Vector2[] {
  const pts: Phaser.Math.Vector2[] = [];
  for (let i = 0; i < n * 2; i++) {
    const a = -Math.PI / 2 + (i * Math.PI) / n;
    const r = i % 2 === 0 ? outer : inner;
    pts.push(new Phaser.Math.Vector2(cx + Math.cos(a) * r, cy + Math.sin(a) * r));
  }
  return pts;
}

function polyPoints(cx: number, cy: number, r: number, n: number, rot: number): Phaser.Math.Vector2[] {
  return Array.from({ length: n }, (_, i) => {
    const a = rot + (i / n) * Math.PI * 2;
    return new Phaser.Math.Vector2(cx + Math.cos(a) * r, cy + Math.sin(a) * r);
  });
}
