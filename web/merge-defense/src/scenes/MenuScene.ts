import Phaser from 'phaser';
import { app, applySettings, persist } from '../app';
import { sfx } from '../audio/sfx';
import { CHAPTERS } from '../core/chapters';
import { isChapterUnlocked } from '../core/save';
import { t, tk } from '../core/i18n';
import { Button } from '../ui/button';
import { COLORS, H, textStyle, W } from '../ui/theme';

/** Chapter button rows (also used by e2e tests: chapter i is at y = CHAPTER_Y0 + i * CHAPTER_GAP). */
export const CHAPTER_Y0 = 296;
export const CHAPTER_GAP = 86;

export class MenuScene extends Phaser.Scene {
  constructor() {
    super('Menu');
  }

  create(): void {
    applySettings();
    this.cameras.main.setBackgroundColor(COLORS.bg);
    this.drawSky();
    const title = this.add.text(W / 2, 128, t('app.title'), textStyle(56, '#ffffff', true)).setOrigin(0.5);
    title.setStroke('#5b3cc4', 10);
    if (title.width > W - 40) title.setScale((W - 40) / title.width);
    this.tweens.add({ targets: title, y: 136, duration: 1800, yoyo: true, repeat: -1, ease: 'Sine.InOut' });
    this.add.text(W / 2, 192, t('app.subtitle'), textStyle(20, COLORS.textDim)).setOrigin(0.5);
    this.buildChapters(CHAPTER_Y0);
    this.buildFooterButtons();
    this.add.text(W / 2, H - 58, t('app.disclaimer'), { ...textStyle(14, COLORS.textDim), wordWrap: { width: W - 60 }, align: 'center' }).setOrigin(0.5);
    this.add.text(W / 2, H - 24, t('app.company'), textStyle(13, '#6f69a8')).setOrigin(0.5);
    this.saveNotice();
  }

  /** Tell the player once when a damaged or edited save was replaced at startup. */
  private saveNotice(): void {
    const st = app.loadStatus;
    if (st !== 'restoredBackup' && st !== 'tampered' && st !== 'corrupt') return;
    app.loadStatus = 'ok';
    const msg = this.add.text(W / 2, 290, t(st === 'restoredBackup' ? 'save.restored' : 'save.reset'), {
      ...textStyle(16, '#ffe08a', true), wordWrap: { width: W - 60 }, align: 'center', backgroundColor: '#3a1636', padding: { x: 12, y: 8 },
    }).setOrigin(0.5).setDepth(50);
    this.tweens.add({ targets: msg, alpha: 0, delay: 5000, duration: 800, onComplete: () => msg.destroy() });
  }

  protected drawSky(): void {
    const g = this.add.graphics();
    g.fillGradientStyle(COLORS.bgDeep, COLORS.bgDeep, 0x2a1f6b, 0x2a1f6b, 1).fillRect(0, 0, W, H);
    const rnd = new Phaser.Math.RandomDataGenerator(['menu']);
    for (let i = 0; i < 70; i++) {
      const s = this.add.image(rnd.between(0, W), rnd.between(0, H), 'twinkle').setAlpha(0.2 + rnd.frac() * 0.6).setScale(0.3 + rnd.frac() * 0.7);
      this.tweens.add({ targets: s, alpha: 0.05, duration: 900 + rnd.between(0, 2000), yoyo: true, repeat: -1 });
    }
    // a winding star road across the title screen
    const road = this.add.graphics();
    road.lineStyle(26, COLORS.road, 0.9);
    const curve = new Phaser.Curves.Spline([-20, 760, 140, 690, 300, 740, 420, 650, 560, 700]);
    curve.draw(road, 64);
    road.lineStyle(3, COLORS.roadGlow, 0.7);
    curve.draw(road, 64);
  }

  protected isUnlocked(index: number): boolean {
    return app.debug || isChapterUnlocked(app.save, index);
  }

  protected chapterSubtitle(index: number): string {
    const c = app.save.chapters[index];
    if (c.cleared) return `★ ${t('menu.cleared')} · ${t('menu.best', { n: c.bestWave })}`;
    return c.bestWave > 0 ? t('menu.best', { n: c.bestWave }) : '';
  }

  private buildChapters(y0: number): void {
    CHAPTERS.forEach((ch, i) => {
      const unlocked = this.isUnlocked(i);
      const label = `${t('menu.chapter', { n: i + 1 })} · ${tk(`chapter.${ch.id}`)}`;
      const y = y0 + i * CHAPTER_GAP;
      const b = new Button(this, W / 2, y, 420, 76, label, () => this.startChapter(i), {
        color: [0x6b4dff, 0xd94f8c, 0x2bb59a, 0x2f7fd1][i], fontSize: 24, name: `chapter-${i}`,
      });
      b.setEnabled(unlocked);
      const sub = unlocked ? this.chapterSubtitle(i) : t('menu.locked');
      if (sub) this.add.text(W / 2, y + 24, sub, textStyle(14, '#e8e4ff')).setOrigin(0.5);
      if (sub) b.label.setY(-10);
    });
  }

  protected buildFooterButtons(): void {
    const badge = app.save.purchases.starterPack ? `   ★ ${t('shop.badge')}` : '';
    this.add.text(W / 2, 236, `✦ ${t('menu.shards', { n: app.save.shards })}${badge}`, textStyle(20, '#ffd166', true)).setOrigin(0.5);
    new Button(this, 175, 646, 250, 70, `✦ ${t('menu.meta')}`, () => this.scene.start('Meta'), { color: 0x3d3590, fontSize: 22, name: 'meta' });
    new Button(this, 405, 646, 170, 70, t('menu.shop'), () => this.scene.start('Shop'), { color: 0x3d3590, fontSize: 22, name: 'shop' });
    this.settingsRow(740);
  }

  protected settingsRow(y: number): void {
    const lang = new Button(this, 110, y, 170, 56, t('settings.langName'), () => {
      app.lang = app.lang === 'ko' ? 'en' : 'ko';
      this.persist();
      this.scene.restart();
    }, { fontSize: 18, name: 'lang' });
    const snd = new Button(this, 270, y, 140, 56, '', () => {
      app.sound = !app.sound;
      this.persist();
      applySettings();
      snd.setText(`${t('settings.sound')} ${app.sound ? '♪' : '×'}`);
    }, { fontSize: 18, name: 'sound' });
    snd.setText(`${t('settings.sound')} ${app.sound ? '♪' : '×'}`);
    const mus = new Button(this, 430, y, 140, 56, '', () => {
      app.music = !app.music;
      this.persist();
      applySettings();
      sfx.unlock();
      mus.setText(`${t('settings.music')} ${app.music ? '♪' : '×'}`);
    }, { fontSize: 18, name: 'music' });
    mus.setText(`${t('settings.music')} ${app.music ? '♪' : '×'}`);
    void lang;
  }

  protected persist(): void {
    persist();
  }

  protected startChapter(i: number): void {
    sfx.unlock();
    this.scene.start('Game', { chapter: i });
  }
}
