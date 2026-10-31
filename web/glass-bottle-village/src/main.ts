import './ui/style.css';
import { App } from './ui/app';
import { createInitialState } from './core/state';
import { loadSave, saveState } from './core/save';
import { t } from './i18n';

const root = document.getElementById('app')!;

/** 시간: 개발 빌드의 ?debug 에서만 시간 이동 오프셋을 쓴다(배포 빌드에서는 코드가 빠짐) */
let offset = 0;
if (import.meta.env.DEV) {
  try { offset = Number(sessionStorage.getItem('gbv.debugOffset')) || 0; } catch { /* 무시 */ }
}
const clock = () => Date.now() + offset;

let storage: Storage | null = null;
try { storage = window.localStorage; } catch { storage = null; }

const loaded = storage ? loadSave(storage, clock()) : { state: null, newer: false };
const state = loaded.state || createInitialState(clock(), (Math.random() * 2 ** 31) | 0);
const app = new App(root, state, clock);
let saveWarned = false;
app.onChange = () => {
  // 더 새 버전의 저장이 있으면 덮어쓰지 않는다(데이터 보호)
  if (!storage || loaded.newer) return;
  if (!saveState(storage, app.state) && !saveWarned) { saveWarned = true; app.toast(t('saveFail')); }
};
app.start();
if (loaded.newer) app.toast(t('newerSave'));

// 씨앗 나눔 링크(?seed=코드): 받은 뒤 주소에서 지운다
const params = new URLSearchParams(location.search);
const seedCode = params.get('seed');
if (seedCode) {
  app.claimSeed(seedCode);
  params.delete('seed');
  history.replaceState(null, '', location.pathname + (params.toString() ? '?' + params : '') + location.hash);
}

document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') app.suspend(); else app.resume(); });
window.addEventListener('pagehide', () => app.suspend());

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
