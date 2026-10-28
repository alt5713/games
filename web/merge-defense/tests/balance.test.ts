import { describe, expect, it } from 'vitest';
import { buyCheapest, runBot, runSession, type BotSkill } from '../src/core/bot';
import { CHAPTERS } from '../src/core/chapters';
import { defaultSave } from '../src/core/save';

/** Balance guardrails: catch accidental difficulty spikes when wave data changes. */
const SEEDS = 20;
function clearRate(chapter: number, skill: BotSkill): number {
  let w = 0;
  for (let i = 0; i < SEEDS; i++) w += +runBot({ chapter: CHAPTERS[chapter], seed: 1000 + i * 7919, skill }).win;
  return w / SEEDS;
}

describe('difficulty curve (new player, no upgrades, no ads)', () => {
  const rates = CHAPTERS.map((_c, i) => ({ expert: clearRate(i, 'expert'), casual: clearRate(i, 'casual') }));

  it('chapter 1 is very clearable', () => {
    expect(rates[0].expert).toBeGreaterThanOrEqual(0.9);
    expect(rates[0].casual).toBeGreaterThanOrEqual(0.75);
  });

  it('each chapter is harder than the one before for a casual player', () => {
    for (let i = 1; i < rates.length; i++) expect(rates[i].casual).toBeLessThan(rates[i - 1].casual);
  });

  it('no chapter is a wall or a walk-over for a skilled player', () => {
    for (const r of rates.slice(1)) {
      expect(r.expert).toBeGreaterThanOrEqual(0.4);
      expect(r.expert).toBeLessThanOrEqual(0.95);
    }
  });

  it('skill matters: expert clears at least as often as casual', () => {
    for (const r of rates) expect(r.expert).toBeGreaterThanOrEqual(r.casual);
  });
});

describe('first-session model', () => {
  it('samples every minute and progress never goes backwards', () => {
    const s = runSession({ skill: 'casual', seed: 3, minutes: 10, chapters: CHAPTERS });
    expect(s.map((x) => x.minute)).toEqual([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    for (let i = 1; i < s.length; i++) {
      expect(s[i].wavesCleared).toBeGreaterThanOrEqual(s[i - 1].wavesCleared);
      expect(s[i].runs).toBeGreaterThanOrEqual(s[i - 1].runs);
    }
    expect(s[0].wavesCleared).toBeGreaterThanOrEqual(1); // something happens in the first minute
    expect(s[9].runs).toBeGreaterThanOrEqual(1); // a first reward within 10 minutes
  });

  it('buyCheapest spends shards only on legal purchases', () => {
    const save = defaultSave();
    save.shards = 100;
    const n = buyCheapest(save);
    expect(n).toBeGreaterThan(0);
    expect(save.shards).toBeGreaterThanOrEqual(0);
    expect(save.meta.startGold).toBeGreaterThanOrEqual(1);
  });
});
