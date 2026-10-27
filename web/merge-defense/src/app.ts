import { sfx } from './audio/sfx';
import { detectLang, setLang, type Lang } from './core/i18n';

/** Global app state shared by scenes. */
export const app = {
  lang: detectLang(typeof navigator !== 'undefined' ? navigator.language : undefined) as Lang,
  sound: true,
  music: true,
  debug: typeof location !== 'undefined' && new URLSearchParams(location.search).has('debug'),
};

export function applySettings(): void {
  setLang(app.lang);
  sfx.setSound(app.sound);
  sfx.setMusic(app.music);
}
