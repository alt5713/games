import { describe, expect, it } from 'vitest';
import { createRng, randInt } from '../../src/core/rng';

describe('rng', () => {
  it('is deterministic per seed', () => {
    const a = createRng(42);
    const b = createRng(42);
    for (let i = 0; i < 10; i++) expect(a()).toBe(b());
  });
  it('randInt stays in range', () => {
    const r = createRng(1);
    for (let i = 0; i < 1000; i++) {
      const v = randInt(r, 3, 7);
      expect(v).toBeGreaterThanOrEqual(3);
      expect(v).toBeLessThanOrEqual(7);
    }
  });
});
