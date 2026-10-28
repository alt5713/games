import { describe, expect, it } from 'vitest';
import { CHAPTERS } from '../src/core/chapters';
import { META_NODES } from '../src/core/meta';
import { defaultDaily } from '../src/core/daily';
import {
  BACKUP_KEY, canonical, checksum, defaultSave, isChapterUnlocked, loadSave, loadSaveDetailed, MAX_SHARDS, MemoryKV, migrate, MIGRATIONS,
  SAVE_KEY, SAVE_VERSION, sanitize, serialize, writeSave, type SaveV1, type SaveV2, type SaveV3,
} from '../src/core/save';

const v2Sample = (): SaveV2 => ({
  version: 2, shards: 120, meta: { dmg: 2, startGold: 1 }, chapters: [{ cleared: true, bestWave: 10 }, { cleared: false, bestWave: 6 }, { cleared: false, bestWave: 0 }],
  settings: { lang: 'en', sound: false, music: true }, purchases: { removeAds: true, starterPack: false }, stats: { runs: 9, wins: 2, kills: 400 }, adCounter: 1,
});

describe('save system', () => {
  it('round-trips through storage with a checksum', () => {
    const kv = new MemoryKV();
    const s = defaultSave();
    s.shards = 77;
    s.meta.dmg = 2;
    expect(writeSave(kv, s)).toBe(true);
    const stored = JSON.parse(kv.getItem(SAVE_KEY)!);
    expect(stored.version).toBe(SAVE_VERSION);
    expect(typeof stored.sum).toBe('string');
    expect(loadSaveDetailed(kv)).toEqual({ data: s, status: 'ok' });
  });

  it('returns defaults for missing or corrupt data', () => {
    const kv = new MemoryKV();
    expect(loadSaveDetailed(kv)).toEqual({ data: defaultSave(), status: 'new' });
    kv.setItem(SAVE_KEY, '{not json');
    expect(loadSaveDetailed(kv).status).toBe('corrupt');
    expect(loadSave(kv)).toEqual(defaultSave());
    expect(migrate(null)).toEqual(defaultSave());
    expect(migrate('x')).toEqual(defaultSave());
    expect(migrate([1, 2])).toEqual(defaultSave());
    expect(loadSave(undefined)).toEqual(defaultSave());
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

describe('save tamper defense', () => {
  it('checksum is key-order independent and changes with content', () => {
    const a = defaultSave();
    const b = Object.fromEntries(Object.entries(a).reverse()) as unknown as typeof a;
    expect(canonical(a)).toBe(canonical(b));
    expect(checksum(a)).toBe(checksum(b));
    const c = defaultSave();
    c.shards = 1;
    expect(checksum(c)).not.toBe(checksum(a));
  });

  it('detects an edited save and falls back to the backup copy', () => {
    const kv = new MemoryKV();
    const s = defaultSave();
    s.shards = 50;
    writeSave(kv, s);
    s.shards = 60;
    writeSave(kv, s); // backup now holds the 50-shard save
    expect(JSON.parse(kv.getItem(BACKUP_KEY)!).shards).toBe(50);
    const edited = JSON.parse(kv.getItem(SAVE_KEY)!);
    edited.shards = 999_999;
    kv.setItem(SAVE_KEY, JSON.stringify(edited));
    const r = loadSaveDetailed(kv);
    expect(r.status).toBe('restoredBackup');
    expect(r.data.shards).toBe(50);
  });

  it('without a usable backup, a tampered save resets progress but keeps settings', () => {
    const kv = new MemoryKV();
    const s = defaultSave();
    s.shards = 500;
    s.purchases.removeAds = false;
    s.settings = { lang: 'en', sound: false, music: false, colorblind: true, reduceMotion: true };
    const forged = JSON.parse(serialize(s));
    forged.purchases.removeAds = true;
    kv.setItem(SAVE_KEY, JSON.stringify(forged));
    const r = loadSaveDetailed(kv);
    expect(r.status).toBe('tampered');
    expect(r.data.shards).toBe(0);
    expect(r.data.purchases.removeAds).toBe(false);
    expect(r.data.settings).toEqual({ lang: 'en', sound: false, music: false, colorblind: true, reduceMotion: true });
  });

  it('a removed checksum counts as tampering, also for forged future versions', () => {
    const kv = new MemoryKV();
    const unsigned = { ...defaultSave(), shards: 400 };
    kv.setItem(SAVE_KEY, JSON.stringify(unsigned));
    expect(loadSaveDetailed(kv).status).toBe('tampered');
    kv.setItem(SAVE_KEY, JSON.stringify({ ...unsigned, version: 99 }));
    expect(loadSaveDetailed(kv).status).toBe('tampered');
  });

  it('range checks clamp impossible values', () => {
    const s = sanitize({
      version: 3, shards: 1e15, meta: { dmg: 99, startGold: -3, hacked: 5, crit: 1.7 },
      chapters: [{ cleared: false, bestWave: 500 }, { cleared: true, bestWave: 10 }, { cleared: 'yes', bestWave: -4 }],
      settings: { lang: 'xx', sound: 'loud', music: false }, purchases: { removeAds: 1, starterPack: true },
      stats: { runs: 3, wins: 50, kills: Number.NaN }, adCounter: 1e9,
    });
    expect(s.shards).toBe(MAX_SHARDS);
    const dmg = META_NODES.find((n) => n.id === 'dmg')!;
    expect(s.meta).toEqual({ dmg: dmg.maxLevel, crit: 1 });
    expect(s.chapters[0]).toEqual({ cleared: false, bestWave: CHAPTERS[0].waves.length });
    expect(s.chapters[1].cleared).toBe(false); // chapter 2 cannot be cleared before chapter 1
    expect(s.chapters[2]).toEqual({ cleared: false, bestWave: 0 });
    expect(s.settings).toEqual({ lang: null, sound: true, music: false, colorblind: false, reduceMotion: false });
    expect(s.purchases).toEqual({ removeAds: false, starterPack: true });
    expect(s.stats).toEqual({ runs: 3, wins: 3, kills: 0, merges: 0, maxTier: 0, bossKills: 0, perfectClears: 0 });
    expect(s.adCounter).toBe(100);
  });

  it('writes are sanitized before signing', () => {
    const kv = new MemoryKV();
    const s = defaultSave();
    s.shards = -50;
    writeSave(kv, s);
    expect(loadSaveDetailed(kv)).toMatchObject({ status: 'ok', data: { shards: 0 } });
  });
});

describe('save version migration', () => {
  it('has a step for every old version', () => {
    for (let v = 1; v < SAVE_VERSION; v++) expect(typeof MIGRATIONS[v]).toBe('function');
  });

  it('migrates v1 prototype saves to the current version', () => {
    const v1: SaveV1 = { version: 1, shards: 42, upgrades: { dmg: 3, startGold: 1 }, unlockedChapter: 2, best: [10, 7], sound: false };
    const s = migrate(v1);
    expect(s.version).toBe(SAVE_VERSION);
    expect(s.shards).toBe(42);
    expect(s.meta).toEqual({ dmg: 3, startGold: 1 });
    expect(s.chapters.slice(0, 3).map((c) => c.cleared)).toEqual([true, true, false]);
    expect(s.chapters.slice(0, 3).map((c) => c.bestWave)).toEqual([10, 10, 0]);
    expect(s.settings.sound).toBe(false);
    expect(s.purchases).toEqual({ removeAds: false, starterPack: false });
  });

  it('migrates unsigned v2 MVP saves (no checksum yet) and keeps progress', () => {
    const kv = new MemoryKV();
    kv.setItem(SAVE_KEY, JSON.stringify(v2Sample()));
    const r = loadSaveDetailed(kv);
    expect(r.status).toBe('migrated');
    expect(r.data.version).toBe(SAVE_VERSION);
    expect(r.data.shards).toBe(120);
    expect(r.data.meta).toEqual({ dmg: 2, startGold: 1 });
    expect(r.data.chapters[0].cleared).toBe(true);
    expect(r.data.chapters[1].bestWave).toBe(6);
    expect(r.data.settings.lang).toBe('en');
    expect(r.data.purchases.removeAds).toBe(true);
    expect(r.data.stats).toMatchObject({ runs: 9, wins: 2, kills: 400, merges: 0 });
    expect(r.data.tutorialDone).toBe(true); // existing players skip the new tutorial
    expect(r.data.chapters.length).toBe(4); // chapter 4 was added after v2
    expect(r.data.chapters[3]).toEqual({ cleared: false, bestWave: 0 });
    // the next write signs it
    writeSave(kv, r.data);
    expect(loadSaveDetailed(kv).status).toBe('ok');
  });

  it('migrated v2 saves are still range-checked', () => {
    const s = migrate({ ...v2Sample(), shards: 5e9, meta: { dmg: 40 } });
    expect(s.shards).toBe(MAX_SHARDS);
    expect(s.meta.dmg).toBe(META_NODES.find((n) => n.id === 'dmg')!.maxLevel);
  });

  it('treats unversioned objects as v1', () => {
    const s = migrate({ shards: 5, upgrades: {}, unlockedChapter: 0, best: [], sound: true });
    expect(s.shards).toBe(5);
    expect(s.version).toBe(SAVE_VERSION);
  });

  it('fills missing fields of partial saves', () => {
    const s = migrate({ version: 2, shards: 9 });
    expect(s.shards).toBe(9);
    expect(s.chapters.length).toBe(CHAPTERS.length);
    expect(s.settings.music).toBe(true);
  });

  it('a signed future-version save is read best-effort instead of wiped', () => {
    const kv = new MemoryKV();
    const future = { ...defaultSave(), version: SAVE_VERSION + 1, shards: 33, newField: [1] } as unknown as Parameters<typeof checksum>[0];
    kv.setItem(SAVE_KEY, JSON.stringify({ ...future, sum: checksum(future) }));
    const r = loadSaveDetailed(kv);
    expect(r.status).toBe('future');
    expect(r.data.shards).toBe(33);
  });

  it('migrates v3 (signed, pre-retention) saves to v4', () => {
    const v3: SaveV3 = { ...v2Sample(), version: 3, stats: { runs: 0, wins: 0, kills: 0 }, chapters: [0, 1, 2].map(() => ({ cleared: false, bestWave: 0 })) };
    const kv = new MemoryKV();
    kv.setItem(SAVE_KEY, JSON.stringify({ ...v3, sum: checksum(v3 as never) }));
    const r = loadSaveDetailed(kv);
    expect(r.status).toBe('migrated');
    expect(r.data.version).toBe(4);
    expect(r.data.tutorialDone).toBe(false); // no runs, no progress -> show tutorial
    expect(r.data.daily).toEqual(defaultDaily());
    expect(r.data.achievements).toEqual([]);
    expect(r.data.stats).toEqual({ runs: 0, wins: 0, kills: 0, merges: 0, maxTier: 0, bossKills: 0, perfectClears: 0 });
    expect(r.data.shards).toBe(120);
  });

  it('a tampered v3 save is rejected before migration', () => {
    const v3: SaveV3 = { ...v2Sample(), version: 3 };
    const kv = new MemoryKV();
    kv.setItem(SAVE_KEY, JSON.stringify({ ...v3, shards: 99999, sum: checksum(v3 as never) }));
    expect(loadSaveDetailed(kv).status).toBe('tampered');
  });

  it('v4 retention fields are range-checked', () => {
    const s = sanitize({
      version: 4, achievements: ['firstWin', 'firstWin', 'madeUp', 3], tutorialDone: 'y',
      daily: { lastClaim: '2026-13-45', streak: 99, bestStreak: -2, claims: 5 },
    });
    expect(s.achievements).toEqual(['firstWin']);
    expect(s.tutorialDone).toBe(false);
    expect(s.daily).toEqual({ lastClaim: null, streak: 7, bestStreak: 7, claims: 5 });
  });
});
