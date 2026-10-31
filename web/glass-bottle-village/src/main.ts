import './ui/style.css';
import { App } from './ui/app';
import { createInitialState } from './core/state';
import { loadState, saveState } from './core/save';

const root = document.getElementById('app')!;

/** 시간: 개발 빌드의 ?debug 에서만 시간 이동 오프셋을 쓴다(배포 빌드에서는 코드가 빠짐) */
let offset = 0;
if (import.meta.env.DEV) {
  try { offset = Number(sessionStorage.getItem('gbv.debugOffset')) || 0; } catch { /* 무시 */ }
}
const clock = () => Date.now() + offset;

let storage: Storage | null = null;
try { storage = window.localStorage; } catch { storage = null; }

const state = (storage && loadState(storage, clock())) || createInitialState(clock(), (Math.random() * 2 ** 31) | 0);
const app = new App(root, state, clock);
app.onChange = () => { if (storage) saveState(storage, app.state); };
app.start();

// 씨앗 나눔 링크(?seed=코드): 받은 뒤 주소에서 지운다
const params = new URLSearchParams(location.search);
const seedCode = params.get('seed');
if (seedCode) {
  app.claimSeed(seedCode);
  params.delete('seed');
  history.replaceState(null, '', location.pathname + (params.toString() ? '?' + params : '') + location.hash);
}

const flush = () => app.onChange();
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') flush(); else app.tick(); });
window.addEventListener('pagehide', flush);

if (import.meta.env.PROD && 'serviceWorker' in navigator && location.protocol !== 'file:') {
  window.addEventListener('load', () => navigator.serviceWorker.register('./sw.js').catch(() => {}));
}

if (import.meta.env.DEV && new URLSearchParams(location.search).has('debug')) {
  import('./ui/debug').then((m) => m.mountDebug(app, (ms) => {
    offset += ms;
    try { sessionStorage.setItem('gbv.debugOffset', String(offset)); } catch { /* 무시 */ }
    app.tick();
  }));
}
