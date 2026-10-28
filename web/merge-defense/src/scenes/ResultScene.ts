import Phaser from 'phaser';
import { app, persist } from '../app';
import { CHAPTERS } from '../core/chapters';
import { shouldShowInterstitial } from '../platform/ads';
import { services } from '../platform/services';
import { playAd } from '../ui/adModal';
import { ACHIEVEMENT_BY_ID } from '../core/achievements';
import { t, tk } from '../core/i18n';
import { Button } from '../ui/button';
import { BTN, COLORS, H, textStyle, W } from '../ui/theme';

export interface ResultData {
  win: boolean;
  chapter: number;
  wave: number;
  kills: number;
  maxTier: number;
  shards?: number;
  /** Achievement ids unlocked by this run. */
  achievements?: string[];
}

export class ResultScene extends Phaser.Scene {
  constructor() {
    super('Result');
  }

  create(data: ResultData): void {
    this.cameras.main.setBackgroundColor(COLORS.bg);
    const g = this.add.graphics();
    g.fillGradientStyle(COLORS.bgDeep, COLORS.bgDeep, data.win ? 0x3b2a8a : 0x3a1636, data.win ? 0x3b2a8a : 0x3a1636, 1).fillRect(0, 0, W, H);
    if (data.win) {
      this.add.particles(W / 2, -20, 'star', {
        x: { min: -W / 2, max: W / 2 }, speedY: { min: 80, max: 200 }, lifespan: 5000, quantity: 1, frequency: 90,
        scale: { min: 0.4, max: 1 }, tint: [0xffd166, 0xff5fa2, 0x7c8cff, 0x4fe3c1], rotate: { min: 0, max: 360 },
      });
    }
    const title = this.add.text(W / 2, 220, data.win ? t('result.win') : t('result.lose'), textStyle(44, '#ffffff', true)).setOrigin(0.5);
    title.setStroke(data.win ? '#5b3cc4' : '#5b1c3c', 10);
    title.setScale(0.5);
    this.tweens.add({ targets: title, scale: 1, duration: 500, ease: 'Back.Out' });
    const lines = [t('result.wave', { n: data.wave }), t('result.kills', { n: data.kills }), t('result.tier', { n: data.maxTier })];
    if (data.shards !== undefined) lines.push(t('result.shards', { n: data.shards }));
    lines.forEach((l, i) => this.add.text(W / 2, 310 + i * 44, l, textStyle(26, i === 3 ? '#ffd166' : COLORS.text)).setOrigin(0.5));
    (data.achievements ?? []).slice(0, 3).forEach((id, i) => {
      const a = ACHIEVEMENT_BY_ID[id];
      const txt = this.add.text(W / 2, 500 + i * 30, `★ ${t('ach.unlocked', { name: tk(`ach.${id}.name`), n: a.reward })}`, textStyle(18, '#ffe08a', true)).setOrigin(0.5).setAlpha(0);
      this.tweens.add({ targets: txt, alpha: 1, delay: 600 + i * 250, duration: 300 });
    });
    let y = 620;
    if (data.win && data.chapter + 1 < CHAPTERS.length) {
      new Button(this, W / 2, y, 320, 80, t('result.next'), () => this.scene.start('Game', { chapter: data.chapter + 1 }), { color: BTN.primary, name: 'next' });
      y += 100;
    }
    new Button(this, W / 2, y, 320, 80, t('result.retry'), () => this.scene.start('Game', { chapter: data.chapter }), { color: data.win ? COLORS.panelLight : BTN.primary, name: 'retry' });
    new Button(this, W / 2, y + 100, 320, 70, t('result.menu'), () => this.scene.start('Menu'), { name: 'menu' });
    this.maybeInterstitial();
  }

  private maybeInterstitial(): void {
    const s = app.save;
    if (!shouldShowInterstitial({ removeAds: s.purchases.removeAds, runs: s.stats.runs, adCounter: s.adCounter })) return;
    s.adCounter = 0;
    persist();
    this.time.delayedCall(900, () => void playAd(this, () => services.ads.showInterstitial('interstitial_run_end')));
  }
}
