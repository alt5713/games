import { describe, expect, it } from 'vitest';
import { LEGACY_KEY_V1, SAVE_KEY, SAVE_VERSION, defaultSave, loadSave, migrate, migrateV1, writeSave, type KV } from '../src/core/save';

class MemKV implements KV {
  m = new Map<string, string>();
  getItem(k: string) { return this.m.get(k) ?? null; }
  setItem(k: string, v: string) { this.m.set(k, v); }
  removeItem(k: string) { this.m.delete(k); }
}

describe('save + migration', () => {
  it('current version is 2 and defaults are sane', () => {
    expect(SAVE_VERSION).toBe(2);
    const d = defaultSave();
    expect(d.v).toBe(2);
    expect(d.purchases.themes).toEqual(['night']);
    expect(d.settings.glyphs).toBe(true);
  });

  it('migrates a v1 prototype save', () => {
    const s = migrateV1({ version: 1, highScore: 321, lastPlayDay: '2026-10-29', streakDays: 4, sound: false });
    expect(s.v).toBe(2);
    expect(s.best).toBe(321);
    expect(s.streak).toEqual({ count: 4, last: '2026-10-29' });
    expect(s.settings.sound).toBe(false);
    expect(migrate({ version: 1, highScore: 5 }).best).toBe(5);
  });

  it('v1 with junk values is clamped', () => {
    const s = migrate({ version: 1, highScore: -50, lastPlayDay: 'yesterday', streakDays: 'many' });
    expect(s.best).toBe(0);
    expect(s.streak).toEqual({ count: 0, last: null });
  });

  it('loadSave reads the legacy key, rewrites under the new key and removes the old one', () => {
    const kv = new MemKV();
    kv.setItem(LEGACY_KEY_V1, JSON.stringify({ version: 1, highScore: 88 }));
    const s = loadSave(kv);
    expect(s.best).toBe(88);
    expect(kv.getItem(LEGACY_KEY_V1)).toBeNull();
    expect(JSON.parse(kv.getItem(SAVE_KEY)!).v).toBe(2);
  });

  it('round-trips a v2 save', () => {
    const kv = new MemKV();
    const s = defaultSave();
    s.best = 1234;
    s.codex['c3-t2'] = 2;
    s.daily['2026-10-30'] = { best: 400, plays: 3 };
    s.purchases.themes.push('dawn');
    s.theme = 'dawn';
    writeSave(kv, s);
    expect(loadSave(kv)).toEqual(s);
  });

  it('sanitises tampered/corrupt v2 fields', () => {
    const s = migrate({
      v: 2, best: 'lots', codex: { 'c9-t9': 3, 'c1-t1': 2 }, daily: { bad: { best: 1 }, '2026-10-30': { best: 5, plays: 1 } },
      purchases: { themes: ['aurora', 'gold'], adFree: 'yes' }, theme: 'dawn', settings: { lang: 'fr' },
    });
    expect(s.best).toBe(0);
    expect(s.codex).toEqual({ 'c1-t1': 2 });
    expect(Object.keys(s.daily)).toEqual(['2026-10-30']);
    expect(s.purchases.themes).toEqual(['night', 'aurora']);
    expect(s.purchases.adFree).toBe(false);
    expect(s.theme).toBe('night'); // dawn not owned
    expect(s.settings.lang).toBeNull();
  });

  it('broken JSON, null, arrays and unknown versions fall back to defaults', () => {
    const kv = new MemKV();
    kv.setItem(SAVE_KEY, '{not json');
    expect(loadSave(kv)).toEqual(defaultSave());
    expect(migrate(null)).toEqual(defaultSave());
    expect(migrate([1, 2])).toEqual(defaultSave());
    expect(migrate({ v: 0 })).toEqual(defaultSave());
  });

  it('a save from a newer build keeps understood fields', () => {
    expect(migrate({ v: 3, best: 77, future: true }).best).toBe(77);
  });

  it('works without storage (private mode)', () => {
    expect(loadSave(null)).toEqual(defaultSave());
    expect(writeSave(null, defaultSave())).toBe(false);
    const throwing: KV = { getItem() { throw new Error('blocked'); }, setItem() { throw new Error('full'); }, removeItem() {} };
    expect(loadSave(throwing)).toEqual(defaultSave());
    expect(writeSave(throwing, defaultSave())).toBe(false);
  });
});
