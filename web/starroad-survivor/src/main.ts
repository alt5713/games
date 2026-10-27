import Phaser from 'phaser';
import './ui/style.css';
import { GameScene, VIEW_W, VIEW_H } from './game/GameScene';
import { App } from './app';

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

function storage(): Storage | null {
  try {
    const k = '__probe';
    localStorage.setItem(k, '1');
    localStorage.removeItem(k);
    return localStorage;
  } catch {
    return null;
  }
}

const app = new App(scene, document.getElementById('ui-root')!, storage(), import.meta.env);
if (scene.ready) app.boot();
else scene.onReady = () => app.boot();

declare global {
  interface Window {
    __app?: App;
  }
}
window.__app = app;
