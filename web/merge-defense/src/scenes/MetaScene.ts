import Phaser from 'phaser';
import { app, persist, resetSave } from '../app';
import { sfx } from '../audio/sfx';
import { t, tk } from '../core/i18n';
import { buyMeta, canBuyMeta, META_BY_ID, META_NODES, metaCost, metaLevel } from '../core/meta';
import { Button } from '../ui/button';
import { COLORS, H, textStyle, W } from '../ui/theme';

/** Permanent upgrade tree drawn as a constellation. */
export class MetaScene extends Phaser.Scene {
  private selected = META_NODES[0].id;
  private lines!: Phaser.GameObjects.Graphics;
  private nodes = new Map<string, { g: Phaser.GameObjects.Graphics; lvl: Phaser.GameObjects.Text }>();
  private shardsText!: Phaser.GameObjects.Text;
  private nameText!: Phaser.GameObjects.Text;
  private descText!: Phaser.GameObjects.Text;
  private infoText!: Phaser.GameObjects.Text;
  private buyBtn!: Button;
  private resetArmed = false;

  constructor() {
    super('Meta');
  }

  create(): void {
    this.nodes = new Map();
    this.resetArmed = false;
    this.cameras.main.setBackgroundColor(COLORS.bgDeep);
    const rnd = new Phaser.Math.RandomDataGenerator(['meta']);
    for (let i = 0; i < 80; i++) this.add.image(rnd.between(0, W), rnd.between(0, H), 'twinkle').setAlpha(0.1 + rnd.frac() * 0.4).setScale(0.2 + rnd.frac() * 0.5);
    new Button(this, 70, 50, 110, 50, t('common.back'), () => this.scene.start('Menu'), { fontSize: 18, name: 'back' });
    this.add.text(W / 2, 50, t('meta.title'), textStyle(30, COLORS.text, true)).setOrigin(0.5);
    this.shardsText = this.add.text(W / 2, 120, '', textStyle(24, '#ffd166', true)).setOrigin(0.5);
    this.lines = this.add.graphics();
    for (const n of META_NODES) {
      const g = this.add.graphics();
      const lvl = this.add.text(n.x, n.y + 46, '', textStyle(14, COLORS.textDim)).setOrigin(0.5).setDepth(2).setStroke('#0b0920', 5);
      this.add.text(n.x, n.y + 64, tk(`meta.${n.id}.name`), textStyle(14, COLORS.text)).setOrigin(0.5).setDepth(2).setStroke('#0b0920', 5);
      const hit = this.add.zone(n.x, n.y, 90, 90).setInteractive({ useHandCursor: true }).setName(`node-${n.id}`);
      hit.on('pointerup', () => {
        sfx.unlock();
        sfx.ui();
        this.selected = n.id;
        this.refresh();
      });
      this.nodes.set(n.id, { g, lvl });
    }
    const panel = this.add.graphics();
    panel.fillStyle(COLORS.panel, 0.95).fillRoundedRect(20, 712, W - 40, 170, 18);
    panel.lineStyle(2, COLORS.roadGlow, 0.5).strokeRoundedRect(20, 712, W - 40, 170, 18);
    this.nameText = this.add.text(44, 740, '', textStyle(24, COLORS.text, true));
    this.descText = this.add.text(44, 778, '', textStyle(18, COLORS.textDim));
    this.infoText = this.add.text(44, 812, '', textStyle(16, '#c9c1ff'));
    this.buyBtn = new Button(this, 400, 840, 190, 60, '', () => this.buy(), { color: 0x6b4dff, fontSize: 20, name: 'buy' });
    const reset = new Button(this, W / 2, 920, 220, 44, t('settings.reset'), () => {
      if (!this.resetArmed) {
        this.resetArmed = true;
        reset.setText(t('common.ok') + '?');
        this.infoText.setText(t('settings.resetConfirm'));
        return;
      }
      resetSave();
      this.scene.restart();
    }, { fontSize: 14, color: 0x4a2340, name: 'reset' });
    this.refresh();
  }

  private buy(): void {
    if (buyMeta(app.save, this.selected)) {
      persist();
      sfx.merge(metaLevel(app.save, this.selected) + 1);
      const n = META_BY_ID[this.selected];
      const fx = this.add.particles(n.x, n.y, 'star', { speed: { min: 60, max: 160 }, lifespan: 600, scale: { start: 0.6, end: 0 }, tint: 0xffd166, emitting: false });
      fx.explode(20);
      this.time.delayedCall(800, () => fx.destroy());
    } else sfx.error();
    this.refresh();
  }

  private refresh(): void {
    const s = app.save;
    this.shardsText.setText(`✦ ${t('menu.shards', { n: s.shards })}`);
    this.lines.clear();
    for (const n of META_NODES) {
      if (!n.requires) continue;
      const p = META_BY_ID[n.requires];
      const lit = metaLevel(s, n.requires) > 0;
      const a = Math.atan2(n.y - p.y, n.x - p.x);
      const r = 36;
      this.lines.lineStyle(lit ? 4 : 2, lit ? 0xffd166 : 0x4a4380, lit ? 0.8 : 0.6)
        .lineBetween(p.x + Math.cos(a) * r, p.y + Math.sin(a) * r, n.x - Math.cos(a) * r, n.y - Math.sin(a) * r);
    }
    for (const n of META_NODES) {
      const v = this.nodes.get(n.id)!;
      const lvl = metaLevel(s, n.id);
      const avail = !n.requires || metaLevel(s, n.requires) > 0;
      const maxed = lvl >= n.maxLevel;
      v.g.clear();
      const col = maxed ? 0xffd166 : lvl > 0 ? 0x9f8bff : avail ? 0x4b42a8 : 0x2a2550;
      if (n.id === this.selected) v.g.lineStyle(4, 0xffffff, 0.9).strokeCircle(n.x, n.y, 40);
      v.g.fillStyle(col, 1).fillCircle(n.x, n.y, 32);
      v.g.lineStyle(2, 0xffffff, avail ? 0.5 : 0.15).strokeCircle(n.x, n.y, 32);
      v.g.fillStyle(0xffffff, avail ? 0.95 : 0.3);
      v.g.fillPoints(star(n.x, n.y, 14, 6), true);
      v.lvl.setText(t('meta.level', { n: lvl, max: n.maxLevel }));
    }
    const n = META_BY_ID[this.selected];
    this.nameText.setText(tk(`meta.${n.id}.name`));
    this.descText.setText(tk(`meta.${n.id}.desc`));
    const cost = metaCost(s, n.id);
    const locked = n.requires && metaLevel(s, n.requires) < 1;
    if (!this.resetArmed) {
      this.infoText.setText(locked ? t('meta.needs', { name: tk(`meta.${n.requires}.name`) }) : t('meta.level', { n: metaLevel(s, n.id), max: n.maxLevel }));
    }
    this.buyBtn.setText(cost === null ? t('meta.max') : `✦ ${cost}`);
    this.buyBtn.setEnabled(canBuyMeta(s, n.id));
  }
}

function star(cx: number, cy: number, r: number, ri: number): Phaser.Math.Vector2[] {
  return Array.from({ length: 10 }, (_, i) => {
    const a = -Math.PI / 2 + (i * Math.PI) / 5;
    const rr = i % 2 === 0 ? r : ri;
    return new Phaser.Math.Vector2(cx + Math.cos(a) * rr, cy + Math.sin(a) * rr);
  });
}
