import './ui/style.css';
import { App } from './app';

const app = new App(document.getElementById('app')!);
void app.boot();

if (import.meta.env.PROD && 'serviceWorker' in navigator && location.protocol === 'https:') {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('./sw.js').catch(() => undefined);
  });
}
