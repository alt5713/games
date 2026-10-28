import { describe, expect, it } from 'vitest';
import { ACHIEVEMENTS, awardAchievements, newlyUnlocked, statsOf } from '../src/core/achievements';
import { claimDaily, DAILY_REWARDS, dailyStatus, dayDiff, dayKey, defaultDaily } from '../src/core/daily';
import { LAYOUTS } from '../src/core/grid';
import { recordRun } from '../src/core/meta';
import { defaultSave } from '../src/core/save';
import { GameSim } from '../src/core/sim';
import { Tutorial, TUTORIAL_UNIT } from '../src/core/tutorial';
import { WAVES } from '../src/core/waves';

describe('daily reward', () => {
  it('formats local day keys and counts days across month/DST boundaries', () => {
    expect(dayKey(new Date(2026, 0, 5, 23, 59))).toBe('2026-01-05');
    expect(dayDiff('2026-01-31', '2026-02-01')).toBe(1);
    expect(dayDiff('2026-03-28', '2026-03-30')).toBe(2);
    expect(dayDiff('2026-12-31', '2027-01-01')).toBe(1);
  });

  it('pays once per day and cycles through 7 days', () => {
    const d = defaultDaily();
    const got: number[] = [];
    for (let i = 0; i < 9; i++) {
      const day = `2026-11-${String(i + 1).padStart(2, '0')}`;
      got.push(claimDaily(d, day));
      expect(claimDaily(d, day)).toBe(0); // second claim the same day
    }
    expect(got).toEqual([...DAILY_REWARDS, DAILY_REWARDS[0], DAILY_REWARDS[1]]);
    expect(d.bestStreak).toBe(7);
    expect(d.claims).toBe(9);
  });

  it('a missed day restarts the cycle', () => {
    const d = defaultDaily();
    claimDaily(d, '2026-11-01');
    claimDaily(d, '2026-11-02');
    expect(dailyStatus(d, '2026-11-04')).toEqual({ canClaim: true, day: 1, reward: DAILY_REWARDS[0] });
  });

  it('moving the clock backwards cannot claim again', () => {
    const d = defaultDaily();
    claimDaily(d, '2026-11-10');
    expect(claimDaily(d, '2026-11-09')).toBe(0);
    expect(claimDaily(d, '2026-11-10')).toBe(0);
    expect(claimDaily(d, '2026-11-11')).toBe(DAILY_REWARDS[1]);
  });
});

describe('achievements', () => {
  it('there are exactly 10 with unique ids and positive rewards', () => {
    expect(ACHIEVEMENTS.length).toBe(10);
    expect(new Set(ACHIEVEMENTS.map((a) => a.id)).size).toBe(10);
    for (const a of ACHIEVEMENTS) expect(a.reward).toBeGreaterThan(0);
  });

  it('a fresh save has none; each unlocks once and pays its reward', () => {
    const s = defaultSave();
    expect(newlyUnlocked(s.achievements, statsOf(s))).toEqual([]);
    recordRun(s, { chapter: 0, wavesCleared: 10, win: true, kills: 120, clearShards: 30, merges: 9, maxTier: 5, bossKills: 1, leaks: 0 });
    const before = s.shards;
    const got = awardAchievements(s).map((a) => a.id);
    expect(got.sort()).toEqual(['firstMerge', 'firstWin', 'perfect', 'tier5']);
    expect(s.shards - before).toBe(5 + 10 + 30 + 15);
    expect(awardAchievements(s)).toEqual([]);
  });

  it('all chapters, streak and grind achievements', () => {
    const s = defaultSave();
    s.chapters.forEach((c) => (c.cleared = true));
    s.daily.bestStreak = 7;
    s.stats = { ...s.stats, runs: 10, kills: 1000, bossKills: 3, maxTier: 7 };
    const ids = awardAchievements(s).map((a) => a.id);
    for (const id of ['allChapters', 'weekStreak', 'regular', 'kills1000', 'bossSlayer', 'tier7']) expect(ids).toContain(id);
  });
});

describe('first-play tutorial', () => {
  const sim = () => new GameSim({ seed: 4, layout: LAYOUTS.dawn, waves: WAVES.slice(0, 10), startGold: 60 });

  it('walks summon -> merge -> wave with guaranteed matching summons', () => {
    const s = sim();
    const tut = new Tutorial(true);
    s.forcedSummons = [TUTORIAL_UNIT, TUTORIAL_UNIT];
    const feed = () => s.drainEvents().forEach((e) => tut.onEvent(e, s.units.length));
    expect(tut.step).toBe('summon');
    expect(tut.index).toBe(1);
    s.summon();
    feed();
    expect(tut.step).toBe('summon');
    s.summon();
    feed();
    expect(tut.step).toBe('merge');
    expect(s.units.map((u) => u.type)).toEqual([TUTORIAL_UNIT, TUTORIAL_UNIT]);
    const [a, b] = s.units;
    expect(s.dropUnit(a.id, { col: b.col, row: b.row })).toBe('merge');
    feed();
    expect(tut.step).toBe('wave');
    expect(tut.index).toBe(3);
    s.startWave();
    feed();
    expect(tut.step).toBe('done');
    expect(tut.active).toBe(false);
  });

  it('starting the wave early or skipping ends it; inactive tutorials ignore events', () => {
    const s = sim();
    const t1 = new Tutorial(true);
    s.startWave();
    s.drainEvents().forEach((e) => t1.onEvent(e, 0));
    expect(t1.step).toBe('done');
    const t2 = new Tutorial(true);
    t2.skip();
    expect(t2.active).toBe(false);
    const t3 = new Tutorial(false);
    expect(t3.onEvent({ type: 'summon', unitId: 1 }, 5)).toBe(false);
  });
});
