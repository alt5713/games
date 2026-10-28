import Phaser from 'phaser';
import './ui/style.css';
import { GameScene, VIEW_W, VIEW_H } from './game/GameScene';
import { App } from './app';
import { installDebug } from './debug';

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

// 디버그·치트 훅은 개발 빌드에서만 (배포 빌드에서는 이 분기와 debug.ts 가 통째로 빠진다)
if (import.meta.env.DEV) installDebug(app, location.search);

// PWA: 배포 빌드에서만 서비스 워커 등록 (개발 서버 캐시 꼬임 방지)
if (import.meta.env.PROD && 'serviceWorker' in navigator && !navigator.webdriver) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('./sw.js').catch((e) => console.warn('[sw] register failed', e));
  });
}
