import Phaser from 'phaser';
import { sfx } from '../audio/sfx';
import { COLORS, textStyle } from './theme';

export interface ButtonOpts {
  color?: number;
  textColor?: string;
  fontSize?: number;
  radius?: number;
  name?: string;
}

/** Rounded button made of a Graphics background and a Text label. */
export class Button extends Phaser.GameObjects.Container {
  private bg: Phaser.GameObjects.Graphics;
  readonly label: Phaser.GameObjects.Text;
  private enabled = true;
  private color: number;

  constructor(scene: Phaser.Scene, x: number, y: number, readonly bw: number, readonly bh: number, text: string, onClick: () => void, opts: ButtonOpts = {}) {
    super(scene, x, y);
    this.color = opts.color ?? COLORS.panelLight;
    this.bg = scene.add.graphics();
    this.label = scene.add.text(0, 0, text, textStyle(opts.fontSize ?? 22, opts.textColor ?? COLORS.text, true)).setOrigin(0.5);
    this.add([this.bg, this.label]);
    this.draw(false);
    this.setSize(bw, bh);
    if (opts.name) this.setName(opts.name);
    this.setInteractive({ useHandCursor: true });
    let armed = false;
    this.on('pointerdown', () => {
      armed = true;
      if (this.enabled) this.draw(true);
    });
    this.on('pointerout', () => {
      armed = false;
      this.draw(false);
    });
    this.on('pointerup', () => {
      this.draw(false);
      // Only a press that started on this button counts (a finger lifted after a
      // scene change or a drag must not trigger it).
      if (!armed) return;
      armed = false;
      if (!this.enabled) {
        sfx.error();
        return;
      }
      sfx.unlock();
      sfx.ui();
      onClick();
    });
    scene.add.existing(this);
  }

  private draw(pressed: boolean): void {
    if (!this.scene) return;
    const r = 14;
    this.bg.clear();
    this.bg.fillStyle(0x000000, 0.35).fillRoundedRect(-this.bw / 2, -this.bh / 2 + 4, this.bw, this.bh, r);
    const c = this.enabled ? this.color : 0x3a3660;
    this.bg.fillStyle(c, 1).fillRoundedRect(-this.bw / 2, -this.bh / 2 + (pressed ? 3 : 0), this.bw, this.bh, r);
    this.bg.lineStyle(2, 0xffffff, this.enabled ? 0.25 : 0.08).strokeRoundedRect(-this.bw / 2, -this.bh / 2 + (pressed ? 3 : 0), this.bw, this.bh, r);
    this.label.setY(pressed ? 3 : 0);
    this.label.setAlpha(this.enabled ? 1 : 0.5);
  }

  setText(text: string): this {
    this.label.setText(text);
    return this;
  }

  setEnabled(on: boolean): this {
    if (this.enabled !== on) {
      this.enabled = on;
      this.draw(false);
    }
    return this;
  }

  setColor(color: number): this {
    this.color = color;
    this.draw(false);
    return this;
  }
}

/** Tap handler that requires the press to start on the same object. */
export function onTap(obj: Phaser.GameObjects.GameObject, fn: () => void): void {
  let armed = false;
  obj.on('pointerdown', () => (armed = true));
  obj.on('pointerout', () => (armed = false));
  obj.on('pointerup', () => {
    if (!armed) return;
    armed = false;
    fn();
  });
}
