import { sfx } from './audio/sfx';
import { detectLang, setLang, type Lang } from './core/i18n';
import { defaultSave, loadSaveDetailed, writeSave, type KV, type LoadStatus, type SaveData } from './core/save';

function storage(): KV | undefined {
  try {
    return typeof localStorage !== 'undefined' ? localStorage : undefined;
  } catch {
    return undefined;
  }
}

const loaded = typeof window !== 'undefined' ? loadSaveDetailed(storage()) : { data: defaultSave(), status: 'new' as LoadStatus };
const initial: SaveData = loaded.data;

/** Global app state shared by scenes. */
export const app = {
  save: initial,
  /** How the save was loaded; the menu tells the player when a damaged save was replaced. */
  loadStatus: loaded.status,
  lang: (initial.settings.lang ?? detectLang(typeof navigator !== 'undefined' ? navigator.language : undefined)) as Lang,
  sound: initial.settings.sound,
  music: initial.settings.music,
  /** Dev-server only (see src/debug.ts). Always false in production builds. */
  debug: import.meta.env.DEV && typeof location !== 'undefined' && new URLSearchParams(location.search).has('debug'),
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
