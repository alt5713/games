/**
 * localStorage 저장. 버전 키를 두고, 예전 형식은 migrate() 로 올린 뒤 sanitize() 로 값을 검증한다.
 * 손상된 데이터는 지우지 않고 '<키>.corrupt' 로 백업한 뒤 새로 시작한다.
 *
 * 변조 방어(v3~): 저장 본문은 { version, sum, data } 봉투에 담고 sum = 체크섬(소금 + JSON(data)).
 * 체크섬이 맞지 않거나 봉투를 떼어 낸 v3+ 본문이면 '변조'로 보고
 * '<키>.tampered' 로 백업한 뒤 설정만 남기고 새로 시작한다. 클라이언트 체크섬이라 단순 편집을 막는 수준이며
 * (소금이 번들에 들어 있음) 서버 검증은 README 'Open questions' 참고.
 */
import { newIdleState, capAmount, IDLE_MAX_LEVEL, type IdleState } from './idle';
import type { Lang } from './i18n';
import { CHARACTERS, type CharacterId } from '../data/characters';
import { META_IDS, metaMax, type MetaId } from '../data/meta';
import { STAGE_IDS, stageUnlocked, type StageId } from '../data/stages';
import { MISSIONS, TUTORIAL_STEPS, dayKey, newDaily, type DailyState, type TutorialState } from './retention';

export const SAVE_KEY = 'starroad.survivor.save';
export const SAVE_VERSION = 3;
/** 이 기기에서 마지막으로 쓴 저장 형식 버전 (진단용) */
export const SAVE_VER_KEY = `${SAVE_KEY}.v`;
const SALT = 'starroad-survivor/save/v3';
/** 값의 상한 (범위 검사) */
export const LIMITS = { shards: 10_000_000, kills: 10_000_000, runs: 1_000_000 } as const;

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
  /** 색약 모드: 고대비 색·모양 구분 (폴리싱 P8) */
  colorblind: boolean;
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
  stats: { runs: number; wins: number; totalKills: number; totalShards: number; bosses: number; evolutions: number; missionsDone: number };
  ads: { removed: boolean; runsSinceInterstitial: number };
  /** 구매한 비소모성 상품 ID */
  purchases: string[];
  settings: Settings;
  /** 스테이지 선택·완주 기록 (폴리싱 P5) */
  stage: { selected: StageId; cleared: StageId[] };
  /** 첫 플레이 튜토리얼 (폴리싱 P6) */
  tutorial: TutorialState;
  /** 오늘의 미션 */
  daily: DailyState;
  /** 보상을 받은 업적 ID */
  achievements: string[];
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
    stats: { runs: 0, wins: 0, totalKills: 0, totalShards: 0, bosses: 0, evolutions: 0, missionsDone: 0 },
    ads: { removed: false, runsSinceInterstitial: 0 },
    purchases: [],
    settings: { lang, sound: true, shake: true, lowFx: false, colorblind: false },
    stage: { selected: 'street', cleared: [] },
    tutorial: { step: 0, done: false },
    daily: newDaily(dayKey(now)),
    achievements: [],
  };
}

type Raw = Record<string, unknown>;
const isObj = (v: unknown): v is Raw => typeof v === 'object' && v !== null && !Array.isArray(v);
const num = (v: unknown, d: number, lo = 0, hi = Number.MAX_SAFE_INTEGER) =>
  typeof v === 'number' && Number.isFinite(v) ? Math.max(lo, Math.min(hi, v)) : d;
const int = (v: unknown, d: number, lo = 0, hi = Number.MAX_SAFE_INTEGER) => Math.floor(num(v, d, lo, hi));
const bool = (v: unknown, d: boolean) => (typeof v === 'boolean' ? v : d);

/** 체크섬 (cyrb53, 16진수 14자리). 보안 해시가 아니라 단순 변조 탐지용. */
export function checksum(text: string): string {
  const str = SALT + text;
  let h1 = 0xdeadbeef;
  let h2 = 0x41c6ce57;
  for (let i = 0; i < str.length; i++) {
    const ch = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 2654435761);
    h2 = Math.imul(h2 ^ ch, 1597334677);
  }
  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
  return (4294967296 * (2097151 & h2) + (h1 >>> 0)).toString(16).padStart(14, '0');
}

/** 저장소에 쓰는 문자열 (봉투 + 체크섬) */
export function encodeSave(data: SaveData): string {
  const body = JSON.stringify(data);
  return `{"version":${SAVE_VERSION},"sum":"${checksum(body)}","data":${body}}`;
}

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

/** v2 → v3: 필드 변화는 없고 봉투(체크섬)만 바뀐다. 새 필드는 sanitize 가 기본값으로 채운다. */
export function migrateV2(v2: Raw): Raw {
  return { ...v2, version: 3 };
}

/** 버전별로 차례로 올린다. 알 수 없는 버전이면 null */
export function migrate(raw: Raw, now: number): Raw | null {
  let r = raw;
  if (r.version === 1) r = migrateV1(r, now);
  if (r.version === 2) r = migrateV2(r);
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
  const bestTime = int(best.time, 0, 0, 300);
  const idleLevel = int(idle.level, 1, 1, IDLE_MAX_LEVEL);
  const stats = isObj(r.stats) ? r.stats : {};
  const ads = isObj(r.ads) ? r.ads : {};
  const st = isObj(r.settings) ? r.settings : {};
  const sg = isObj(r.stage) ? r.stage : {};
  const cleared = Array.isArray(sg.cleared) ? [...new Set(sg.cleared.filter((x): x is StageId => STAGE_IDS.includes(x as StageId)))] : [];
  // 예전 저장(스테이지 기록 없음)이라도 완주한 적이 있으면 스테이지 1 완주로 본다
  if (int(stats.wins, 0) > 0 && !cleared.includes('street')) cleared.unshift('street');
  const selStage = STAGE_IDS.includes(sg.selected as StageId) && stageUnlocked(sg.selected as StageId, cleared) ? (sg.selected as StageId) : 'street';
  return {
    version: SAVE_VERSION,
    shards: int(r.shards, 0, 0, LIMITS.shards),
    meta,
    unlocked: [...new Set(unlocked)],
    selected,
    costume,
    idle: {
      level: idleLevel,
      // 쌓인 양은 현재 연습실 한도를 넘을 수 없다
      stored: num(idle.stored, 0, 0, capAmount(idleLevel, bestTime)),
      lastTickAt: Math.min(num(idle.lastTickAt, now), lastSeenAt),
      lastSeenAt,
    },
    best: { time: bestTime, kills: int(best.kills, 0, 0, LIMITS.kills), level: int(best.level, 0, 0, 999) },
    stats: {
      runs: int(stats.runs, 0, 0, LIMITS.runs),
      // 완주 수는 판 수를 넘을 수 없다
      wins: int(stats.wins, 0, 0, int(stats.runs, 0, 0, LIMITS.runs)),
      totalKills: int(stats.totalKills, 0, 0, LIMITS.kills * 100),
      totalShards: int(stats.totalShards, 0, 0, LIMITS.shards * 100),
      bosses: int(stats.bosses, 0, 0, LIMITS.runs * 10),
      evolutions: int(stats.evolutions, 0, 0, LIMITS.runs * 10),
      missionsDone: int(stats.missionsDone, 0, 0, LIMITS.runs * 10),
    },
    ads: { removed: bool(ads.removed, false), runsSinceInterstitial: int(ads.runsSinceInterstitial, 0, 0, 100) },
    purchases,
    settings: {
      lang: st.lang === 'en' ? 'en' : st.lang === 'ko' ? 'ko' : d.settings.lang,
      sound: bool(st.sound, true),
      shake: bool(st.shake, true),
      lowFx: bool(st.lowFx, false),
      colorblind: bool(st.colorblind, false),
    },
    stage: { selected: selStage, cleared },
    tutorial: sanitizeTutorial(r.tutorial, int(stats.runs, 0)),
    daily: sanitizeDaily(r.daily, now),
    achievements: Array.isArray(r.achievements) ? [...new Set(r.achievements.filter((x): x is string => typeof x === 'string'))].slice(0, 64) : [],
  };
}

function sanitizeTutorial(v: unknown, runs: number): TutorialState {
  // 튜토리얼 기록이 없는 예전 저장이라도 이미 플레이했다면 끝낸 것으로 본다
  if (!isObj(v)) return runs > 0 ? { step: TUTORIAL_STEPS, done: true } : { step: 0, done: false };
  const done = bool(v.done, false);
  return { step: done ? TUTORIAL_STEPS : int(v.step, 0, 0, TUTORIAL_STEPS - 1), done };
}

function sanitizeDaily(v: unknown, now: number): DailyState {
  if (!isObj(v) || typeof v.day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v.day)) return newDaily(dayKey(now));
  const ids = Array.isArray(v.ids) ? v.ids.filter((x): x is string => MISSIONS.some((m) => m.id === x)).slice(0, 3) : [];
  if (ids.length === 0) return newDaily(v.day);
  const progress: Record<string, number> = {};
  const raw = isObj(v.progress) ? v.progress : {};
  for (const id of ids) if (raw[id] !== undefined) progress[id] = int(raw[id], 0, 0, MISSIONS.find((m) => m.id === id)!.target);
  const claimed = Array.isArray(v.claimed) ? [...new Set(v.claimed.filter((x): x is string => ids.includes(x as string)))] : [];
  return { day: v.day, ids, progress, claimed };
}

export interface LoadResult {
  data: SaveData;
  status: 'new' | 'loaded' | 'migrated' | 'corrupt' | 'tampered';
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
  const backup = (suffix: string) => {
    try {
      storage.setItem(`${SAVE_KEY}.${suffix}`, text!);
    } catch {
      /* 백업 실패는 무시 */
    }
  };
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    backup('corrupt');
    return { data: fresh(), status: 'corrupt' };
  }
  if (!isObj(raw)) {
    backup('corrupt');
    return { data: fresh(), status: 'corrupt' };
  }
  let body: Raw;
  if ('sum' in raw || 'data' in raw) {
    // v3+ 봉투: 체크섬 확인 (봉투 모양이 깨졌거나 체크섬이 다르면 변조)
    if (typeof raw.sum !== 'string' || !isObj(raw.data) || raw.sum !== checksum(JSON.stringify(raw.data))) return tampered(raw.data ?? raw, fresh(), backup);
    body = raw.data;
  } else if (raw.version === 1 || raw.version === 2) {
    // 체크섬 없는 예전 형식(v1/v2). 배포 직후 아직 열려 있던 옛 탭·롤백 배포가 쓴 정상 데이터일 수 있으므로
    // 변조로 보지 않고 마이그레이션한다 (값은 sanitize 범위 검사를 거친다). 출시 후 이 경로를 막을지는 README 질문 참고.
    body = raw;
  } else if (raw.version === SAVE_VERSION) {
    // 봉투 없는 v3 본문 = 체크섬을 떼어 낸 것 → 변조
    return tampered(raw, fresh(), backup);
  } else {
    backup('corrupt');
    return { data: fresh(), status: 'corrupt' };
  }
  const fromVersion = body.version;
  const m = migrate(body, now);
  if (!m) {
    backup('corrupt');
    return { data: fresh(), status: 'corrupt' };
  }
  const data = sanitize(m, now);
  if (!(isObj(m.settings) && (m.settings.lang === 'ko' || m.settings.lang === 'en'))) data.settings.lang = defaultLang;
  return { data, status: fromVersion === SAVE_VERSION ? 'loaded' : 'migrated' };
}

/** 변조: 백업 후 새로 시작하되 설정(언어·소리 등 진행과 무관한 값)만 살린다. 구매는 '구매 복원'으로 되찾는다. */
function tampered(body: unknown, fresh: SaveData, backup: (suffix: string) => void): LoadResult {
  backup('tampered');
  if (isObj(body) && isObj(body.settings)) fresh.settings = sanitize({ settings: body.settings }, 0).settings;
  return { data: fresh, status: 'tampered' };
}

export function writeSave(storage: StorageLike | null, data: SaveData): boolean {
  if (!storage) return false;
  try {
    storage.setItem(SAVE_KEY, encodeSave(data));
    storage.setItem(SAVE_VER_KEY, String(SAVE_VERSION));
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
