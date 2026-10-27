import { describe, expect, it } from 'vitest';
import { defaultSave, LEGACY_V1_KEY, loadSave, memoryStorage, migrate, migrateV1, SAVE_KEY, SAVE_VERSION, writeSave } from '../../src/core/save';

describe('save migration', () => {
  it('returns defaults for garbage', () => {
    expect(migrate(null)).toEqual(defaultSave());
    expect(migrate('x')).toEqual(defaultSave());
    expect(migrate({ version: 99 })).toEqual(defaultSave());
  });

  it('migrates v1 prototype saves', () => {
    const s = migrateV1({ level: 4, coins: 120, sound: false });
    expect(s.version).toBe(SAVE_VERSION);
    expect(s.unlocked).toBe(3);
    expect(s.cleared).toEqual([0, 1, 2]);
    expect(s.stars).toBe(120);
    expect(s.settings.sfx).toBe(false);
    expect(s.settings.music).toBe(false);
    expect(migrate({ v: 1, level: 'bad' }).unlocked).toBe(0);
    expect(migrate({ v: 1, level: 1e12 }).cleared.length).toBeLessThanOrEqual(1000);
  });

  it('normalizes partial / tampered v2 data', () => {
    const s = migrate({ version: 2, stars: -5, cleared: [3, 1, 1, 'x', -2], boosters: { remix: 2.7 }, daily: { lastClaim: 'nope', streak: 99 }, settings: { lang: 'fr' } });
    expect(s.stars).toBe(0);
    expect(s.cleared).toEqual([1, 3]);
    expect(s.boosters).toEqual({ extraSlot: 0, remix: 2, scout: 0 });
    expect(s.daily).toEqual({ lastClaim: null, streak: 7 });
    expect(s.settings.lang).toBeNull();
  });

  it('round-trips through storage', () => {
    const st = memoryStorage();
    const s = defaultSave();
    s.stars = 777;
    writeSave(st, s);
    expect(JSON.parse(st.data[SAVE_KEY]).version).toBe(2);
    expect(loadSave(st)).toEqual(s);
  });

  it('upgrades the legacy key once and removes it', () => {
    const st = memoryStorage({ [LEGACY_V1_KEY]: JSON.stringify({ v: 1, level: 2, coins: 9, sound: true }) });
    const s = loadSave(st);
    expect(s.unlocked).toBe(1);
    expect(st.data[LEGACY_V1_KEY]).toBeUndefined();
    expect(st.data[SAVE_KEY]).toBeDefined();
  });

  it('survives corrupted json and throwing storage', () => {
    expect(loadSave(memoryStorage({ [SAVE_KEY]: '{oops' }))).toEqual(defaultSave());
    const throwing = { getItem: () => { throw new Error('denied'); }, setItem: () => { throw new Error('full'); }, removeItem: () => undefined };
    expect(loadSave(throwing)).toEqual(defaultSave());
    expect(() => writeSave(throwing, defaultSave())).not.toThrow();
    expect(loadSave(null)).toEqual(defaultSave());
  });
});
