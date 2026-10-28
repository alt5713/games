/**
 * localStorage 진행 저장. 버전 키 + 마이그레이션 + 변조 방어(체크섬·범위 검사).
 * v1 = 프로토타입 형식 { v: 1, level: 다음 레벨(1-based), coins, sound } (키 'beatConveyor.v1')
 * v2 = MVP 형식 (키 SAVE_KEY, 평문 SaveData, version: 2)
 * v3 = 현재 형식 (키 SAVE_KEY, 봉투 { v: 3, d: SaveData, s: 체크섬 })
 *
 * 체크섬은 클라이언트에 있는 솔트로 계산하므로 '손으로 숫자만 바꾸는' 변조를 막는 억지력일 뿐이다.
 * 실제 결제·랭킹처럼 돈이 걸린 값은 서버 검증이 필요하다 (README '사람이 해야 할 일').
 */
import type { BoosterKind } from './engine';
import type { Lang } from './i18n';

export const SAVE_KEY = 'starroad.beatConveyor.save';
export const LEGACY_V1_KEY = 'beatConveyor.v1';
/** 읽을 수 없거나(미래 버전 등) 변조된 원본을 덮어쓰기 전에 보관하는 키 */
export const BACKUP_KEY = 'starroad.beatConveyor.save.bak';
export const SAVE_VERSION = 3;
/** v3 로 한 번이라도 저장했다는 표시. 이후 v1/v2 형식이 나타나면 '되돌린 변조'로 본다 (체크섬 우회 방지) */
export const V3_MARKER_KEY = 'starroad.beatConveyor.v3';

/** 범위 상한 (정상 플레이로 도달할 수 없는 값은 잘라낸다) */
export const LIMITS = {
  stars: 999_999,
  boosters: 99,
  levels: 1000,
  audioOffsetMs: 250,
  counter: 10_000_000,
} as const;

export interface SaveSettings {
  lang: Lang | null;
  sfx: boolean;
  music: boolean;
  /** 색 기호/패턴 표시 (색약 보조) */
  glyphs: boolean;
  /** 오디오 지연 보정(ms). +면 소리가 늦게 들리는 기기 → 판정 기준을 늦춘다 */
  audioOffsetMs: number;
  /** 화면 흔들림·번쩍임 줄이기 */
  reduceMotion: boolean;
  /** 장착한 로봇 꾸미기 스킨 (classic | shades | stars). 해금 여부는 영수증으로 판단 */
  skin: string;
}

export interface SaveData {
  version: 3;
  stars: number;
  /** 플레이 가능한 가장 높은 레벨 인덱스 (0-based) */
  unlocked: number;
  cleared: number[];
  perfect: number[];
  /** 레벨별 최고 등급 ★1~3 (키 = 레벨 인덱스) */
  best: Record<number, number>;
  boosters: Record<BoosterKind, number>;
  daily: { lastClaim: string | null; streak: number };
  ads: { removed: boolean; clearsSinceInterstitial: number };
  purchases: string[];
  settings: SaveSettings;
  stats: { plays: number; wins: number; losses: number; perfectHits: number; bestCombo: number };
  /** 튜토리얼 완료 단계 수 (0..3, 3 = 완료) */
  tutorial: number;
  /** 달성한 업적 ID */
  achievements: string[];
  /** 일일 도전: 마지막 클리어 날짜, 연속 일수, 누적 */
  challenge: { lastDate: string | null; streak: number; total: number };
}

export interface MigrateOptions {
  /** 레벨 수 (범위 검사용). 생략하면 LIMITS.levels */
  levelCount?: number;
  /** 알려진 상품 ID. 지정하면 모르는 ID 는 버린다 */
  knownProducts?: readonly string[];
  /** 광고 제거를 주는 상품 ID. 지정하면 ads.removed 는 이 영수증이 있을 때만 true */
  removeAdsProducts?: readonly string[];
}

export function defaultSave(): SaveData {
  return {
    version: 3,
    stars: 50,
    unlocked: 0,
    cleared: [],
    perfect: [],
    best: {},
    boosters: { extraSlot: 1, remix: 1, scout: 1 },
    daily: { lastClaim: null, streak: 0 },
    ads: { removed: false, clearsSinceInterstitial: 0 },
    purchases: [],
    settings: { lang: null, sfx: true, music: true, glyphs: false, audioOffsetMs: 0, reduceMotion: false, skin: 'classic' },
    stats: { plays: 0, wins: 0, losses: 0, perfectHits: 0, bestCombo: 0 },
    tutorial: 0,
    achievements: [],
    challenge: { lastDate: null, streak: 0, total: 0 },
  };
}

const num = (v: unknown, d: number, min = 0, max: number = LIMITS.counter) =>
  typeof v === 'number' && Number.isFinite(v) ? Math.min(max, Math.max(min, Math.floor(v))) : d;
const bool = (v: unknown, d: boolean) => (typeof v === 'boolean' ? v : d);
const intList = (v: unknown, max: number) =>
  Array.isArray(v) ? [...new Set(v.filter((x) => Number.isInteger(x) && x >= 0 && x < max) as number[])].sort((a, b) => a - b) : [];
const obj = (v: unknown) => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : {});

/** v1 → 최신 */
export function migrateV1(raw: { level?: unknown; coins?: unknown; sound?: unknown }, opts: MigrateOptions = {}): SaveData {
  const s = defaultSave();
  const maxLevels = opts.levelCount ?? LIMITS.levels;
  const next = num(raw.level, 1, 1, maxLevels);
  s.unlocked = next - 1;
  s.cleared = Array.from({ length: next - 1 }, (_, i) => i);
  s.stars = num(raw.coins, s.stars, 0, LIMITS.stars);
  const sound = bool(raw.sound, true);
  s.settings.sfx = sound;
  s.settings.music = sound;
  s.tutorial = 3;
  return s;
}

/** v2/v3 본문을 범위 검사해 최신 SaveData 로 만든다. */
function normalize(r: Record<string, unknown>, opts: MigrateOptions): SaveData {
  const d = defaultSave();
  const maxLevels = Math.max(1, Math.min(LIMITS.levels, opts.levelCount ?? LIMITS.levels));
  const b = obj(r.boosters);
  const daily = obj(r.daily);
  const ads = obj(r.ads);
  const st = obj(r.settings);
  const stats = obj(r.stats);
  const cleared = intList(r.cleared, maxLevels);
  const best: Record<number, number> = {};
  for (const [k, v] of Object.entries(obj(r.best))) {
    const i = Number(k);
    if (Number.isInteger(i) && cleared.includes(i)) best[i] = num(v, 1, 1, 3);
  }
  for (const i of cleared) if (!best[i]) best[i] = 1;
  let purchases = Array.isArray(r.purchases) ? [...new Set(r.purchases.filter((x) => typeof x === 'string') as string[])] : [];
  if (opts.knownProducts) purchases = purchases.filter((p) => opts.knownProducts!.includes(p));
  const removedClaim = bool(ads.removed, false);
  const removed = opts.removeAdsProducts ? removedClaim && purchases.some((p) => opts.removeAdsProducts!.includes(p)) : removedClaim;
  const ch = obj(r.challenge);
  const isDate = (v: unknown) => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v);
  const wins = num(stats.wins, 0);
  const losses = num(stats.losses, 0);
  return {
    version: 3,
    stars: num(r.stars, d.stars, 0, LIMITS.stars),
    unlocked: num(r.unlocked, 0, 0, maxLevels - 1),
    cleared,
    // 퍼펙트는 클리어한 레벨에만
    perfect: intList(r.perfect, maxLevels).filter((i) => cleared.includes(i)),
    best,
    boosters: {
      extraSlot: num(b.extraSlot, 0, 0, LIMITS.boosters),
      remix: num(b.remix, 0, 0, LIMITS.boosters),
      scout: num(b.scout, 0, 0, LIMITS.boosters),
    },
    daily: {
      lastClaim: typeof daily.lastClaim === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(daily.lastClaim) ? daily.lastClaim : null,
      streak: num(daily.streak, 0, 0, 7),
    },
    ads: { removed, clearsSinceInterstitial: num(ads.clearsSinceInterstitial, 0, 0, 1000) },
    purchases,
    settings: {
      lang: st.lang === 'ko' || st.lang === 'en' ? st.lang : null,
      sfx: bool(st.sfx, true),
      music: bool(st.music, true),
      glyphs: bool(st.glyphs, false),
      audioOffsetMs: num(st.audioOffsetMs, 0, -LIMITS.audioOffsetMs, LIMITS.audioOffsetMs),
      reduceMotion: bool(st.reduceMotion, false),
      skin: st.skin === 'shades' || st.skin === 'stars' ? st.skin : 'classic',
    },
    stats: {
      // 판 수는 승패 합보다 작을 수 없다
      plays: Math.max(num(stats.plays, 0), wins + losses),
      wins,
      losses,
      perfectHits: num(stats.perfectHits, 0),
      bestCombo: num(stats.bestCombo, 0, 0, 100_000),
    },
    // v2 에는 없던 필드: 기존 사용자는 이미 플레이했으므로 튜토리얼을 건너뛴다
    tutorial: r.version === 2 ? 3 : num(r.tutorial, 0, 0, 3),
    achievements: Array.isArray(r.achievements) ? [...new Set(r.achievements.filter((x) => typeof x === 'string' && /^[a-z0-9_]{1,40}$/.test(x)) as string[])] : [],
    challenge: {
      lastDate: isDate(ch.lastDate) ? (ch.lastDate as string) : null,
      streak: num(ch.streak, 0, 0, 10_000),
      total: num(ch.total, 0, 0, LIMITS.counter),
    },
  };
}

/** 어떤 입력이 와도 유효한 최신 SaveData 를 돌려준다 (v1 / v2 평문 / v3 본문). */
export function migrate(raw: unknown, opts: MigrateOptions = {}): SaveData {
  if (!raw || typeof raw !== 'object') return defaultSave();
  const r = raw as Record<string, unknown>;
  if (r.v === 1) return migrateV1(r, opts);
  if (r.version !== 2 && r.version !== 3) return defaultSave();
  return normalize(r, opts);
}

// ---- 체크섬 ----

const SALT = 'starroad/beat-conveyor/v3';

/** FNV-1a 32bit (솔트 포함) → 8자리 hex. 암호학적 보장은 없음 (억지력 용도). */
export function checksum(payload: string): string {
  let h = 0x811c9dc5;
  const s = SALT + payload;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(16).padStart(8, '0');
}

export interface SaveEnvelope {
  v: 3;
  d: SaveData;
  s: string;
}

export function encodeSave(data: SaveData): string {
  const body = JSON.stringify(data);
  return `{"v":3,"d":${body},"s":"${checksum(body)}"}`;
}

/**
 * 체크섬이 맞지 않는 v3 저장: 진행(클리어·설정)은 유지하되 재화는 기본값으로, 광고 제거는 영수증으로만.
 * (손으로 별/부스터를 늘리는 변조는 무효가 되고, 정상 플레이 진행은 잃지 않는다)
 */
export function sanitizeTampered(s: SaveData): SaveData {
  const d = defaultSave();
  return {
    ...s,
    stars: Math.min(s.stars, d.stars),
    boosters: {
      extraSlot: Math.min(s.boosters.extraSlot, d.boosters.extraSlot),
      remix: Math.min(s.boosters.remix, d.boosters.remix),
      scout: Math.min(s.boosters.scout, d.boosters.scout),
    },
    ads: { ...s.ads, removed: false },
    purchases: [],
  };
}

export type LoadIntegrity = 'ok' | 'new' | 'migrated' | 'tampered' | 'corrupt' | 'future';

export interface LoadResult {
  data: SaveData;
  integrity: LoadIntegrity;
}

function backup(storage: StorageLike, raw: string) {
  try {
    storage.setItem(BACKUP_KEY, raw);
  } catch {
    // 무시
  }
}

/** 저장을 읽고 상태(정상/마이그레이션/변조/손상)를 함께 돌려준다. */
export function loadSaveDetailed(storage: StorageLike | null, opts: MigrateOptions = {}): LoadResult {
  if (!storage) return { data: defaultSave(), integrity: 'new' };
  let cur: string | null = null;
  try {
    cur = storage.getItem(SAVE_KEY);
    if (cur) {
      const parsed = JSON.parse(cur) as Record<string, unknown>;
      if (parsed && parsed.v === 3 && parsed.d && typeof parsed.s === 'string') {
        const body = JSON.stringify(parsed.d);
        const data = migrate(parsed.d, opts);
        if (checksum(body) !== parsed.s) {
          backup(storage, cur);
          return { data: sanitizeTampered(data), integrity: 'tampered' };
        }
        return { data, integrity: 'ok' };
      }
      if (parsed && parsed.version === 2) {
        const data = migrate(parsed, opts);
        // v3 를 쓴 적이 있는 기기에 체크섬 없는 v2 가 있으면 손으로 만든 저장 → 재화 초기화
        if (storage.getItem(V3_MARKER_KEY)) {
          backup(storage, cur);
          return { data: sanitizeTampered(data), integrity: 'tampered' };
        }
        return { data, integrity: 'migrated' };
      }
      // 알 수 없는(미래) 버전: 덮어쓰기 전에 원본을 보관
      backup(storage, cur);
      return { data: defaultSave(), integrity: typeof parsed?.v === 'number' && parsed.v > SAVE_VERSION ? 'future' : 'corrupt' };
    }
    const legacy = storage.getItem(LEGACY_V1_KEY);
    if (legacy) {
      const raw = migrate(JSON.parse(legacy), opts);
      const tampered = !!storage.getItem(V3_MARKER_KEY);
      const s = tampered ? sanitizeTampered(raw) : raw;
      writeSave(storage, s);
      storage.removeItem(LEGACY_V1_KEY);
      return { data: s, integrity: tampered ? 'tampered' : 'migrated' };
    }
  } catch {
    // 손상된 저장 → 원본 보관 후 초기값
    if (cur) backup(storage, cur);
    return { data: defaultSave(), integrity: 'corrupt' };
  }
  return { data: defaultSave(), integrity: 'new' };
}

export function loadSave(storage: StorageLike | null, opts: MigrateOptions = {}): SaveData {
  return loadSaveDetailed(storage, opts).data;
}

export function writeSave(storage: StorageLike | null, data: SaveData): void {
  try {
    storage?.setItem(SAVE_KEY, encodeSave(data));
    storage?.setItem(V3_MARKER_KEY, '1');
  } catch {
    // 저장 공간 부족/비공개 모드 → 조용히 무시
  }
}

export interface StorageLike {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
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
