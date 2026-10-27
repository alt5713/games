import Phaser from 'phaser';
import { t, detectLang } from './core/i18n';

const lang = detectLang(navigator.language);

class BootScene extends Phaser.Scene {
  constructor() {
    super('boot');
  }
  create() {
    this.add.text(270, 480, t(lang, 'app.title'), { fontSize: '40px', color: '#ffe68a' }).setOrigin(0.5);
  }
}

new Phaser.Game({
  type: Phaser.AUTO,
  parent: 'game-root',
  backgroundColor: '#0f0c24',
  scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH, width: 540, height: 960 },
  scene: [BootScene],
});
