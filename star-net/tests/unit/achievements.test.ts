import { describe, expect, it, vi } from 'vitest';
import { AchievementService, NoopSteamAchievements, type AchievementId, type PlatformAchievements } from '../../src/platform/achievements.ts';

function memoryStore(initial: AchievementId[] = []) {
  let saved = initial.slice();
  return { load: () => saved.slice(), save: (ids: AchievementId[]) => (saved = ids.slice()), get: () => saved };
}

describe('AchievementService', () => {
  it('unlocks once, persists locally and reports state', () => {
    const store = memoryStore();
    const svc = new AchievementService(store);
    expect(svc.isUnlocked('FIRST_DAWN')).toBe(false);
    expect(svc.unlock('FIRST_DAWN')).toBe(true);
    expect(svc.unlock('FIRST_DAWN')).toBe(false);
    expect(store.get()).toEqual(['FIRST_DAWN']);
    expect(new AchievementService(store).isUnlocked('FIRST_DAWN')).toBe(true);
  });

  it('drops unknown ids from storage', () => {
    const svc = new AchievementService(memoryStore(['NOPE' as AchievementId, 'FIRST_SEAL']));
    expect(svc.list()).toEqual(['FIRST_SEAL']);
  });

  it('the steam adapter is a no-op and is never called while unavailable', () => {
    const noop = new NoopSteamAchievements();
    expect(noop.isAvailable()).toBe(false);
    const spy = vi.spyOn(noop, 'setAchievement');
    new AchievementService(memoryStore(), noop).unlock('SHAKE_500');
    expect(spy).not.toHaveBeenCalled();
  });

  it('forwards to an available platform adapter', () => {
    const calls: string[] = [];
    const fake: PlatformAchievements = { name: 'fake', isAvailable: () => true, setAchievement: async (id) => void calls.push(id) };
    new AchievementService(memoryStore(), fake).unlock('BIG_RING');
    expect(calls).toEqual(['BIG_RING']);
  });
});
