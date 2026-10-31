import { describe, expect, it } from 'vitest';
import { playRound, summarize } from '../scripts/balance-sim';

describe('balance guard (small bot sample)', () => {
  it('rounds end on their own and land near the 3–5 minute target', () => {
    const rounds = Array.from({ length: 24 }, (_, i) => playRound(5000 + i));
    const s = summarize(rounds);
    expect(s.hitMoveCap).toBe(0);
    expect(s.moves.p50).toBeGreaterThan(40);
    expect(s.moves.p50).toBeLessThan(200);
    expect(s.perRound.lines).toBeGreaterThan(5);
    expect(s.perRound.constellations).toBeGreaterThan(1);
  });

  it("today's garden rounds also end", () => {
    const r = playRound(42, 'daily');
    expect(r.moves).toBeGreaterThan(10);
    expect(r.moves).toBeLessThan(3000);
  });
});
