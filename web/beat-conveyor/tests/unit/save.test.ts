import { describe, expect, it } from 'vitest';
import {
  BACKUP_KEY, checksum, defaultSave, encodeSave, LEGACY_V1_KEY, LIMITS, loadSave, loadSaveDetailed, memoryStorage, migrate, migrateV1,
  SAVE_KEY, SAVE_VERSION, writeSave,
} from '../../src/core/save';

describe('save migration', () => {
  it('returns defaults for garbage', () => {
    expect(migrate(null)).toEqual(defaultSave());
    expect(migrate('x')).toEqual(defaultSave());
    expect(migrate({ version: 99 })).toEqual(defaultSave());
  });

  it('migrates v1 prototype saves to the current version', () => {
    const s = migrateV1({ level: 4, coins: 120, sound: false });
    expect(s.version).toBe(SAVE_VERSION);
    expect(s.unlocked).toBe(3);
    expect(s.cleared).toEqual([0, 1, 2]);
    expect(s.stars).toBe(120);
    expect(s.settings.sfx).toBe(false);
    expect(s.settings.music).toBe(false);
    expect(migrate({ v: 1, level: 'bad' }).unlocked).toBe(0);
    expect(migrate({ v: 1, level: 1e12 }).cleared.length).toBeLessThanOrEqual(1000);
    expect(migrate({ v: 1, level: 99 }, { levelCount: 50 }).unlocked).toBe(49);
  });

  it('migrates a v2 plain save (MVP format) and fills the new v3 fields', () => {
    const v2 = {
      version: 2, stars: 77, unlocked: 3, cleared: [0, 1, 2], perfect: [1],
      boosters: { extraSlot: 2, remix: 0, scout: 1 }, daily: { lastClaim: '2026-10-01', streak: 3 },
      ads: { removed: false, clearsSinceInterstitial: 2 }, purchases: [],
      settings: { lang: 'en', sfx: true, music: false, glyphs: true }, stats: { plays: 9, wins: 3, losses: 6 },
    };
    const s = migrate(v2);
    expect(s.version).toBe(3);
    expect(s.stars).toBe(77);
    expect(s.best).toEqual({ 0: 1, 1: 1, 2: 1 });
    expect(s.settings).toMatchObject({ lang: 'en', music: false, glyphs: true, audioOffsetMs: 0, reduceMotion: false });
    expect(s.stats).toMatchObject({ plays: 9, perfectHits: 0, bestCombo: 0 });
  });

  it('range-checks partial / tampered values', () => {
    const s = migrate({
      version: 3, stars: 1e15, unlocked: 500, cleared: [3, 1, 1, 'x', -2, 70], perfect: [3, 5], best: { 3: 9, 1: 0, 40: 3 },
      boosters: { remix: 2.7, scout: 1e9 }, daily: { lastClaim: 'nope', streak: 99 },
      settings: { lang: 'fr', audioOffsetMs: -9999 }, stats: { plays: 1, wins: 5, losses: 2, bestCombo: -4 },
    }, { levelCount: 50 });
    expect(s.stars).toBe(LIMITS.stars);
    expect(s.unlocked).toBe(49);
    expect(s.cleared).toEqual([1, 3]);
    expect(s.perfect).toEqual([3]);
    expect(s.best).toEqual({ 1: 1, 3: 3 });
    expect(s.boosters).toEqual({ extraSlot: 0, remix: 2, scout: LIMITS.boosters });
    expect(s.daily).toEqual({ lastClaim: null, streak: 7 });
    expect(s.settings.lang).toBeNull();
    expect(s.settings.audioOffsetMs).toBe(-LIMITS.audioOffsetMs);
    expect(s.stats.plays).toBe(7);
    expect(s.stats.bestCombo).toBe(0);
  });

  it('only keeps remove-ads when a matching receipt exists (when product ids are known)', () => {
    const raw = { version: 3, ads: { removed: true }, purchases: ['bogus', 'p.noads'] };
    const opts = { knownProducts: ['p.noads'], removeAdsProducts: ['p.noads'] };
    expect(migrate(raw, opts).ads.removed).toBe(true);
    expect(migrate(raw, opts).purchases).toEqual(['p.noads']);
    expect(migrate({ version: 3, ads: { removed: true }, purchases: [] }, opts).ads.removed).toBe(false);
  });
});

describe('save storage + checksum', () => {
  it('round-trips through storage in the v3 envelope', () => {
    const st = memoryStorage();
    const s = defaultSave();
    s.stars = 777;
    s.best = { 0: 3 };
    s.cleared = [0];
    writeSave(st, s);
    const env = JSON.parse(st.data[SAVE_KEY]);
    expect(env.v).toBe(3);
    expect(env.s).toBe(checksum(JSON.stringify(env.d)));
    expect(loadSaveDetailed(st)).toEqual({ data: s, integrity: 'ok' });
  });

  it('detects hand-edited values: currency is reset, progress and settings survive, original is backed up', () => {
    const st = memoryStorage();
    const s = defaultSave();
    s.cleared = [0, 1];
    s.unlocked = 2;
    s.settings.lang = 'en';
    writeSave(st, s);
    const env = JSON.parse(st.data[SAVE_KEY]);
    env.d.stars = 99999;
    env.d.boosters.remix = 50;
    env.d.ads.removed = true;
    st.data[SAVE_KEY] = JSON.stringify(env);
    const r = loadSaveDetailed(st);
    expect(r.integrity).toBe('tampered');
    expect(r.data.stars).toBe(defaultSave().stars);
    expect(r.data.boosters.remix).toBe(1);
    expect(r.data.ads.removed).toBe(false);
    expect(r.data.cleared).toEqual([0, 1]);
    expect(r.data.settings.lang).toBe('en');
    expect(st.data[BACKUP_KEY]).toBe(JSON.stringify(env));
  });

  it('a lowered value with a stale checksum is also treated as tampered (stars never go up)', () => {
    const st = memoryStorage();
    const s = defaultSave();
    s.stars = 10;
    writeSave(st, s);
    const env = JSON.parse(st.data[SAVE_KEY]);
    env.d.stars = 5;
    st.data[SAVE_KEY] = JSON.stringify(env);
    expect(loadSave(st).stars).toBe(5);
  });

  it('checksum is stable and sensitive', () => {
    expect(checksum('abc')).toMatch(/^[0-9a-f]{8}$/);
    expect(checksum('abc')).toBe(checksum('abc'));
    expect(checksum('abc')).not.toBe(checksum('abd'));
    expect(encodeSave(defaultSave())).toContain('"v":3');
  });

  it('loads a stored v2 plain save as migrated and rewrites it as v3 on next write', () => {
    const st = memoryStorage({ [SAVE_KEY]: JSON.stringify({ version: 2, stars: 12, unlocked: 1, cleared: [0] }) });
    const r = loadSaveDetailed(st);
    expect(r.integrity).toBe('migrated');
    expect(r.data.stars).toBe(12);
    writeSave(st, r.data);
    expect(JSON.parse(st.data[SAVE_KEY]).v).toBe(3);
    expect(loadSaveDetailed(st).integrity).toBe('ok');
  });

  it('upgrades the legacy v1 key once and removes it', () => {
    const st = memoryStorage({ [LEGACY_V1_KEY]: JSON.stringify({ v: 1, level: 2, coins: 9, sound: true }) });
    const s = loadSave(st);
    expect(s.unlocked).toBe(1);
    expect(st.data[LEGACY_V1_KEY]).toBeUndefined();
    expect(JSON.parse(st.data[SAVE_KEY]).v).toBe(3);
  });

  it('backs up future-version and corrupted saves instead of silently losing them', () => {
    const future = JSON.stringify({ v: 9, d: {}, s: 'x' });
    const st = memoryStorage({ [SAVE_KEY]: future });
    expect(loadSaveDetailed(st).integrity).toBe('future');
    expect(st.data[BACKUP_KEY]).toBe(future);
    const st2 = memoryStorage({ [SAVE_KEY]: '{oops' });
    expect(loadSaveDetailed(st2)).toEqual({ data: defaultSave(), integrity: 'corrupt' });
    expect(st2.data[BACKUP_KEY]).toBe('{oops');
  });

  it('survives throwing storage', () => {
    const throwing = { getItem: () => { throw new Error('denied'); }, setItem: () => { throw new Error('full'); }, removeItem: () => undefined };
    expect(loadSave(throwing)).toEqual(defaultSave());
    expect(() => writeSave(throwing, defaultSave())).not.toThrow();
    expect(loadSave(null)).toEqual(defaultSave());
  });
});

describe('review fixes (phase 9)', () => {
  it('a hand-made v2 or v1 save on a device that already wrote v3 is treated as tampered', () => {
    const st = memoryStorage();
    writeSave(st, defaultSave());
    st.data[SAVE_KEY] = JSON.stringify({ version: 2, stars: 999999, boosters: { extraSlot: 99 }, ads: { removed: true }, purchases: ['x'], cleared: [0, 1] });
    const r = loadSaveDetailed(st);
    expect(r.integrity).toBe('tampered');
    expect(r.data.stars).toBe(defaultSave().stars);
    expect(r.data.ads.removed).toBe(false);
    expect(r.data.cleared).toEqual([0, 1]);
    const st1 = memoryStorage();
    writeSave(st1, defaultSave());
    delete st1.data[SAVE_KEY];
    st1.data[LEGACY_V1_KEY] = JSON.stringify({ v: 1, level: 30, coins: 999999 });
    const r1 = loadSaveDetailed(st1);
    expect(r1.integrity).toBe('tampered');
    expect(r1.data.stars).toBe(defaultSave().stars);
  });

  it('a genuine first-time v2 upgrade (no v3 marker yet) keeps its values', () => {
    const st = memoryStorage({ [SAVE_KEY]: JSON.stringify({ version: 2, stars: 120 }) });
    expect(loadSaveDetailed(st)).toMatchObject({ integrity: 'migrated', data: { stars: 120 } });
  });
});
