import { defaultMeta, sanitizeMeta, type MetaState } from './meta.ts';

export const SAVE_KEY = 'starnet_save';
export const SAVE_VERSION = 2;

export type Lang = 'ko' | 'en';

export interface Settings {
  lang: Lang;
  bgm: number;
  sfx: number;
  screenShake: boolean;
  reduceMotion: boolean;
}

export interface SaveData {
  version: typeof SAVE_VERSION;
  settings: Settings;
  meta: MetaState;
  achievements: string[];
}

export interface SaveV1 {
  version: 1;
  settings: { lang?: string; volume?: number; shake?: boolean };
  achievements?: string[];
}

export interface KeyValueStorage {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

export function defaultSettings(): Settings {
  return { lang: 'ko', bgm: 0.6, sfx: 0.8, screenShake: true, reduceMotion: false };
}

export function defaultSave(): SaveData {
  return { version: SAVE_VERSION, settings: defaultSettings(), meta: defaultMeta(), achievements: [] };
}

const unit = (v: unknown, fallback: number): number =>
  typeof v === 'number' && Number.isFinite(v) ? Math.min(1, Math.max(0, v)) : fallback;

function sanitizeSettings(raw: unknown): Settings {
  const d = defaultSettings();
  if (!raw || typeof raw !== 'object') return d;
  const r = raw as Record<string, unknown>;
  return {
    lang: r.lang === 'en' ? 'en' : r.lang === 'ko' ? 'ko' : d.lang,
    bgm: unit(r.bgm, d.bgm),
    sfx: unit(r.sfx, d.sfx),
    screenShake: typeof r.screenShake === 'boolean' ? r.screenShake : d.screenShake,
    reduceMotion: typeof r.reduceMotion === 'boolean' ? r.reduceMotion : d.reduceMotion,
  };
}

function fromV1(v1: SaveV1): Record<string, unknown> {
  const s = v1.settings ?? {};
  return {
    version: 2,
    settings: { lang: s.lang, bgm: s.volume, sfx: s.volume, screenShake: s.shake, reduceMotion: false },
    meta: defaultMeta(),
    achievements: v1.achievements ?? [],
  };
}

export function migrate(raw: unknown): SaveData {
  if (!raw || typeof raw !== 'object') return defaultSave();
  let data = raw as Record<string, unknown>;
  if (data.version === 1) data = fromV1(data as unknown as SaveV1);
  if (data.version !== SAVE_VERSION) return defaultSave();
  return {
    version: SAVE_VERSION,
    settings: sanitizeSettings(data.settings),
    meta: sanitizeMeta(data.meta),
    achievements: Array.isArray(data.achievements) ? data.achievements.filter((a): a is string => typeof a === 'string') : [],
  };
}

export function loadSave(storage: KeyValueStorage | null): SaveData {
  if (!storage) return defaultSave();
  try {
    const text = storage.getItem(SAVE_KEY);
    return text ? migrate(JSON.parse(text)) : defaultSave();
  } catch {
    return defaultSave();
  }
}

export function writeSave(storage: KeyValueStorage | null, data: SaveData): boolean {
  if (!storage) return false;
  try {
    storage.setItem(SAVE_KEY, JSON.stringify(data));
    return true;
  } catch {
    return false;
  }
}

export function clearSave(storage: KeyValueStorage | null): void {
  try {
    storage?.removeItem(SAVE_KEY);
  } catch {
    return;
  }
}
