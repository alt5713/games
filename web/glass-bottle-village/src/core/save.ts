import type { Cell, LayerId, SaveState } from './types';
import { createInitialState, emptyCells, emptyMaterials, SAVE_VERSION } from './state';
import { hashString } from './rng';
import { NEIGHBORS } from '../data/neighbors';
import { CELLS_PER_LAYER } from '../data/layers';
import { PLANT_BY_ID } from '../data/plants';
import { ITEM_BY_ID } from '../data/items';

export const SAVE_KEY = 'gbv.save';
export const BACKUP_KEY = 'gbv.save.bak';

export interface KV { getItem(k: string): string | null; setItem(k: string, v: string): void }

/* eslint-disable @typescript-eslint/no-explicit-any */
/**
 * 버전별 마이그레이션. migrations[n]은 v{n} → v{n+1}.
 * v1(개발 초기 형식): garden/openLayers/inventory 묶음 → v2: layers/seeds/produce/materials/items 분리, 홈 화면 안내 플래그.
 */
export const migrations: Record<number, (s: any) => any> = {
  1: (s) => {
    const layers: Record<LayerId, { open: boolean; cells: Cell[] }> = {
      soil: { open: true, cells: s.garden?.soil ?? emptyCells() },
      moss: { open: (s.openLayers ?? []).includes('moss'), cells: s.garden?.moss ?? emptyCells() },
      sky: { open: (s.openLayers ?? []).includes('sky'), cells: s.garden?.sky ?? emptyCells() },
    };
    const inv = s.inventory ?? {};
    const out = { ...s, v: 2, layers, seeds: inv.seeds ?? {}, produce: inv.produce ?? {}, materials: inv.materials ?? {}, items: inv.items ?? {}, homeHintShown: false };
    delete out.garden; delete out.openLayers; delete out.inventory;
    return out;
  },
};

/** 빠진 값 채우기·잘못된 값 고치기(앞으로 필드가 늘어도 안전하게) */
export function normalize(raw: any, now: number): SaveState {
  const base = createInitialState(now);
  const s: any = { ...base, ...raw };
  s.v = SAVE_VERSION;
  for (const k of ['seeds', 'produce', 'items', 'plantDex'] as const) s[k] = typeof raw[k] === 'object' && raw[k] ? raw[k] : base[k];
  s.materials = { ...emptyMaterials(), ...(raw.materials ?? {}) };
  s.stats = { ...base.stats, ...(raw.stats ?? {}) };
  s.shop = { ...base.shop, ...(raw.shop ?? {}) };
  s.shop.owned = Array.isArray(s.shop.owned) ? s.shop.owned.filter((x: unknown) => typeof x === 'string') : [];
  for (const k of ['seeds', 'produce', 'items'] as const) {
    s[k] = Object.fromEntries(Object.entries(s[k]).filter(([id, n]) => (k === 'items' ? ITEM_BY_ID[id] : PLANT_BY_ID[id]) && Number.isFinite(n) && (n as number) > 0).map(([id, n]) => [id, Math.floor(n as number)]));
  }
  for (const m of Object.keys(s.materials)) s.materials[m] = Math.max(0, Math.floor(Number(s.materials[m]) || 0));
  if (typeof s.lastDay !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(s.lastDay)) s.lastDay = base.lastDay;
  s.layers = {} as SaveState['layers'];
  for (const id of ['soil', 'moss', 'sky'] as LayerId[]) {
    const L = raw.layers?.[id];
    const cells: Cell[] = Array.isArray(L?.cells) ? L.cells.slice(0, CELLS_PER_LAYER) : emptyCells();
    while (cells.length < CELLS_PER_LAYER) cells.push({});
    // 모르는 식물·가구는 버린다(데이터가 바뀌어도 깨지지 않게)
    s.layers[id] = {
      open: id === 'soil' ? true : !!L?.open,
      cells: cells.map((c) => {
        const o: Cell = {};
        if (c?.plant && PLANT_BY_ID[c.plant.id] && Number.isFinite(c.plant.plantedAt)) o.plant = { id: c.plant.id, plantedAt: c.plant.plantedAt, watered: !!c.plant.watered };
        if (c?.item && ITEM_BY_ID[c.item.id]) o.item = { id: c.item.id, rot: ((c.item.rot | 0) % 4) as 0 | 1 | 2 | 3 };
        return o;
      }),
    };
  }
  s.neighbors = {};
  for (const n of NEIGHBORS) {
    const ns = raw.neighbors?.[n.id];
    s.neighbors[n.id] = {
      status: ['unknown', 'met', 'resident'].includes(ns?.status) ? ns.status : 'unknown',
      hints: Array.isArray(ns?.hints) ? ns.hints.filter((h: string) => ['layer', 'plant', 'decor'].includes(h)) : [],
      intimacy: Math.max(0, Math.min(10, Number(ns?.intimacy) || 0)),
      ...(ns?.lastChatDay ? { lastChatDay: String(ns.lastChatDay) } : {}),
      ...(ns?.movedInAt ? { movedInAt: Number(ns.movedInAt) } : {}),
    };
  }
  if (s.guest && !NEIGHBORS.some((n) => n.id === s.guest.id)) s.guest = null;
  s.claimedSeedCodes = Array.isArray(raw.claimedSeedCodes) ? raw.claimedSeedCodes.filter((x: unknown) => typeof x === 'string').slice(-200) : [];
  if (s.guest && (typeof s.guest !== 'object' || s.neighbors[s.guest.id]?.status === 'resident')) s.guest = null;
  if (s.guest) s.guest = { id: s.guest.id, arrivedAt: Number(s.guest.arrivedAt) || now, gifted: !!s.guest.gifted };
  for (const k of ['createdAt', 'lastSeen', 'maxSeen', 'nextGuestAt', 'waterCharges', 'tutorial', 'rng'] as const) {
    if (!Number.isFinite(s[k])) s[k] = base[k];
  }
  s.waterCharges = Math.max(0, Math.min(99, Math.floor(s.waterCharges)));
  s.tutorial = Math.max(0, Math.min(6, Math.floor(s.tutorial)));
  s.lang = s.lang === 'en' ? 'en' : 'ko';
  s.bigText = !!s.bigText;
  s.calm = !!s.calm;
  s.sound = s.sound !== false;
  return s as SaveState;
}

export function migrate(raw: any, now: number): SaveState {
  if (!raw || typeof raw !== 'object') throw new Error('bad save');
  let s = raw;
  let v = Number(s.v) || 1;
  if (v > SAVE_VERSION) throw new Error('newer save');
  while (v < SAVE_VERSION) {
    const m = migrations[v];
    if (!m) throw new Error('no migration ' + v);
    s = m(s);
    v = s.v;
  }
  return normalize(s, now);
}
/* eslint-enable @typescript-eslint/no-explicit-any */

export function serialize(state: SaveState): string {
  return JSON.stringify(state);
}

export function loadState(store: KV, now: number): SaveState | null {
  return loadSave(store, now).state;
}

/** 저장된 병이 이 게임보다 새 버전 형식인지(오프라인에서 옛 버전이 열린 경우) */
function isNewerText(txt: string | null): boolean {
  if (!txt) return false;
  try { return Number(JSON.parse(txt)?.v) > SAVE_VERSION; } catch { return false; }
}

/**
 * 불러오기. newer=true 면 저장이 더 새 버전 형식이라 읽지 못한 것이므로,
 * 화면은 새 병으로 열더라도 **절대 덮어쓰면 안 된다**(새로고침하면 새 버전이 다시 읽음).
 */
export function loadSave(store: KV, now: number): { state: SaveState | null; newer: boolean } {
  let main: string | null = null;
  try { main = store.getItem(SAVE_KEY); } catch { /* 저장소 접근 불가 */ }
  if (isNewerText(main)) return { state: null, newer: true };
  for (const key of [SAVE_KEY, BACKUP_KEY]) {
    try {
      const txt = store.getItem(key);
      if (txt) return { state: migrate(JSON.parse(txt), now), newer: false };
    } catch { /* 다음 후보 */ }
  }
  return { state: null, newer: false };
}

function parses(txt: string): boolean {
  try { JSON.parse(txt); return true; } catch { return false; }
}

export function saveState(store: KV, state: SaveState): boolean {
  try {
    const txt = serialize(state);
    const prev = store.getItem(SAVE_KEY);
    if (isNewerText(prev)) return false;
    // 깨진 저장은 백업으로 옮기지 않는다(멀쩡한 백업을 지키기 위해)
    if (prev && prev !== txt && parses(prev)) store.setItem(BACKUP_KEY, prev);
    store.setItem(SAVE_KEY, txt);
    return true;
  } catch {
    return false;
  }
}

// ───────── 병 열쇠(내보내기/불러오기 문자열) ─────────
function toB64Url(s: string): string {
  const bytes = new TextEncoder().encode(s);
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
function fromB64Url(s: string): string {
  const b64 = s.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((s.length + 3) % 4);
  const bin = atob(b64);
  return new TextDecoder().decode(Uint8Array.from(bin, (c) => c.charCodeAt(0)));
}

/** 빈 칸·0 값을 줄여 열쇠를 짧게 */
function compact(state: SaveState): unknown {
  return { ...state, layers: Object.fromEntries(Object.entries(state.layers).map(([k, L]) => [k, { open: L.open, cells: L.cells.map((c) => (c.plant || c.item ? c : 0)) }])) };
}

export function exportKey(state: SaveState): string {
  const body = toB64Url(JSON.stringify(compact(state)));
  return `GBV${SAVE_VERSION}.${body}.${hashString(body).toString(36)}`;
}

export function importKey(key: string, now: number): SaveState | null {
  const m = key.trim().replace(/\s+/g, '').match(/^GBV(\d+)\.([A-Za-z0-9_-]+)\.([0-9a-z]+)$/);
  if (!m) return null;
  if (hashString(m[2]).toString(36) !== m[3]) return null;
  try {
    const raw = JSON.parse(fromB64Url(m[2]));
    for (const L of Object.values(raw.layers ?? {}) as { cells: unknown[] }[]) L.cells = L.cells.map((c) => c || {});
    return migrate(raw, now);
  } catch {
    return null;
  }
}
