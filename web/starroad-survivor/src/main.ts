import Phaser from 'phaser';
import './ui/style.css';
import { GameScene, VIEW_W, VIEW_H } from './game/GameScene';
import { World } from './core/world';
import { fmtTime } from './core/i18n';

const scene = new GameScene();
new Phaser.Game({
  type: Phaser.AUTO,
  parent: 'game-root',
  backgroundColor: '#0f0c24',
  scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH, width: VIEW_W, height: VIEW_H },
  render: { antialias: true, powerPreference: 'high-performance' },
  fps: { target: 60 },
  scene: [scene],
});

const ui = document.getElementById('ui-root')!;
ui.innerHTML = `<div class="hud"><div class="row"><div class="hp"><i></i></div></div><div class="timer">5:00</div></div>`;
const hp = ui.querySelector<HTMLElement>('.hp > i')!;
const timer = ui.querySelector<HTMLElement>('.timer')!;

scene.onReady = () => {
  const w = new World({ seed: Date.now() & 0xffff });
  scene.startRun(w, 'lumi', 0);
  scene.hooks.onFrame = (w) => {
    hp.style.width = `${(100 * w.player.hp) / w.stats.maxHp}%`;
    timer.textContent = fmtTime(w.remaining);
  };
};
declare global {
  interface Window {
    __scene?: GameScene;
  }
}
window.__scene = scene;
