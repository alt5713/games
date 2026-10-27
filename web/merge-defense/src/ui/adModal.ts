import Phaser from 'phaser';
import { t } from '../core/i18n';
import { COLORS, H, textStyle, W } from './theme';

/** Shows a blocking "ad playing" modal while the provider promise is pending. */
export async function playAd<T>(scene: Phaser.Scene, run: () => Promise<T>): Promise<T> {
  const c = scene.add.container(0, 0).setDepth(300);
  c.add(scene.add.rectangle(W / 2, H / 2, W, H, 0x000000, 0.92).setInteractive());
  c.add(scene.add.text(W / 2, H / 2 - 40, t('ad.playing'), textStyle(22, COLORS.text, true)).setOrigin(0.5));
  const bar = scene.add.rectangle(W / 2 - 150, H / 2 + 20, 0, 10, COLORS.accent).setOrigin(0, 0.5);
  c.add(scene.add.rectangle(W / 2, H / 2 + 20, 300, 10, 0x333355));
  c.add(bar);
  scene.tweens.add({ targets: bar, width: 300, duration: 1200 });
  try {
    return await run();
  } finally {
    c.destroy(true);
  }
}
