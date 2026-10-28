import type { SaveData } from './save';

/**
 * Ten achievements. Each pays star shards once, automatically, when its
 * condition is first met (checked after runs and daily claims).
 */
export interface AchievementStats {
  runs: number;
  wins: number;
  kills: number;
  merges: number;
  maxTier: number;
  bossKills: number;
  perfectClears: number;
  chaptersCleared: number;
  chapterCount: number;
  bestStreak: number;
}

export interface AchievementDef {
  id: string;
  reward: number;
  target: number;
  /** Current progress toward `target`. */
  progress: (s: AchievementStats) => number;
}

export const ACHIEVEMENTS: AchievementDef[] = [
  { id: 'firstMerge', reward: 5, target: 1, progress: (s) => s.merges },
  { id: 'firstWin', reward: 10, target: 1, progress: (s) => s.wins },
  { id: 'tier5', reward: 15, target: 5, progress: (s) => s.maxTier },
  { id: 'tier7', reward: 40, target: 7, progress: (s) => s.maxTier },
  { id: 'bossSlayer', reward: 20, target: 3, progress: (s) => s.bossKills },
  { id: 'kills1000', reward: 20, target: 1000, progress: (s) => s.kills },
  { id: 'perfect', reward: 30, target: 1, progress: (s) => s.perfectClears },
  { id: 'regular', reward: 15, target: 10, progress: (s) => s.runs },
  { id: 'weekStreak', reward: 30, target: 7, progress: (s) => s.bestStreak },
  { id: 'allChapters', reward: 50, target: 1, progress: (s) => (s.chaptersCleared >= s.chapterCount ? 1 : 0) },
];

export const ACHIEVEMENT_BY_ID: Record<string, AchievementDef> = Object.fromEntries(ACHIEVEMENTS.map((a) => [a.id, a]));

export function isDone(a: AchievementDef, s: AchievementStats): boolean {
  return a.progress(s) >= a.target;
}

/** Newly completed achievements (not yet in `unlocked`). */
export function newlyUnlocked(unlocked: readonly string[], s: AchievementStats): AchievementDef[] {
  return ACHIEVEMENTS.filter((a) => !unlocked.includes(a.id) && isDone(a, s));
}

export function statsOf(save: SaveData): AchievementStats {
  return {
    ...save.stats,
    chaptersCleared: save.chapters.filter((c) => c.cleared).length,
    chapterCount: save.chapters.length,
    bestStreak: save.daily.bestStreak,
  };
}

/** Unlock everything newly earned and pay its shards. Returns what was unlocked. */
export function awardAchievements(save: SaveData): AchievementDef[] {
  const fresh = newlyUnlocked(save.achievements, statsOf(save));
  for (const a of fresh) {
    save.achievements.push(a.id);
    save.shards += a.reward;
  }
  return fresh;
}
