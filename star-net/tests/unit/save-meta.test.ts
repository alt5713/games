import { describe, expect, it } from 'vitest';
import { SAVE_KEY, SAVE_VERSION, clearSave, defaultSave, loadSave, migrate, writeSave, type KeyValueStorage } from '../../src/core/save.ts';
import { SHELF_SIZE, defaultMeta, recordProgress, shopPool, toggleShelf } from '../../src/core/meta.ts';
import { THREAD_IDS } from '../../src/core/types.ts';
import { THREADS } from '../../src/core/threads.ts';

function memory(): KeyValueStorage & { data: Map<string, string> } {
  const data = new Map<string, string>();
  return { data, getItem: (k) => data.get(k) ?? null, setItem: (k, v) => void data.set(k, v), removeItem: (k) => void data.delete(k) };
}

describe('save', () => {
  it('round-trips through storage under a versioned key', () => {
    const store = memory();
    const save = defaultSave();
    save.settings.lang = 'en';
    save.meta.bestStage = 5;
    writeSave(store, save);
    expect(JSON.parse(store.data.get(SAVE_KEY) ?? '{}').version).toBe(SAVE_VERSION);
    expect(loadSave(store)).toEqual(save);
  });

  it('migrates a v1 save: single volume splits into music and effects, shake flag is kept', () => {
    const v1 = { version: 1, settings: { lang: 'en', volume: 0.3, shake: false }, achievements: ['FIRST_SEAL'] };
    const s = migrate(v1);
    expect(s.version).toBe(2);
    expect(s.settings).toEqual({ lang: 'en', bgm: 0.3, sfx: 0.3, screenShake: false, reduceMotion: false });
    expect(s.achievements).toEqual(['FIRST_SEAL']);
    expect(s.meta).toEqual(defaultMeta());
  });

  it('falls back to defaults on garbage, unknown versions or broken JSON', () => {
    expect(migrate(null)).toEqual(defaultSave());
    expect(migrate({ version: 99 })).toEqual(defaultSave());
    const store = memory();
    store.setItem(SAVE_KEY, '{oops');
    expect(loadSave(store)).toEqual(defaultSave());
  });

  it('clamps and filters bad fields', () => {
    const s = migrate({
      version: 2,
      settings: { lang: 'xx', bgm: 5, sfx: -1, screenShake: 'yes' },
      meta: { unlockedThreads: ['yarn', 'bogus'], shelf: ['bogus', 'yarn', 'sketch', 'dew_jar', 'fog_eraser'], bestStage: -3 },
      achievements: ['A', 3],
    });
    expect(s.settings).toEqual({ lang: 'ko', bgm: 1, sfx: 0, screenShake: true, reduceMotion: false });
    expect(s.meta.shelf).toHaveLength(SHELF_SIZE);
    expect(s.meta.unlockedThreads).not.toContain('bogus');
    expect(s.meta.bestStage).toBe(0);
    expect(s.achievements).toEqual(['A']);
  });

  it('survives a storage that throws', () => {
    const bad: KeyValueStorage = {
      getItem: () => {
        throw new Error('denied');
      },
      setItem: () => {
        throw new Error('denied');
      },
      removeItem: () => {
        throw new Error('denied');
      },
    };
    expect(loadSave(bad)).toEqual(defaultSave());
    expect(writeSave(bad, defaultSave())).toBe(false);
    expect(() => clearSave(bad)).not.toThrow();
  });
});

describe('meta', () => {
  it('starts with 10 threads and the calm journal', () => {
    const m = defaultMeta();
    expect(m.unlockedThreads).toHaveLength(10);
    expect(m.unlockedThreads).toEqual(THREAD_IDS.filter((id) => THREADS[id].starter));
    expect(m.unlockedJournals).toEqual(['calm']);
  });

  it('unlocks the other 5 threads and 3 journals through play', () => {
    const m = defaultMeta();
    expect(recordProgress(m, { stageReached: 3 }).map((u) => u.id).sort()).toEqual(['dew_rain', 'polaris_pin']);
    expect(recordProgress(m, { earlySeal: true }).map((u) => u.id)).toEqual(['dawn_clock']);
    expect(recordProgress(m, { stageReached: 6 }).map((u) => u.id).sort()).toEqual(['long_night', 'promise_star']);
    expect(recordProgress(m, { bestShake: 300 }).map((u) => u.id)).toEqual(['quiet_scope']);
    expect(recordProgress(m, { dawn: true }).map((u) => u.id).sort()).toEqual(['firefly_lamp', 'one_needle']);
    expect(m.unlockedThreads).toHaveLength(15);
    expect(m.unlockedJournals).toHaveLength(4);
    expect(recordProgress(m, { dawn: true })).toEqual([]);
  });

  it('shelf holds up to 3 unlocked threads and removes them from the shop pool', () => {
    const m = defaultMeta();
    expect(toggleShelf(m, 'yarn')).toBe(true);
    expect(toggleShelf(m, 'sketch')).toBe(true);
    expect(toggleShelf(m, 'dew_jar')).toBe(true);
    expect(toggleShelf(m, 'fog_eraser')).toBe(false);
    expect(toggleShelf(m, 'polaris_pin')).toBe(false);
    expect(shopPool(m)).toHaveLength(7);
    expect(shopPool(m)).not.toContain('yarn');
    toggleShelf(m, 'yarn');
    expect(shopPool(m)).toContain('yarn');
  });

  it('records seen threads once and counts runs', () => {
    const m = defaultMeta();
    recordProgress(m, { bought: 'yarn' });
    recordProgress(m, { bought: 'yarn', runEnded: true });
    expect(m.seenThreads).toEqual(['yarn']);
    expect(m.runs).toBe(1);
  });
});
