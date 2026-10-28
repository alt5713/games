import Phaser from 'phaser';
import { app, applySettings, persist, resetSave } from '../app';
import { sfx } from '../audio/sfx';
import { t, type StringKey } from '../core/i18n';
import { Button } from '../ui/button';
import { BTN, COLORS, MIN_TOUCH, textStyle, W } from '../ui/theme';

type Toggle = 'sound' | 'music' | 'colorblind' | 'reduceMotion';

/** Language, sound, accessibility options and save reset. */
export class SettingsScene extends Phaser.Scene {
  private resetArmed = false;

  constructor() {
    super('Settings');
  }

  create(): void {
    this.resetArmed = false;
    this.cameras.main.setBackgroundColor(COLORS.bgDeep);
    new Button(this, 70, 50, 120, MIN_TOUCH, t('common.back'), () => this.scene.start('Menu'), { fontSize: 18, name: 'back' });
    this.add.text(W / 2, 50, t('menu.settings'), textStyle(30, COLORS.text, true)).setOrigin(0.5);

    this.row(0, 'settings.lang', 'settings.langDesc', t('settings.langName'), 'lang', () => {
      app.lang = app.lang === 'ko' ? 'en' : 'ko';
      this.save();
    });
    const toggles: [Toggle, StringKey, StringKey][] = [
      ['sound', 'settings.sound', 'settings.soundDesc'],
      ['music', 'settings.music', 'settings.musicDesc'],
      ['colorblind', 'settings.colorblind', 'settings.colorblindDesc'],
      ['reduceMotion', 'settings.reduceMotion', 'settings.reduceMotionDesc'],
    ];
    toggles.forEach(([key, label, desc], i) => {
      this.row(i + 1, label, desc, t(app[key] ? 'settings.on' : 'settings.off'), key, () => {
        app[key] = !app[key];
        this.save();
        if (key === 'music') sfx.unlock();
      }, app[key]);
    });

    const reset = new Button(this, W / 2, 790, 300, MIN_TOUCH, t('settings.reset'), () => {
      if (!this.resetArmed) {
        this.resetArmed = true;
        reset.setText(`${t('common.ok')}?`);
        note.setText(t('settings.resetConfirm'));
        return;
      }
      resetSave();
      this.scene.start('Menu');
    }, { fontSize: 18, color: BTN.danger, name: 'reset' });
    const note = this.add.text(W / 2, 860, '', { ...textStyle(16, '#ffe08a'), wordWrap: { width: W - 60 }, align: 'center' }).setOrigin(0.5);
  }

  private row(i: number, label: StringKey, desc: StringKey, value: string, name: string, onTap: () => void, on?: boolean): void {
    const y = 150 + i * 106;
    const g = this.add.graphics();
    g.fillStyle(COLORS.panel, 1).fillRoundedRect(20, y - 44, W - 40, 92, 14);
    this.add.text(40, y - 14, t(label), textStyle(21, COLORS.text, true)).setOrigin(0, 0.5);
    this.add.text(40, y + 18, t(desc), { ...textStyle(14, COLORS.textDim), wordWrap: { width: 290 } }).setOrigin(0, 0.5);
    const color = on === undefined ? BTN.primary : on ? BTN.teal : COLORS.panelLight;
    new Button(this, W - 112, y, 160, MIN_TOUCH, value, onTap, { fontSize: 18, color, name });
  }

  private save(): void {
    persist();
    applySettings();
    this.scene.restart();
  }
}
