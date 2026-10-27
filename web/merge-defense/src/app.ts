import { sfx } from './audio/sfx';
import { detectLang, setLang, type Lang } from './core/i18n';
import { defaultSave, loadSave, writeSave, type KV, type SaveData } from './core/save';

function storage(): KV | undefined {
  try {
    return typeof localStorage !== 'undefined' ? localStorage : undefined;
  } catch {
    return undefined;
  }
}

const initial: SaveData = typeof window !== 'undefined' ? loadSave(storage()) : defaultSave();

/** Global app state shared by scenes. */
export const app = {
  save: initial,
  lang: (initial.settings.lang ?? detectLang(typeof navigator !== 'undefined' ? navigator.language : undefined)) as Lang,
  sound: initial.settings.sound,
  music: initial.settings.music,
  debug: typeof location !== 'undefined' && new URLSearchParams(location.search).has('debug'),
};

export function applySettings(): void {
  setLang(app.lang);
  sfx.setSound(app.sound);
  sfx.setMusic(app.music);
}

/** Write settings + progress to localStorage. */
export function persist(): void {
  app.save.settings = { lang: app.lang, sound: app.sound, music: app.music };
  writeSave(storage(), app.save);
}

export function resetSave(): void {
  app.save = defaultSave();
  persist();
}
