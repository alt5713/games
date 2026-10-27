/**
 * localStorage 진행 저장. 버전 키 + 마이그레이션.
 * v1 = 프로토타입 형식 { v: 1, level: 다음 레벨(1-based), coins, sound } (키 'beatConveyor.v1')
 * v2 = 현재 형식 (키 SAVE_KEY, 필드 version: 2)
 */
import type { BoosterKind } from './engine';
import type { Lang } from './i18n';

export const SAVE_KEY = 'starroad.beatConveyor.save';
export const LEGACY_V1_KEY = 'beatConveyor.v1';
export const SAVE_VERSION = 2;

export interface StorageLike {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

export interface SaveData {
  version: 2;
  stars: number;
  /** 플레이 가능한 가장 높은 레벨 인덱스 (0-based) */
  unlocked: number;
  cleared: number[];
  perfect: number[];
  boosters: Record<BoosterKind, number>;
  daily: { lastClaim: string | null; streak: number };
  ads: { removed: boolean; clearsSinceInterstitial: number };
  purchases: string[];
  settings: { lang: Lang | null; sfx: boolean; music: boolean; glyphs: boolean };
  stats: { plays: number; wins: number; losses: number };
}

export function defaultSave(): SaveData {
  return {
    version: 2,
    stars: 50,
    unlocked: 0,
    cleared: [],
    perfect: [],
    boosters: { extraSlot: 1, remix: 1, scout: 1 },
    daily: { lastClaim: null, streak: 0 },
    ads: { removed: false, clearsSinceInterstitial: 0 },
    purchases: [],
    settings: { lang: null, sfx: true, music: true, glyphs: false },
    stats: { plays: 0, wins: 0, losses: 0 },
  };
}

const num = (v: unknown, d: number, min = 0, max = Number.MAX_SAFE_INTEGER) =>
  typeof v === 'number' && Number.isFinite(v) ? Math.min(max, Math.max(min, Math.floor(v))) : d;
const bool = (v: unknown, d: boolean) => (typeof v === 'boolean' ? v : d);
const intList = (v: unknown) => (Array.isArray(v) ? [...new Set(v.filter((x) => Number.isInteger(x) && x >= 0) as number[])].sort((a, b) => a - b) : []);

/** v1 → v2 */
export function migrateV1(raw: { level?: unknown; coins?: unknown; sound?: unknown }): SaveData {
  const s = defaultSave();
  const next = num(raw.level, 1, 1, 1000);
  s.unlocked = next - 1;
  s.cleared = Array.from({ length: next - 1 }, (_, i) => i);
  s.stars = num(raw.coins, s.stars);
  const sound = bool(raw.sound, true);
  s.settings.sfx = sound;
  s.settings.music = sound;
  return s;
}

/** 어떤 입력이 와도 유효한 최신 SaveData 를 돌려준다. */
export function migrate(raw: unknown): SaveData {
  if (!raw || typeof raw !== 'object') return defaultSave();
  const r = raw as Record<string, unknown>;
  if (r.v === 1) return migrateV1(r);
  if (r.version !== 2) return defaultSave();
  const d = defaultSave();
  const b = (r.boosters ?? {}) as Record<string, unknown>;
  const daily = (r.daily ?? {}) as Record<string, unknown>;
  const ads = (r.ads ?? {}) as Record<string, unknown>;
  const st = (r.settings ?? {}) as Record<string, unknown>;
  const stats = (r.stats ?? {}) as Record<string, unknown>;
  return {
    version: 2,
    stars: num(r.stars, d.stars),
    unlocked: num(r.unlocked, 0),
    cleared: intList(r.cleared),
    perfect: intList(r.perfect),
    boosters: { extraSlot: num(b.extraSlot, 0), remix: num(b.remix, 0), scout: num(b.scout, 0) },
    daily: {
      lastClaim: typeof daily.lastClaim === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(daily.lastClaim) ? daily.lastClaim : null,
      streak: num(daily.streak, 0, 0, 7),
    },
    ads: { removed: bool(ads.removed, false), clearsSinceInterstitial: num(ads.clearsSinceInterstitial, 0) },
    purchases: Array.isArray(r.purchases) ? (r.purchases.filter((x) => typeof x === 'string') as string[]) : [],
    settings: {
      lang: st.lang === 'ko' || st.lang === 'en' ? st.lang : null,
      sfx: bool(st.sfx, true),
      music: bool(st.music, true),
      glyphs: bool(st.glyphs, false),
    },
    stats: { plays: num(stats.plays, 0), wins: num(stats.wins, 0), losses: num(stats.losses, 0) },
  };
}

export function loadSave(storage: StorageLike | null): SaveData {
  if (!storage) return defaultSave();
  try {
    const cur = storage.getItem(SAVE_KEY);
    if (cur) return migrate(JSON.parse(cur));
    const legacy = storage.getItem(LEGACY_V1_KEY);
    if (legacy) {
      const s = migrate(JSON.parse(legacy));
      writeSave(storage, s);
      storage.removeItem(LEGACY_V1_KEY);
      return s;
    }
  } catch {
    // 손상된 저장 → 초기값
  }
  return defaultSave();
}

export function writeSave(storage: StorageLike | null, data: SaveData): void {
  try {
    storage?.setItem(SAVE_KEY, JSON.stringify(data));
  } catch {
    // 저장 공간 부족/비공개 모드 → 조용히 무시
  }
}

export function memoryStorage(init: Record<string, string> = {}): StorageLike & { data: Record<string, string> } {
  const data = { ...init };
  return {
    data,
    getItem: (k) => (k in data ? data[k] : null),
    setItem: (k, v) => {
      data[k] = v;
    },
    removeItem: (k) => {
      delete data[k];
    },
  };
}
