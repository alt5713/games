import Phaser from 'phaser';
import { BootScene } from './scenes/BootScene';
import { GameScene } from './scenes/GameScene';
import { MenuScene } from './scenes/MenuScene';
import { MetaScene } from './scenes/MetaScene';
import { ResultScene } from './scenes/ResultScene';
import { ShopScene } from './scenes/ShopScene';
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
  scene: [BootScene, MenuScene, GameScene, ResultScene, MetaScene, ShopScene],
});

// Test hooks exist only in the dev server; the production bundle drops this branch entirely.
if (import.meta.env.DEV) void import('./debug').then((m) => m.installDebugHooks(game));
