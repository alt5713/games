import { describe, expect, it } from 'vitest';
import { ACHIEVEMENTS, evaluateAchievements } from '../../src/core/achievements';
import { applyChallengeClear, CHALLENGE_REWARD, challengeDoneToday, challengeLevel } from '../../src/core/challenge';
import { validateLevel } from '../../src/core/level';
import { defaultSave, migrate } from '../../src/core/save';
import { solve } from '../../src/core/solver';
import { Tutorial, TUTORIAL_DONE } from '../../src/core/tutorial';

describe('first-play tutorial (3 steps)', () => {
  it('advances launch → match → beat', () => {
    const t = new Tutorial();
    expect(t.step).toBe('launch');
    expect(t.on({ type: 'shot' })).toBe(false);
    expect(t.on({ type: 'launch' })).toBe(true);
    expect(t.step).toBe('match');
    expect(t.on({ type: 'launch' })).toBe(false);
    expect(t.on({ type: 'shot' })).toBe(true);
    expect(t.step).toBe('beat');
    expect(t.on({ type: 'judge', judgement: 'miss' })).toBe(false);
    expect(t.on({ type: 'judge', judgement: 'good' })).toBe(true);
    expect(t.done).toBe(true);
    expect(t.progress).toBe(TUTORIAL_DONE);
  });

  it('the beat step also passes after 3 launches, and can be skipped / resumed', () => {
    const t = new Tutorial(2);
    t.on({ type: 'launch' });
    t.on({ type: 'launch' });
    expect(t.done).toBe(false);
    t.on({ type: 'launch' });
    expect(t.done).toBe(true);
    const s = new Tutorial(0);
    s.on({ type: 'skip' });
    expect(s.done).toBe(true);
    expect(new Tutorial(99).progress).toBe(3);
  });

  it('existing (v2) players skip the tutorial, new players start it', () => {
    expect(defaultSave().tutorial).toBe(0);
    expect(migrate({ version: 2, cleared: [0] }).tutorial).toBe(3);
  });
});

describe('daily challenge', () => {
  it('is deterministic per date, differs across dates, valid and solvable', () => {
    const a = challengeLevel('2026-10-28');
    expect(challengeLevel('2026-10-28')).toEqual(a);
    const days = ['2026-10-28', '2026-10-29', '2026-10-30', '2026-11-01', '2027-01-01'].map(challengeLevel);
    expect(new Set(days.map((l) => JSON.stringify(l.grid) + l.lanes.length)).size).toBeGreaterThan(2);
    for (const l of days) {
      expect(validateLevel(l), l.id).toEqual([]);
      expect(solve(l).won, l.id).toBe(true);
      expect(l.id).toMatch(/^D\d{8}$/);
    }
  });

  it('rewards once per day, tracks a streak and ignores clock rollback', () => {
    const s = defaultSave();
    const stars = s.stars;
    expect(applyChallengeClear(s, '2026-10-28')).toEqual({ reward: CHALLENGE_REWARD, streak: 1, firstToday: true });
    expect(applyChallengeClear(s, '2026-10-28').reward).toBe(0);
    expect(challengeDoneToday(s, '2026-10-28')).toBe(true);
    expect(applyChallengeClear(s, '2026-10-29').streak).toBe(2);
    expect(applyChallengeClear(s, '2026-10-20').reward).toBe(0);
    expect(applyChallengeClear(s, '2026-11-02').streak).toBe(1);
    expect(s.stars).toBe(stars + 3 * CHALLENGE_REWARD);
    expect(s.challenge.total).toBe(3);
  });
});

describe('achievements', () => {
  it('has exactly 10 with unique ids and positive rewards', () => {
    expect(ACHIEVEMENTS).toHaveLength(10);
    expect(new Set(ACHIEVEMENTS.map((a) => a.id)).size).toBe(10);
    for (const a of ACHIEVEMENTS) {
      expect(a.reward).toBeGreaterThan(0);
      expect(a.name.ko && a.name.en && a.desc.ko && a.desc.en).toBeTruthy();
    }
  });

  it('unlocks from save state once and pays the reward once', () => {
    const s = defaultSave();
    expect(evaluateAchievements(s)).toEqual([]);
    s.cleared = [0];
    s.stats.perfectHits = 2;
    const stars = s.stars;
    const got = evaluateAchievements(s).map((a) => a.id);
    expect(got.sort()).toEqual(['first_clear', 'perfect_beat']);
    expect(s.stars).toBe(stars + 20);
    expect(evaluateAchievements(s)).toEqual([]);
  });

  it('every achievement is reachable', () => {
    const s = defaultSave();
    s.cleared = Array.from({ length: 50 }, (_, i) => i);
    s.perfect = [25];
    s.best = Object.fromEntries(s.cleared.map((i) => [i, 3]));
    s.stats.perfectHits = 1;
    s.stats.bestCombo = 25;
    s.challenge.total = 1;
    s.daily.streak = 7;
    expect(evaluateAchievements(s)).toHaveLength(10);
  });

  it('survives save normalisation (unknown ids are kept only if well-formed)', () => {
    const s = migrate({ version: 3, achievements: ['first_clear', 'first_clear', 'BAD ID', 5] });
    expect(s.achievements).toEqual(['first_clear']);
  });
});
