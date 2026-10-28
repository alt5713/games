import Phaser from 'phaser';
import { app } from './app';
import { t } from './core/i18n';
import { AchievementsScene } from './scenes/AchievementsScene';
import { BootScene } from './scenes/BootScene';
import { GameScene } from './scenes/GameScene';
import { MenuScene } from './scenes/MenuScene';
import { MetaScene } from './scenes/MetaScene';
import { ResultScene } from './scenes/ResultScene';
import { SettingsScene } from './scenes/SettingsScene';
import { ShopScene } from './scenes/ShopScene';
import { needsRotateHint } from './ui/orientation';
import { H, W } from './ui/theme';

const game = new Phaser.Game({
  type: Phaser.AUTO,
  parent: 'game',
  width: W,
  height: H,
  backgroundColor: '#120f2e',
  fps: { target: 60 },
  render: { antialias: true, powerPreference: 'high-performance' },
  scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH },
  input: { activePointers: 2 },
  scene: [BootScene, MenuScene, GameScene, ResultScene, MetaScene, ShopScene, AchievementsScene, SettingsScene],
});

/** Portrait-only game: on a phone held sideways show a hint and tell the running scene to hold. */
function checkOrientation(): void {
  const coarse = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;
  const rotate = needsRotateHint(window.innerWidth, window.innerHeight, coarse);
  const el = document.getElementById('rotate');
  if (el) {
    el.textContent = `⟳ ${t('rotate.hint', undefined, app.lang)}`;
    el.hidden = !rotate;
  }
  if (game.registry.get('needsRotate') !== rotate) {
    game.registry.set('needsRotate', rotate);
    game.events.emit('orientation', rotate);
  }
}
window.addEventListener('resize', checkOrientation);
window.addEventListener('orientationchange', () => setTimeout(checkOrientation, 200));
checkOrientation();

// Test hooks exist only in the dev server; the production bundle drops this branch entirely.
if (import.meta.env.DEV) void import('./debug').then((m) => m.installDebugHooks(game));
