import { describe, it, expect } from 'vitest';
import { createInitialState, SAVE_VERSION } from '../src/core/state';
import { DAY, HOUR, effectiveNow, growthProgress, isRipe, rebaseClock } from '../src/core/time';
import { openBottle, rollDay, touch } from '../src/core/daily';
import { plantSeed, harvestPlant } from '../src/core/garden';
import { chatWith, giveToGuest, maybeArriveGuest, tryMoveIn } from '../src/core/guests';
import { BACKUP_KEY, SAVE_KEY, exportKey, importKey, loadSave, loadState, migrate, saveState, serialize, type KV } from '../src/core/save';
import { claimSeedGift, createSeedGift } from '../src/core/share';
import { checkUnlocks } from '../src/core/progress';

const T0 = new Date('2026-10-31T09:00:00').getTime();
class Mem implements KV { m = new Map<string, string>(); getItem(k: string) { return this.m.get(k) ?? null; } setItem(k: string, v: string) { this.m.set(k, v); } }

describe('Phase 2 회귀: 시계 되돌리기', () => {
  it('시계를 앞으로 돌렸다 되돌려도 식물 시간이 멈추지 않는다', () => {
    const s = createInitialState(T0);
    s.seeds.tinyberry = 1;
    plantSeed(s, 'soil', 0, 'tinyberry', T0); // 8시간
    touch(s, T0 + 2 * HOUR);
    touch(s, T0 + 30 * DAY); // 앞으로 크게
    touch(s, T0 + 2 * HOUR); // 되돌림
    const p = s.layers.soil.cells[0].plant!;
    // 되돌린 순간엔 앞당겨진 만큼 '다 자람' 그대로 유지(덜 자란 상태로 돌아가지 않음)
    expect(isRipe(p, effectiveNow(s, T0 + 2 * HOUR))).toBe(true);
    // 그 뒤 새로 심은 식물은 실제 시간대로 자란다(예전에는 30일 동안 멈췄음)
    plantSeed(s, 'soil', 1, 'clover', T0 + 2 * HOUR);
    touch(s, T0 + 5 * HOUR);
    expect(isRipe(s.layers.soil.cells[1].plant!, effectiveNow(s, T0 + 5 * HOUR))).toBe(true);
  });
  it('작은 되돌림(5분 이하)은 시각을 옮기지 않고 effectiveNow가 흡수', () => {
    const s = createInitialState(T0);
    touch(s, T0 + HOUR);
    expect(rebaseClock(s, T0 + HOUR - 60_000)).toBe(0);
    expect(effectiveNow(s, T0 + HOUR - 60_000)).toBe(T0 + HOUR);
  });
  it('자라던 정도는 되돌리기 전후로 같다', () => {
    const s = createInitialState(T0);
    s.seeds.starvine = 1;
    plantSeed(s, 'soil', 0, 'starvine', T0); // 24시간
    touch(s, T0 + 6 * HOUR);
    const before = growthProgress(s.layers.soil.cells[0].plant!, effectiveNow(s, T0 + 6 * HOUR));
    touch(s, T0 - 3 * DAY);
    const after = growthProgress(s.layers.soil.cells[0].plant!, effectiveNow(s, T0 - 3 * DAY));
    expect(after).toBeCloseTo(before, 5);
  });
  it('하루 되돌려도 오늘의 씨앗·물뿌리개를 다시 받지 못한다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    expect(rollDay(s, T0 + DAY).newDay).toBe(true);
    touch(s, T0 + DAY);
    s.waterCharges = 0;
    const sum = openBottle(s, T0); // 하루 전으로
    expect(sum.newDay).toBe(false);
    expect(s.waterCharges).toBe(0);
  });
  it('시계가 몇 년 앞이었다가 고쳐져도, 다음 날엔 새 날이 온다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    s.lastDay = '2030-01-01';
    s.maxSeen = new Date('2030-01-01T09:00:00').getTime();
    openBottle(s, T0);
    expect(s.lastDay).toBe('2026-10-31');
    expect(openBottle(s, T0 + DAY).newDay).toBe(true);
  });
  it('시계를 되돌려 같은 날 대화로 친밀도를 또 올릴 수 없다', () => {
    const s = createInitialState(T0);
    s.neighbors.bangul = { status: 'resident', hints: [], intimacy: 1 };
    expect(chatWith(s, 'bangul', T0 + DAY)!.gained).toBe(true);
    touch(s, T0 + DAY);
    expect(chatWith(s, 'bangul', T0)!.gained).toBe(false);
    expect(s.neighbors.bangul.intimacy).toBe(2);
  });
});

describe('Phase 2 회귀: 저장·백업·마이그레이션', () => {
  it('더 새 버전 저장은 읽지도 덮어쓰지도 않는다', () => {
    const kv = new Mem();
    const newer = JSON.stringify({ ...createInitialState(T0), v: SAVE_VERSION + 1 });
    kv.setItem(SAVE_KEY, newer);
    const r = loadSave(kv, T0);
    expect(r).toEqual({ state: null, newer: true });
    expect(saveState(kv, createInitialState(T0))).toBe(false);
    expect(kv.getItem(SAVE_KEY)).toBe(newer);
  });
  it('깨진 저장은 멀쩡한 백업을 덮지 않는다', () => {
    const kv = new Mem();
    const good = createInitialState(T0);
    good.stats.harvests = 7;
    kv.setItem(BACKUP_KEY, serialize(good));
    kv.setItem(SAVE_KEY, '{broken');
    const s = loadState(kv, T0)!;
    expect(s.stats.harvests).toBe(7);
    s.stats.harvests = 8;
    saveState(kv, s);
    expect(JSON.parse(kv.getItem(BACKUP_KEY)!).stats.harvests).toBe(7);
  });
  it('이상한 값은 고쳐서 불러온다(음수·모르는 id·이사 끝난 손님)', () => {
    const raw = {
      ...createInitialState(T0),
      seeds: { clover: -3, nope: 5, dewbell: 2.7 }, items: { ghost: 1 }, materials: { leaf: -1, dew: 'x' },
      guest: { id: 'bangul', arrivedAt: T0, gifted: true }, tutorial: 99, waterCharges: -2, lastDay: 12,
      shop: { owned: 'all' }, claimedSeedCodes: [1, 'ab-cdefgh-12'],
    };
    raw.neighbors = { ...raw.neighbors, bangul: { status: 'resident', hints: [], intimacy: 3 } };
    const s = migrate(raw, T0);
    expect(s.seeds).toEqual({ dewbell: 2 });
    expect(s.items).toEqual({});
    expect(s.materials.leaf).toBe(0);
    expect(s.materials.dew).toBe(0);
    expect(s.guest).toBeNull();
    expect(s.tutorial).toBe(6);
    expect(s.waterCharges).toBe(0);
    expect(s.lastDay).toBe('2026-10-31');
    expect(s.shop.owned).toEqual([]);
    expect(s.claimedSeedCodes).toEqual(['ab-cdefgh-12']);
  });
  it('v1 저장을 마이그레이션한 뒤 병 열쇠로 왕복해도 같다', () => {
    const v1 = { v: 1, createdAt: T0, lastSeen: T0, maxSeen: T0, garden: { soil: createInitialState(T0).layers.soil.cells }, openLayers: ['moss'], inventory: { seeds: { clover: 2 }, materials: { pebble: 4 } } };
    const s = migrate(v1, T0);
    expect(s.layers.moss.open).toBe(true);
    expect(importKey(exportKey(s), T0)).toEqual(s);
  });
});

describe('Phase 2 회귀: 손님·씨앗 나눔·층 열기', () => {
  it('좋아하는 식물 씨앗이 하나도 없으면 힌트와 함께 씨앗을 준다(막힘 방지)', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    maybeArriveGuest(s, T0, 'snow');
    expect(s.guest?.id).toBe('bangul');
    harvestPlant(s, 'soil', 5, T0);
    s.seeds = {}; // 씨앗을 모두 나눠 줘 버린 상황
    expect(giveToGuest(s).ok).toBe(true);
    const r = tryMoveIn(s, T0);
    expect(r.ok && !r.movedIn && r.seedGift).toBe('clover');
    expect(s.seeds.clover).toBe(1);
    // 이미 씨앗이 있으면 더 주지 않는다
    const r2 = tryMoveIn(s, T0);
    expect(r2.ok && !r2.movedIn && r2.seedGift).toBeNull();
  });
  it('내가 만든 나눔 코드는 내가 받을 수 없고, 대문자로 적어도 한 번만 받는다', () => {
    const a = createInitialState(T0, 1);
    a.seeds.starvine = 1;
    const r = createSeedGift(a, 'starvine');
    if (!r.ok) throw new Error('fail');
    expect(claimSeedGift(a, r.code)).toEqual({ ok: false, reason: 'used' });
    const b = createInitialState(T0, 2);
    expect(claimSeedGift(b, r.code.toUpperCase()).ok).toBe(true);
    expect(claimSeedGift(b, ' ' + r.code + ' ')).toEqual({ ok: false, reason: 'used' });
  });
  it('하늘정원 조건을 먼저 채워도 이끼 언덕부터 차례로 열린다', () => {
    const s = createInitialState(T0);
    s.stats.harvests = 20;
    for (const id of ['bangul', 'kkomul', 'ttokttak', 'jagal']) s.neighbors[id].status = 'resident';
    expect(checkUnlocks(s)).toEqual(['moss', 'sky']);
    expect(checkUnlocks(s)).toEqual([]);
  });
});
