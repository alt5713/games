import { describe, expect, it } from 'vitest';
import { BOT_PROFILES, firstMinutesCurve, measureLevel, playBot } from '../../src/core/botsim';
import type { LevelData } from '../../src/core/level';
import levelsJson from '../../src/data/levels.json';

const levels = levelsJson as LevelData[];
const [novice, casual, skilled] = BOT_PROFILES;

describe('bot simulation', () => {
  it('is deterministic per seed', () => {
    expect(playBot(levels[5], casual, 3)).toEqual(playBot(levels[5], casual, 3));
  });

  it('better timing gives better star ratings', () => {
    const avg = (b: typeof casual) => levels.slice(0, 6).reduce((s, l) => s + measureLevel(l, b, 8).avgStars, 0) / 6;
    const [n, c, s] = [avg(novice), avg(casual), avg(skilled)];
    expect(s).toBeGreaterThan(c);
    expect(c).toBeGreaterThan(n);
  });
});

/** 밸런스 가드: 레벨을 다시 생성하거나 규칙을 바꿨을 때 곡선이 무너지지 않았는지 (README '밸런스' 표의 축소판) */
describe('balance guard', () => {
  it('onboarding levels 1-8 are always cleared by a casual player', () => {
    for (const l of levels.slice(0, 8)) expect(measureLevel(l, casual, 8).clearRate, l.id).toBe(1);
  });

  it('no level is a wall: casual clear rate stays >= 50%', () => {
    for (const l of levels) expect(measureLevel(l, casual, 12, 7).clearRate, l.id).toBeGreaterThanOrEqual(0.5);
  });

  it('first 10 minutes: steady progress without burning all content', () => {
    const curve = firstMinutesCurve(levels, casual, 6);
    for (let i = 1; i < curve.length; i++) expect(curve[i]).toBeGreaterThanOrEqual(curve[i - 1]);
    expect(curve[0]).toBeGreaterThanOrEqual(1);
    expect(curve[9]).toBeGreaterThanOrEqual(10);
    expect(curve[9]).toBeLessThanOrEqual(30);
  });
});
