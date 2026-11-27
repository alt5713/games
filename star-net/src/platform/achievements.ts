export const ACHIEVEMENT_IDS = [
  'FIRST_PATTERN',
  'FIRST_SEAL',
  'REACH_STAGE_4',
  'FIRST_DAWN',
  'ENTER_ENDLESS',
  'SHAKE_500',
  'SHAKE_5000',
  'FULL_LOOM',
  'BIG_RING',
  'ONE_NEEDLE_DAWN',
] as const;
export type AchievementId = (typeof ACHIEVEMENT_IDS)[number];

export interface PlatformAchievements {
  readonly name: string;
  isAvailable(): boolean;
  setAchievement(id: AchievementId): Promise<void>;
}

export class NoopSteamAchievements implements PlatformAchievements {
  readonly name = 'steam-noop';

  isAvailable(): boolean {
    return false;
  }

  async setAchievement(id: AchievementId): Promise<void> {
    void id;
  }
}

export interface AchievementStore {
  load(): AchievementId[];
  save(ids: AchievementId[]): void;
}

export class AchievementService {
  private unlocked: Set<AchievementId>;
  private readonly store: AchievementStore;
  private readonly platform: PlatformAchievements;
  private readonly listeners: ((id: AchievementId) => void)[] = [];

  constructor(store: AchievementStore, platform: PlatformAchievements = new NoopSteamAchievements()) {
    this.store = store;
    this.platform = platform;
    this.unlocked = new Set(store.load().filter((id) => (ACHIEVEMENT_IDS as readonly string[]).includes(id)));
  }

  isUnlocked(id: AchievementId): boolean {
    return this.unlocked.has(id);
  }

  list(): AchievementId[] {
    return ACHIEVEMENT_IDS.filter((id) => this.unlocked.has(id));
  }

  onUnlock(fn: (id: AchievementId) => void): void {
    this.listeners.push(fn);
  }

  unlock(id: AchievementId): boolean {
    if (this.unlocked.has(id)) return false;
    this.unlocked.add(id);
    this.store.save(this.list());
    if (this.platform.isAvailable()) void this.platform.setAchievement(id);
    for (const fn of this.listeners) fn(id);
    return true;
  }

  reset(): void {
    this.unlocked.clear();
    this.store.save([]);
  }
}
