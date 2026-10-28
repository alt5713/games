import { ACHIEVEMENT_BY_ID } from './achievements';
import { CHAPTERS } from './chapters';
import { defaultDaily, isDayKey, DAILY_REWARDS, type DailyState } from './daily';
import { LANGS, type Lang } from './i18n';
import { META_BY_ID } from './meta';

/**
 * Versioned localStorage save.
 * - Bump SAVE_VERSION and add a step to MIGRATIONS when the shape changes.
 * - Every write carries a checksum (`sum`). A mismatching save is treated as
 *   tampered/corrupt: the previous good copy (backup key) is used instead.
 * - Every field is range-checked on load, so even an unsigned legacy save
 *   cannot inject absurd values (e.g. 10^12 shards or level 99 upgrades).
 * This is a client-side deterrent only; anything that matters for money must
 * be verified on a server (see README).
 */
export const SAVE_KEY = 'starroad.mergeDefense.save';
export const BACKUP_KEY = 'starroad.mergeDefense.save.bak';
export const SAVE_VERSION = 4;

export const MAX_SHARDS = 999_999;
export const MAX_COUNTER = 1_000_000_000;

export interface ChapterProgress {
  cleared: boolean;
  bestWave: number;
}

export interface RunTotals {
  runs: number;
  wins: number;
  kills: number;
  merges: number;
  maxTier: number;
  bossKills: number;
  /** Chapter clears without losing a single life. */
  perfectClears: number;
}

export interface SaveData {
  version: 4;
  shards: number;
  /** Permanent upgrade levels by node id. */
  meta: Record<string, number>;
  chapters: ChapterProgress[];
  settings: { lang: Lang | null; sound: boolean; music: boolean; colorblind: boolean; reduceMotion: boolean };
  purchases: { removeAds: boolean; starterPack: boolean };
  stats: RunTotals;
  /** Finished runs since the last interstitial ad. */
  adCounter: number;
  tutorialDone: boolean;
  daily: DailyState;
  /** Unlocked achievement ids (rewards already paid). */
  achievements: string[];
}

/** Shape written by the 0.0.x prototype (kept for migration tests). */
export interface SaveV1 {
  version: 1;
  shards: number;
  upgrades: Record<string, number>;
  unlockedChapter: number;
  best: number[];
  sound: boolean;
}

/** Shape written by the MVP (no checksum, three chapters). */
export interface SaveV2 extends Omit<SaveData, 'version' | 'stats' | 'tutorialDone' | 'daily' | 'achievements' | 'settings'> {
  version: 2;
  settings: { lang: Lang | null; sound: boolean; music: boolean };
  stats: { runs: number; wins: number; kills: number };
}

/** Polish phase 2: signed, before retention features. */
export interface SaveV3 extends Omit<SaveV2, 'version'> {
  version: 3;
}

export const CHAPTER_COUNT = CHAPTERS.length;

export function defaultSave(): SaveData {
  return {
    version: 4,
    shards: 0,
    meta: {},
    chapters: Array.from({ length: CHAPTER_COUNT }, () => ({ cleared: false, bestWave: 0 })),
    settings: { lang: null, sound: true, music: true, colorblind: false, reduceMotion: false },
    purchases: { removeAds: false, starterPack: false },
    stats: { runs: 0, wins: 0, kills: 0, merges: 0, maxTier: 0, bossKills: 0, perfectClears: 0 },
    adCounter: 0,
    tutorialDone: false,
    daily: defaultDaily(),
    achievements: [],
  };
}

type AnySave = { version?: number } & Record<string, unknown>;

/** Step functions: MIGRATIONS[n] upgrades a version-n object to version n+1. */
export const MIGRATIONS: Record<number, (s: AnySave) => AnySave> = {
  1: (raw) => {
    const s = raw as unknown as SaveV1;
    const unlocked = Math.max(0, Math.min(CHAPTER_COUNT - 1, num(s.unlockedChapter, 0)));
    const v2: SaveV2 = {
      version: 2,
      shards: num(s.shards, 0),
      meta: { ...(s.upgrades ?? {}) },
      chapters: Array.from({ length: 3 }, (_c, i) => ({ cleared: i < unlocked, bestWave: num(s.best?.[i], 0) })),
      settings: { lang: null, sound: s.sound !== false, music: true },
      purchases: { removeAds: false, starterPack: false },
      stats: { runs: 0, wins: 0, kills: 0 },
      adCounter: 0,
    };
    return v2 as unknown as AnySave;
  },
  // v2 -> v3: checksum introduced (added on next write); range checks happen in sanitize().
  2: (raw) => ({ ...raw, version: 3 }),
  // v3 -> v4: retention features. Players who already finished a run skip the tutorial.
  3: (raw) => {
    const s = raw as unknown as SaveV3;
    // v1 saves carry no run count, so any recorded progress also counts as "has played".
    const played = num(s.stats?.runs, 0) > 0 || (Array.isArray(s.chapters) && s.chapters.some((c) => c?.cleared || num(c?.bestWave, 0) > 0));
    return { ...raw, version: 4, tutorialDone: played, daily: defaultDaily(), achievements: [] } as unknown as AnySave;
  },
};

function num(v: unknown, fallback: number): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : fallback;
}

/** Finite integer clamped to [min, max]. */
function int(v: unknown, min: number, max: number, fallback = min): number {
  return Math.max(min, Math.min(max, Math.floor(num(v, fallback))));
}

const bool = (v: unknown, fallback: boolean): boolean => (typeof v === 'boolean' ? v : fallback);

export type LoadStatus = 'new' | 'ok' | 'migrated' | 'future' | 'restoredBackup' | 'tampered' | 'corrupt';

export interface LoadResult {
  data: SaveData;
  status: LoadStatus;
}

/** Bring any stored object up to the current version. Unknown/corrupt data yields a fresh save. */
export function migrate(raw: unknown): SaveData {
  return migrateDetailed(raw).data;
}

function migrateDetailed(raw: unknown): LoadResult {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { data: defaultSave(), status: 'corrupt' };
  let s = raw as AnySave;
  let v = typeof s.version === 'number' ? s.version : 1;
  if (v > SAVE_VERSION) return { data: sanitize(s), status: 'future' };
  const from = v;
  while (v < SAVE_VERSION) {
    const step = MIGRATIONS[v];
    if (!step) return { data: defaultSave(), status: 'corrupt' };
    s = step({ ...s, version: v });
    v++;
  }
  return { data: sanitize(s), status: from < SAVE_VERSION ? 'migrated' : 'ok' };
}

/** Fill missing fields from defaults and clamp every value to its legal range. */
export function sanitize(s: AnySave): SaveData {
  const d = defaultSave();
  const src = s as Partial<SaveData>;
  const meta: Record<string, number> = {};
  if (src.meta && typeof src.meta === 'object') {
    for (const [id, lvl] of Object.entries(src.meta)) {
      const node = META_BY_ID[id];
      if (!node) continue; // unknown ids are dropped
      const l = int(lvl, 0, node.maxLevel, 0);
      if (l > 0) meta[id] = l;
    }
  }
  // Chapters must be cleared in order; a later "cleared" flag without the earlier one is not legal.
  let prefix = true;
  const chapters = d.chapters.map((_c, i) => {
    const c = Array.isArray(src.chapters) ? src.chapters[i] : undefined;
    const waves = CHAPTERS[i].waves.length;
    const cleared = prefix && bool(c?.cleared, false);
    if (!cleared) prefix = false;
    return { cleared, bestWave: cleared ? waves : int(c?.bestWave, 0, waves, 0) };
  });
  const st = (src.settings ?? {}) as Partial<SaveData['settings']>;
  const pu = (src.purchases ?? {}) as Partial<SaveData['purchases']>;
  const sx = (src.stats ?? {}) as Partial<SaveData['stats']>;
  const runs = int(sx.runs, 0, MAX_COUNTER);
  const dy = (src.daily ?? {}) as Partial<DailyState>;
  const streak = int(dy.streak, 0, DAILY_REWARDS.length);
  const achievements = Array.isArray(src.achievements) ? [...new Set(src.achievements.filter((id) => typeof id === 'string' && ACHIEVEMENT_BY_ID[id]))] : [];
  return {
    version: 4,
    shards: int(src.shards, 0, MAX_SHARDS),
    meta,
    chapters,
    settings: {
      lang: LANGS.includes(st.lang as Lang) ? (st.lang as Lang) : null,
      sound: bool(st.sound, d.settings.sound),
      music: bool(st.music, d.settings.music),
      colorblind: bool(st.colorblind, false),
      reduceMotion: bool(st.reduceMotion, false),
    },
    purchases: { removeAds: bool(pu.removeAds, false), starterPack: bool(pu.starterPack, false) },
    stats: {
      runs,
      wins: int(sx.wins, 0, runs),
      kills: int(sx.kills, 0, MAX_COUNTER),
      merges: int(sx.merges, 0, MAX_COUNTER),
      maxTier: int(sx.maxTier, 0, 7),
      bossKills: int(sx.bossKills, 0, MAX_COUNTER),
      perfectClears: int(sx.perfectClears, 0, runs),
    },
    adCounter: int(src.adCounter, 0, 100),
    tutorialDone: bool(src.tutorialDone, false),
    daily: {
      lastClaim: isDayKey(dy.lastClaim) ? dy.lastClaim : null,
      streak,
      bestStreak: Math.max(streak, int(dy.bestStreak, 0, DAILY_REWARDS.length)),
      claims: int(dy.claims, 0, MAX_COUNTER),
    },
    achievements,
  };
}

// ------------------------------------------------------------------ checksum

/** Stable JSON: object keys sorted so the checksum does not depend on key order. */
export function canonical(v: unknown): string {
  if (Array.isArray(v)) return `[${v.map(canonical).join(',')}]`;
  if (v && typeof v === 'object') {
    const o = v as Record<string, unknown>;
    return `{${Object.keys(o).filter((k) => o[k] !== undefined).sort().map((k) => `${JSON.stringify(k)}:${canonical(o[k])}`).join(',')}}`;
  }
  return JSON.stringify(v) ?? 'null';
}

const SALT = 'starroad/merge-defense/v3';

/** 53-bit string hash (cyrb53) as hex. Not cryptographic: it only detects edits. */
export function checksum(data: SaveData): string {
  const str = SALT + canonical(data);
  let h1 = 0xdeadbeef ^ str.length;
  let h2 = 0x41c6ce57 ^ str.length;
  for (let i = 0; i < str.length; i++) {
    const ch = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 2654435761);
    h2 = Math.imul(h2 ^ ch, 1597334677);
  }
  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
  return (4294967296 * (2097151 & h2) + (h1 >>> 0)).toString(16);
}

/** Serialized form: the save plus its checksum. */
export function serialize(data: SaveData): string {
  return JSON.stringify({ ...data, sum: checksum(data) });
}

type Parsed = { kind: 'missing' } | { kind: 'corrupt' } | { kind: 'tampered' } | { kind: 'ok'; result: LoadResult };

function parse(text: string | null): Parsed {
  if (text === null) return { kind: 'missing' };
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    return { kind: 'corrupt' };
  }
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return { kind: 'corrupt' };
  const { sum, ...rest } = raw as AnySave & { sum?: unknown };
  const version = typeof rest.version === 'number' ? rest.version : 1;
  // From v3 on every save is signed; the signature covers the exact stored shape.
  if (version >= 3) {
    if (typeof sum !== 'string' || sum !== checksum(rest as unknown as SaveData)) return { kind: 'tampered' };
  }
  const result = migrateDetailed(rest);
  return result.status === 'corrupt' ? { kind: 'corrupt' } : { kind: 'ok', result };
}

export interface KV {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

/**
 * Load with integrity checks. On a bad main save, fall back to the backup; if
 * that is also unusable, start fresh but keep harmless settings (language, sound).
 */
export function loadSaveDetailed(store: KV | undefined): LoadResult {
  if (!store) return { data: defaultSave(), status: 'new' };
  let mainText: string | null;
  let backupText: string | null;
  try {
    mainText = store.getItem(SAVE_KEY);
    backupText = store.getItem(BACKUP_KEY);
  } catch {
    return { data: defaultSave(), status: 'new' };
  }
  const main = parse(mainText);
  if (main.kind === 'ok') return main.result;
  const backup = parse(backupText);
  if (main.kind === 'missing') return backup.kind === 'ok' ? { data: backup.result.data, status: 'restoredBackup' } : { data: defaultSave(), status: 'new' };
  if (backup.kind === 'ok') return { data: backup.result.data, status: 'restoredBackup' };
  const fresh = defaultSave();
  const settings = salvageSettings(mainText);
  if (settings) fresh.settings = settings;
  return { data: fresh, status: main.kind };
}

function salvageSettings(text: string | null): SaveData['settings'] | null {
  try {
    const raw = JSON.parse(text ?? 'null') as AnySave | null;
    return raw && typeof raw === 'object' ? sanitize({ settings: raw.settings }).settings : null;
  } catch {
    return null;
  }
}

export function loadSave(store: KV | undefined): SaveData {
  return loadSaveDetailed(store).data;
}

/** Write the save; the previous verified save is kept as a backup copy. */
export function writeSave(store: KV | undefined, data: SaveData): boolean {
  if (!store) return false;
  try {
    const prev = store.getItem(SAVE_KEY);
    if (prev !== null && parse(prev).kind === 'ok') store.setItem(BACKUP_KEY, prev);
    store.setItem(SAVE_KEY, serialize(sanitize(data as unknown as AnySave)));
    return true;
  } catch {
    return false;
  }
}

export function isChapterUnlocked(save: SaveData, index: number): boolean {
  return index === 0 || !!save.chapters[index - 1]?.cleared;
}

/** In-memory KV for tests and private-mode fallbacks. */
export class MemoryKV implements KV {
  private m = new Map<string, string>();
  getItem(k: string): string | null {
    return this.m.get(k) ?? null;
  }
  setItem(k: string, v: string): void {
    this.m.set(k, v);
  }
  removeItem(k: string): void {
    this.m.delete(k);
  }
}
