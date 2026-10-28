import Phaser from 'phaser';
import { app } from '../app';
import { ACHIEVEMENTS, statsOf } from '../core/achievements';
import { t, tk } from '../core/i18n';
import { Button } from '../ui/button';
import { COLORS, MIN_TOUCH, textStyle, W } from '../ui/theme';

/** List of the 10 achievements with progress. Rewards are paid automatically on unlock. */
export class AchievementsScene extends Phaser.Scene {
  constructor() {
    super('Achievements');
  }

  create(): void {
    this.cameras.main.setBackgroundColor(COLORS.bgDeep);
    new Button(this, 70, 50, 120, MIN_TOUCH, t('common.back'), () => this.scene.start('Menu'), { fontSize: 18, name: 'back' });
    this.add.text(W / 2, 50, t('ach.title'), textStyle(30, COLORS.text, true)).setOrigin(0.5);
    const stats = statsOf(app.save);
    const done = new Set(app.save.achievements);
    this.add.text(W - 30, 50, `${done.size}/${ACHIEVEMENTS.length}`, textStyle(20, '#ffd166', true)).setOrigin(1, 0.5);
    const g = this.add.graphics();
    ACHIEVEMENTS.forEach((a, i) => {
      const y = 112 + i * 82;
      const got = done.has(a.id);
      const prog = Math.min(a.target, a.progress(stats));
      g.fillStyle(got ? 0x2d2870 : COLORS.panel, 1).fillRoundedRect(20, y, W - 40, 72, 14);
      g.lineStyle(2, got ? COLORS.accent : 0x3a3660, got ? 0.9 : 0.6).strokeRoundedRect(20, y, W - 40, 72, 14);
      this.add.text(48, y + 36, got ? '★' : '☆', textStyle(28, got ? '#ffd166' : COLORS.textFaint, true)).setOrigin(0.5);
      this.add.text(76, y + 22, tk(`ach.${a.id}.name`), textStyle(20, COLORS.text, true)).setOrigin(0, 0.5);
      this.add.text(76, y + 50, tk(`ach.${a.id}.desc`), textStyle(15, COLORS.textDim)).setOrigin(0, 0.5);
      this.add.text(W - 40, y + 22, `✦${a.reward}`, textStyle(18, '#ffd166', true)).setOrigin(1, 0.5);
      // progress bar (text label too, so it does not rely on color)
      const bw = 110;
      g.fillStyle(0x000000, 0.4).fillRoundedRect(W - 40 - bw, y + 44, bw, 10, 5);
      g.fillStyle(got ? COLORS.accent : COLORS.good, 1).fillRoundedRect(W - 40 - bw, y + 44, Math.max(4, bw * (prog / a.target)), 10, 5);
      this.add.text(W - 46 - bw, y + 49, t('ach.progress', { n: prog, max: a.target }), textStyle(13, COLORS.textDim)).setOrigin(1, 0.5);
    });
  }
}
