import './ui/style.css';
import { Game } from './game.ts';
import { AppUI } from './ui/app.ts';
import { AudioEngine } from './audio/audio.ts';
import { bindGamepad, bindKeyboard } from './input/input.ts';
import type { KeyValueStorage } from './core/save.ts';

function storage(): KeyValueStorage | null {
  try {
    const s = window.localStorage;
    const probe = '__starnet_probe';
    s.setItem(probe, '1');
    s.removeItem(probe);
    return s;
  } catch {
    return null;
  }
}

const params = new URLSearchParams(location.search);
const seedParam = params.get('seed');
const root = document.getElementById('app') as HTMLElement;
const game = new Game(storage(), seedParam !== null && /^\d+$/.test(seedParam) ? Number(seedParam) : null);
const audio = new AudioEngine();
audio.setVolumes(game.settings.bgm, game.settings.sfx);
const ui = new AppUI(root, game, audio, params.get('renderer') === 'fallback' ? 'fallback' : 'auto');
bindKeyboard(root, game, ui);
bindGamepad(root, game, ui);
window.addEventListener('pointerdown', () => audio.unlock(), { once: true });
void ui.mount();
