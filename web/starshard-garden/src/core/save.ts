/**
 * Versioned localStorage save. Every stored blob carries `v`; {@link migrate} upgrades
 * any older shape to the current one and falls back to defaults on corrupt data.
 */
import type { Lang } from './i18n';

export const SAVE_KEY = 'starroad.starshard-garden';
/** Key used by the v1 prototype save (before the versioned key existed). */
export const LEGACY_KEY_V1 = 'starshard-garden:v1';
export const SAVE_VERSION = 2;

export type ThemeKey = 'night' | 'dawn' | 'aurora';

export interface DailyRecord {
  best: number;
  plays: number;
}

export interface SaveData {
  v: 2;
  /** Best score in the free garden mode. */
  best: number;
  games: number;
  totalScore: number;
  streak: { count: number; last: string | null };
  /** Date key (YYYY-MM-DD) → today's garden record. Only the latest 60 days are kept. */
  daily: Record<string, DailyRecord>;
  /** Constellation codex id → times bloomed (lifetime). */
  codex: Record<string, number>;
  settings: {
    lang: Lang | null;
    /** Effect sounds. */
    sound: boolean;
    /** Calm background ambient. */
    music: boolean;
    /** Master mute from the in-game speaker button (wins over sound/music). */
    muted: boolean;
    glyphs: boolean;
    reduceMotion: boolean;
    /** Bigger text in menus, HUD and canvas labels. */
    largeText: boolean;
    seenHowTo: boolean;
    /** The first-play tutorial was finished or skipped. */
    tutorialDone: boolean;
  };
  purchases: { adFree: boolean; supporter: boolean; themes: ThemeKey[] };
  theme: ThemeKey;
}

/** Shape written by the v1 prototype. */
export interface SaveV1 {
  version: 1;
  highScore: number;
  lastPlayDay?: string;
  streakDays?: number;
  sound?: boolean;
}

export function defaultSave(): SaveData {
  return {
    v: 2,
    best: 0,
    games: 0,
    totalScore: 0,
    streak: { count: 0, last: null },
    daily: {},
    codex: {},
    settings: { lang: null, sound: true, music: true, muted: false, glyphs: true, reduceMotion: false, largeText: false, seenHowTo: false, tutorialDone: false },
    purchases: { adFree: false, supporter: false, themes: ['night'] },
    theme: 'night',
  };
}

const THEMES: ThemeKey[] = ['night', 'dawn', 'aurora'];
const num = (x: unknown, d = 0) => (typeof x === 'number' && Number.isFinite(x) && x >= 0 ? Math.floor(x) : d);
const bool = (x: unknown, d: boolean) => (typeof x === 'boolean' ? x : d);
const isObj = (x: unknown): x is Record<string, unknown> => typeof x === 'object' && x !== null && !Array.isArray(x);
const dateKey = (x: unknown) => (typeof x === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(x) ? x : null);

export function migrateV1(old: SaveV1): SaveData {
  const s = defaultSave();
  s.best = num(old.highScore);
  const last = dateKey(old.lastPlayDay);
  s.streak = { count: last ? Math.max(1, num(old.streakDays, 1)) : 0, last };
  s.settings.sound = bool(old.sound, true);
  return s;
}

/** Sanitises a v2 blob field by field (unknown/invalid fields fall back to defaults). */
function sanitizeV2(raw: Record<string, unknown>): SaveData {
  const s = defaultSave();
  s.best = num(raw.best);
  s.games = num(raw.games);
  s.totalScore = num(raw.totalScore);
  if (isObj(raw.streak)) s.streak = { count: num(raw.streak.count), last: dateKey(raw.streak.last) };
  if (isObj(raw.daily)) {
    for (const [k, r] of Object.entries(raw.daily)) {
      if (dateKey(k) && isObj(r)) s.daily[k] = { best: num(r.best), plays: num(r.plays) };
    }
  }
  if (isObj(raw.codex)) for (const [k, n] of Object.entries(raw.codex)) if (/^c[1-5]-t[1-4]$/.test(k)) s.codex[k] = num(n);
  if (isObj(raw.settings)) {
    const st = raw.settings;
    s.settings = {
      lang: st.lang === 'ko' || st.lang === 'en' ? st.lang : null,
      sound: bool(st.sound, true),
      music: bool(st.music, true),
      muted: bool(st.muted, false),
      glyphs: bool(st.glyphs, true),
      reduceMotion: bool(st.reduceMotion, false),
      largeText: bool(st.largeText, false),
      seenHowTo: bool(st.seenHowTo, false),
      // Players from before the tutorial existed already know how to play.
      tutorialDone: bool(st.tutorialDone, bool(st.seenHowTo, false)),
    };
  }
  if (isObj(raw.purchases)) {
    const p = raw.purchases;
    const themes = Array.isArray(p.themes) ? p.themes.filter((x): x is ThemeKey => THEMES.includes(x as ThemeKey)) : [];
    s.purchases = { adFree: bool(p.adFree, false), supporter: bool(p.supporter, false), themes: [...new Set<ThemeKey>(['night', ...themes])] };
  }
  s.theme = THEMES.includes(raw.theme as ThemeKey) && s.purchases.themes.includes(raw.theme as ThemeKey) ? (raw.theme as ThemeKey) : 'night';
  return s;
}

/** Upgrades any known save shape to the current version. */
export function migrate(raw: unknown): SaveData {
  if (!isObj(raw)) return defaultSave();
  if (raw.version === 1 && raw.v === undefined) return migrateV1(raw as unknown as SaveV1);
  if (raw.v === 2) return sanitizeV2(raw);
  if (typeof raw.v === 'number' && raw.v > SAVE_VERSION) {
    // Written by a newer build: keep what we understand rather than wiping it.
    return sanitizeV2(raw);
  }
  return defaultSave();
}

export interface KV {
  getItem(k: string): string | null;
  setItem(k: string, v: string): void;
  removeItem(k: string): void;
}

function parse(text: string | null): unknown {
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

/** Where a corrupt save is copied before it would be overwritten (for support/recovery). */
export const CORRUPT_KEY = `${SAVE_KEY}:corrupt`;

export type LoadStatus = 'new' | 'ok' | 'migrated' | 'corrupt' | 'unavailable';

/**
 * Loads the save and says what happened. A blob that cannot be read (bad JSON, not an
 * object, unknown shape) is copied to {@link CORRUPT_KEY} first so the next write does
 * not destroy the only copy, and the player starts fresh.
 */
export function loadSaveStatus(kv: KV | null): { save: SaveData; status: LoadStatus } {
  if (!kv) return { save: defaultSave(), status: 'unavailable' };
  try {
    const text = kv.getItem(SAVE_KEY);
    if (text) {
      const cur = parse(text);
      if (isObj(cur) && (cur.v === 2 || (typeof cur.v === 'number' && cur.v > SAVE_VERSION) || cur.version === 1)) {
        return { save: migrate(cur), status: 'ok' };
      }
      try {
        kv.setItem(CORRUPT_KEY, text);
      } catch {
        /* no room for a backup: still start fresh */
      }
      return { save: defaultSave(), status: 'corrupt' };
    }
    const legacy = parse(kv.getItem(LEGACY_KEY_V1));
    if (legacy) {
      const s = migrate(legacy);
      writeSave(kv, s);
      kv.removeItem(LEGACY_KEY_V1);
      return { save: s, status: 'migrated' };
    }
    return { save: defaultSave(), status: 'new' };
  } catch {
    /* storage blocked: play without saving */
    return { save: defaultSave(), status: 'unavailable' };
  }
}

export function loadSave(kv: KV | null): SaveData {
  return loadSaveStatus(kv).save;
}

export function writeSave(kv: KV | null, s: SaveData): boolean {
  if (!kv) return false;
  try {
    kv.setItem(SAVE_KEY, JSON.stringify(s));
    return true;
  } catch {
    return false;
  }
}

export function browserStorage(): KV | null {
  try {
    const ls = window.localStorage;
    const k = 'starshard-probe';
    ls.setItem(k, '1');
    ls.removeItem(k);
    return ls;
  } catch {
    return null;
  }
}
