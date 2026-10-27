import { describe, expect, it } from 'vitest';
import { defaultSave, isChapterUnlocked, loadSave, MemoryKV, migrate, SAVE_KEY, SAVE_VERSION, writeSave, type SaveV1 } from '../src/core/save';

describe('save system', () => {
  it('round-trips through storage', () => {
    const kv = new MemoryKV();
    const s = defaultSave();
    s.shards = 77;
    s.meta.dmg = 2;
    expect(writeSave(kv, s)).toBe(true);
    expect(loadSave(kv)).toEqual(s);
    expect(JSON.parse(kv.getItem(SAVE_KEY)!).version).toBe(SAVE_VERSION);
  });

  it('returns defaults for missing or corrupt data', () => {
    const kv = new MemoryKV();
    expect(loadSave(kv)).toEqual(defaultSave());
    kv.setItem(SAVE_KEY, '{not json');
    expect(loadSave(kv)).toEqual(defaultSave());
    expect(migrate(null)).toEqual(defaultSave());
    expect(migrate('x')).toEqual(defaultSave());
    expect(loadSave(undefined)).toEqual(defaultSave());
  });

  it('migrates v1 prototype saves to v2', () => {
    const v1: SaveV1 = { version: 1, shards: 42, upgrades: { dmg: 3, startGold: 1 }, unlockedChapter: 2, best: [10, 7], sound: false };
    const s = migrate(v1);
    expect(s.version).toBe(2);
    expect(s.shards).toBe(42);
    expect(s.meta).toEqual({ dmg: 3, startGold: 1 });
    expect(s.chapters.map((c) => c.cleared)).toEqual([true, true, false]);
    expect(s.chapters.map((c) => c.bestWave)).toEqual([10, 7, 0]);
    expect(s.settings.sound).toBe(false);
    expect(s.purchases).toEqual({ removeAds: false, starterPack: false });
  });

  it('treats unversioned objects as v1', () => {
    const s = migrate({ shards: 5, upgrades: {}, unlockedChapter: 0, best: [], sound: true });
    expect(s.shards).toBe(5);
    expect(s.version).toBe(2);
  });

  it('fills missing fields of partial v2 saves', () => {
    const s = migrate({ version: 2, shards: 9 });
    expect(s.shards).toBe(9);
    expect(s.chapters.length).toBe(3);
    expect(s.settings.music).toBe(true);
  });

  it('survives storage that throws (private mode)', () => {
    const bad = { getItem: () => { throw new Error('denied'); }, setItem: () => { throw new Error('quota'); }, removeItem: () => {} };
    expect(loadSave(bad)).toEqual(defaultSave());
    expect(writeSave(bad, defaultSave())).toBe(false);
  });

  it('unlocks chapters in order', () => {
    const s = defaultSave();
    expect(isChapterUnlocked(s, 0)).toBe(true);
    expect(isChapterUnlocked(s, 1)).toBe(false);
    s.chapters[0].cleared = true;
    expect(isChapterUnlocked(s, 1)).toBe(true);
    expect(isChapterUnlocked(s, 2)).toBe(false);
  });
});
