import './style.css';
import { App } from './ui/app';

const app = new App(document.getElementById('stage') as HTMLCanvasElement);
app.boot();

if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('./sw.js').catch(() => {
      /* offline support unavailable (e.g. private mode); the game still works online */
    });
  });
}

if (import.meta.env.DEV) {
  void import('./debug').then((m) => {
    if (m.debugParamOn(location.search)) m.installDebugHooks(app);
  });
}
