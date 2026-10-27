import type { Lang } from './i18n';

/** Versioned localStorage save. Bump SAVE_VERSION and add a step to MIGRATIONS when the shape changes. */
export const SAVE_KEY = 'starroad.mergeDefense.save';
export const SAVE_VERSION = 2;

export interface ChapterProgress {
  cleared: boolean;
  bestWave: number;
}

export interface SaveData {
  version: 2;
  shards: number;
  /** Permanent upgrade levels by node id. */
  meta: Record<string, number>;
  chapters: ChapterProgress[];
  settings: { lang: Lang | null; sound: boolean; music: boolean };
  purchases: { removeAds: boolean; starterPack: boolean };
  stats: { runs: number; wins: number; kills: number };
  /** Finished runs since the last interstitial ad. */
  adCounter: number;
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

export const CHAPTER_COUNT = 3;

export function defaultSave(): SaveData {
  return {
    version: 2,
    shards: 0,
    meta: {},
    chapters: Array.from({ length: CHAPTER_COUNT }, () => ({ cleared: false, bestWave: 0 })),
    settings: { lang: null, sound: true, music: true },
    purchases: { removeAds: false, starterPack: false },
    stats: { runs: 0, wins: 0, kills: 0 },
    adCounter: 0,
  };
}

type AnySave = { version?: number } & Record<string, unknown>;

/** Step functions: MIGRATIONS[n] upgrades a version-n object to version n+1. */
const MIGRATIONS: Record<number, (s: AnySave) => AnySave> = {
  1: (raw) => {
    const s = raw as unknown as SaveV1;
    const out = defaultSave();
    out.shards = num(s.shards, 0);
    out.meta = { ...(s.upgrades ?? {}) };
    out.settings.sound = s.sound !== false;
    const unlocked = Math.max(0, Math.min(CHAPTER_COUNT - 1, num(s.unlockedChapter, 0)));
    out.chapters = out.chapters.map((_c, i) => ({
      cleared: i < unlocked,
      bestWave: num(s.best?.[i], 0),
    }));
    return out as unknown as AnySave;
  },
};

function num(v: unknown, fallback: number): number {
  return typeof v === 'number' && Number.isFinite(v) ? v : fallback;
}

/** Bring any stored object up to the current version. Unknown/corrupt data yields a fresh save. */
export function migrate(raw: unknown): SaveData {
  if (!raw || typeof raw !== 'object') return defaultSave();
  let s = raw as AnySave;
  let v = typeof s.version === 'number' ? s.version : 1;
  if (v > SAVE_VERSION) return sanitize(s);
  while (v < SAVE_VERSION) {
    const step = MIGRATIONS[v];
    if (!step) return defaultSave();
    s = step({ ...s, version: v });
    v++;
  }
  return sanitize(s);
}

/** Fill missing fields from defaults so older/partial saves never crash the game. */
function sanitize(s: AnySave): SaveData {
  const d = defaultSave();
  const src = s as Partial<SaveData>;
  return {
    version: 2,
    shards: Math.max(0, num(src.shards, 0)),
    meta: typeof src.meta === 'object' && src.meta ? { ...src.meta } : {},
    chapters: d.chapters.map((c, i) => ({
      cleared: !!src.chapters?.[i]?.cleared,
      bestWave: num(src.chapters?.[i]?.bestWave, c.bestWave),
    })),
    settings: { ...d.settings, ...(src.settings ?? {}) },
    purchases: { ...d.purchases, ...(src.purchases ?? {}) },
    stats: { ...d.stats, ...(src.stats ?? {}) },
    adCounter: num(src.adCounter, 0),
  };
}

export interface KV {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

export function loadSave(store: KV | undefined): SaveData {
  if (!store) return defaultSave();
  try {
    const text = store.getItem(SAVE_KEY);
    return text ? migrate(JSON.parse(text)) : defaultSave();
  } catch {
    return defaultSave();
  }
}

export function writeSave(store: KV | undefined, data: SaveData): boolean {
  if (!store) return false;
  try {
    store.setItem(SAVE_KEY, JSON.stringify(data));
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
