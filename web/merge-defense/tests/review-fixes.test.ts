import { describe, expect, it } from 'vitest';
import { LAYOUTS } from '../src/core/grid';
import { BACKUP_KEY, defaultSave, loadSaveDetailed, MemoryKV, migrate, SAVE_KEY, writeSave, type SaveV1 } from '../src/core/save';
import { GameSim, TICK_RATE } from '../src/core/sim';

/** Regression tests for issues found in the phase 9 self-review. */
describe('phase 9 review fixes', () => {
  it('split children are not hit by the splash that killed their parent', () => {
    const s = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [{ hpMul: 1, bonus: 1, groups: [{ enemy: 'buzz', count: 1, interval: 1, delay: 0 }] }] });
    s.startWave();
    const hiss = s.spawnEnemy('hiss', 1, 2.5);
    hiss.hp = 1;
    s.placeUnit('chord', 3, { col: 1, row: 0 });
    for (let i = 0; i < TICK_RATE && hiss.alive; i++) s.step();
    expect(hiss.alive).toBe(false);
    const ev = s.drainEvents();
    const kill = ev.find((e) => e.type === 'kill' && e.enemyId === hiss.id);
    expect(kill && kill.type === 'kill' && kill.def).toBe('hiss');
    const children = s.enemies.filter((e) => e.def === 'screech');
    expect(children.length).toBe(2);
    // children spawned after the hit: they were not part of that splash
    const spawnIdx = ev.findIndex((e) => e.type === 'spawn' && children.some((c) => c.id === e.enemyId));
    const hitsBeforeSpawn = ev.slice(0, spawnIdx).filter((e) => e.type === 'hit' && children.some((c) => c.id === e.enemyId));
    expect(hitsBeforeSpawn).toEqual([]);
  });

  it('v1 prototype players with progress skip the tutorial after migration', () => {
    const v1: SaveV1 = { version: 1, shards: 1, upgrades: {}, unlockedChapter: 1, best: [10], sound: true };
    expect(migrate(v1).tutorialDone).toBe(true);
    const fresh: SaveV1 = { version: 1, shards: 0, upgrades: {}, unlockedChapter: 0, best: [], sound: true };
    expect(migrate(fresh).tutorialDone).toBe(false);
  });

  it('a missing main save falls back to a valid backup', () => {
    const kv = new MemoryKV();
    const s = defaultSave();
    s.shards = 11;
    writeSave(kv, s);
    writeSave(kv, s);
    expect(kv.getItem(BACKUP_KEY)).not.toBeNull();
    kv.removeItem(SAVE_KEY);
    expect(loadSaveDetailed(kv)).toMatchObject({ status: 'restoredBackup', data: { shards: 11 } });
  });
});
