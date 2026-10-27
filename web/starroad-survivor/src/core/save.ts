/**
 * localStorage 저장. 버전 키를 두고, 예전 형식은 migrate() 로 올린 뒤 sanitize() 로 값을 검증한다.
 * 손상된 데이터는 지우지 않고 '<키>.corrupt' 로 백업한 뒤 새로 시작한다.
 */
import { newIdleState, IDLE_MAX_LEVEL, type IdleState } from './idle';
import type { Lang } from './i18n';
import { CHARACTERS, type CharacterId } from '../data/characters';
import { META_IDS, metaMax, type MetaId } from '../data/meta';

export const SAVE_KEY = 'starroad.survivor.save';
export const SAVE_VERSION = 2;

export interface StorageLike {
  getItem(k: string): string | null;
  setItem(k: string, v: string): void;
  removeItem(k: string): void;
}

export interface Settings {
  lang: Lang;
  sound: boolean;
  shake: boolean;
  lowFx: boolean;
}

export interface SaveData {
  version: typeof SAVE_VERSION;
  shards: number;
  meta: Record<MetaId, number>;
  unlocked: CharacterId[];
  selected: CharacterId;
  /** 캐릭터별 선택한 코스튬 (0 = 기본) */
  costume: Record<CharacterId, number>;
  idle: IdleState;
  best: { time: number; kills: number; level: number };
  stats: { runs: number; wins: number; totalKills: number; totalShards: number };
  ads: { removed: boolean; runsSinceInterstitial: number };
  /** 구매한 비소모성 상품 ID */
  purchases: string[];
  settings: Settings;
}

/** 예전(v1) 프로토타입 형식 — 마이그레이션 테스트용으로 형태를 남겨 둔다 */
export interface SaveV1 {
  version: 1;
  coins: number;
  upgrades: Partial<Record<string, number>>;
  unlocked: string[];
  bestTime: number;
  lastOnline: number;
  lang?: string;
  noAds?: boolean;
}

const CHAR_IDS = CHARACTERS.map((c) => c.id);

export function defaultSave(now: number, lang: Lang = 'ko'): SaveData {
  return {
    version: SAVE_VERSION,
    shards: 0,
    meta: Object.fromEntries(META_IDS.map((id) => [id, 0])) as Record<MetaId, number>,
    unlocked: ['lumi'],
    selected: 'lumi',
    costume: { lumi: 0, harang: 0, bibi: 0 },
    idle: newIdleState(now),
    best: { time: 0, kills: 0, level: 0 },
    stats: { runs: 0, wins: 0, totalKills: 0, totalShards: 0 },
    ads: { removed: false, runsSinceInterstitial: 0 },
    purchases: [],
    settings: { lang, sound: true, shake: true, lowFx: false },
  };
}

type Raw = Record<string, unknown>;
const isObj = (v: unknown): v is Raw => typeof v === 'object' && v !== null && !Array.isArray(v);
const num = (v: unknown, d: number, lo = 0, hi = Number.MAX_SAFE_INTEGER) =>
  typeof v === 'number' && Number.isFinite(v) ? Math.max(lo, Math.min(hi, v)) : d;
const int = (v: unknown, d: number, lo = 0, hi = Number.MAX_SAFE_INTEGER) => Math.floor(num(v, d, lo, hi));
const bool = (v: unknown, d: boolean) => (typeof v === 'boolean' ? v : d);

/** v1 → v2 */
export function migrateV1(v1: Raw, now: number): Raw {
  const up = isObj(v1.upgrades) ? v1.upgrades : {};
  // v1 은 'health'/'damage'/'move' 라는 이름을 썼다
  const rename: Record<string, MetaId> = { health: 'hp', damage: 'power', move: 'speed', magnet: 'magnet' };
  const meta: Raw = {};
  for (const [k, v] of Object.entries(up)) if (rename[k]) meta[rename[k]] = v;
  const lastOnline = num(v1.lastOnline, now);
  return {
    version: 2,
    shards: v1.coins,
    meta,
    unlocked: Array.isArray(v1.unlocked) ? v1.unlocked : ['lumi'],
    selected: 'lumi',
    idle: { level: 1, stored: 0, lastTickAt: lastOnline, lastSeenAt: lastOnline },
    best: { time: v1.bestTime, kills: 0, level: 0 },
    ads: { removed: v1.noAds === true, runsSinceInterstitial: 0 },
    settings: { lang: v1.lang },
  };
}

/** 버전별로 차례로 올린다. 알 수 없는 버전이면 null */
export function migrate(raw: Raw, now: number): Raw | null {
  let r = raw;
  if (r.version === 1) r = migrateV1(r, now);
  if (r.version !== SAVE_VERSION) return null;
  return r;
}

/** 형식·범위 검증. 어떤 입력이 와도 유효한 SaveData 를 돌려준다. */
export function sanitize(r: Raw, now: number): SaveData {
  const d = defaultSave(now);
  const meta = { ...d.meta };
  if (isObj(r.meta)) for (const id of META_IDS) meta[id] = int(r.meta[id], 0, 0, metaMax(id));
  const unlocked = Array.isArray(r.unlocked) ? (r.unlocked.filter((x) => CHAR_IDS.includes(x as CharacterId)) as CharacterId[]) : [];
  if (!unlocked.includes('lumi')) unlocked.unshift('lumi');
  const selected = unlocked.includes(r.selected as CharacterId) ? (r.selected as CharacterId) : 'lumi';
  const purchases = Array.isArray(r.purchases) ? [...new Set(r.purchases.filter((x): x is string => typeof x === 'string'))] : [];
  const costume = { ...d.costume };
  const ownsCostumes = purchases.some((p) => p.endsWith('costume_pack'));
  if (isObj(r.costume)) for (const id of CHAR_IDS) costume[id] = ownsCostumes ? int(r.costume[id], 0, 0, 3) : 0;
  const idle = isObj(r.idle) ? r.idle : {};
  const lastSeenAt = num(idle.lastSeenAt, now);
  const best = isObj(r.best) ? r.best : {};
  const stats = isObj(r.stats) ? r.stats : {};
  const ads = isObj(r.ads) ? r.ads : {};
  const st = isObj(r.settings) ? r.settings : {};
  return {
    version: SAVE_VERSION,
    shards: int(r.shards, 0),
    meta,
    unlocked: [...new Set(unlocked)],
    selected,
    costume,
    idle: {
      level: int(idle.level, 1, 1, IDLE_MAX_LEVEL),
      stored: num(idle.stored, 0, 0, 1e7),
      lastTickAt: Math.min(num(idle.lastTickAt, now), lastSeenAt),
      lastSeenAt,
    },
    best: { time: int(best.time, 0, 0, 300), kills: int(best.kills, 0), level: int(best.level, 0, 0, 999) },
    stats: { runs: int(stats.runs, 0), wins: int(stats.wins, 0), totalKills: int(stats.totalKills, 0), totalShards: int(stats.totalShards, 0) },
    ads: { removed: bool(ads.removed, false), runsSinceInterstitial: int(ads.runsSinceInterstitial, 0, 0, 100) },
    purchases,
    settings: {
      lang: st.lang === 'en' ? 'en' : st.lang === 'ko' ? 'ko' : d.settings.lang,
      sound: bool(st.sound, true),
      shake: bool(st.shake, true),
      lowFx: bool(st.lowFx, false),
    },
  };
}

export interface LoadResult {
  data: SaveData;
  status: 'new' | 'loaded' | 'migrated' | 'corrupt';
}

export function loadSave(storage: StorageLike | null, now: number, defaultLang: Lang = 'ko'): LoadResult {
  const fresh = () => defaultSave(now, defaultLang);
  if (!storage) return { data: fresh(), status: 'new' };
  let text: string | null = null;
  try {
    text = storage.getItem(SAVE_KEY);
  } catch {
    return { data: fresh(), status: 'new' };
  }
  if (!text) return { data: fresh(), status: 'new' };
  try {
    const raw = JSON.parse(text);
    if (!isObj(raw)) throw new Error('not an object');
    const fromVersion = raw.version;
    const m = migrate(raw, now);
    if (!m) throw new Error(`unknown version ${String(fromVersion)}`);
    const data = sanitize(m, now);
    if (!(isObj(m.settings) && (m.settings.lang === 'ko' || m.settings.lang === 'en'))) data.settings.lang = defaultLang;
    return { data, status: fromVersion === SAVE_VERSION ? 'loaded' : 'migrated' };
  } catch {
    try {
      storage.setItem(`${SAVE_KEY}.corrupt`, text);
    } catch {
      /* 백업 실패는 무시 */
    }
    return { data: fresh(), status: 'corrupt' };
  }
}

export function writeSave(storage: StorageLike | null, data: SaveData): boolean {
  if (!storage) return false;
  try {
    storage.setItem(SAVE_KEY, JSON.stringify(data));
    return true;
  } catch {
    return false;
  }
}

/** 메모리 저장소 (테스트·localStorage 불가 환경용) */
export class MemoryStorage implements StorageLike {
  private m = new Map<string, string>();
  getItem(k: string) {
    return this.m.has(k) ? this.m.get(k)! : null;
  }
  setItem(k: string, v: string) {
    this.m.set(k, v);
  }
  removeItem(k: string) {
    this.m.delete(k);
  }
}
