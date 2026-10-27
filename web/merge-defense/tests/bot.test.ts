import { describe, expect, it } from 'vitest';
import { runBot } from '../src/core/bot';
import { CHAPTERS } from '../src/core/chapters';
import { META_NODES } from '../src/core/meta';
import { defaultSave } from '../src/core/save';

describe('balance bot', () => {
  it('is deterministic for a seed', () => {
    const a = runBot({ chapter: CHAPTERS[0], seed: 3, skill: 'casual' });
    const b = runBot({ chapter: CHAPTERS[0], seed: 3, skill: 'casual' });
    expect(a).toEqual(b);
  });

  it('a fully upgraded expert clears every chapter', () => {
    const save = defaultSave();
    for (const n of META_NODES) save.meta[n.id] = n.maxLevel;
    for (const ch of CHAPTERS) {
      const r = runBot({ chapter: ch, seed: 11, skill: 'expert', save });
      expect(r.win).toBe(true);
      expect(r.maxTier).toBeGreaterThanOrEqual(4);
    }
  });

  it('chapter 3 is harder than chapter 1 for a new player', () => {
    let w1 = 0;
    let w3 = 0;
    for (let i = 0; i < 8; i++) {
      w1 += +runBot({ chapter: CHAPTERS[0], seed: 100 + i, skill: 'expert' }).win;
      w3 += +runBot({ chapter: CHAPTERS[2], seed: 100 + i, skill: 'expert' }).win;
    }
    expect(w1).toBeGreaterThan(w3);
    expect(w1).toBeGreaterThanOrEqual(5);
  });
});
