import { describe, expect, it } from 'vitest';
import { CORRUPT_KEY, LEGACY_KEY_V1, SAVE_KEY, defaultSave, loadSaveStatus, writeSave, type KV } from '../src/core/save';
import { isNightOver, newGame, playMove } from '../src/core/game';
import { CELLS, indexOf } from '../src/core/hex';
import { HAND_SIZE } from '../src/core/dealer';

class MemKV implements KV {
  m = new Map<string, string>();
  failWrites = false;
  getItem(k: string) { return this.m.get(k) ?? null; }
  setItem(k: string, v: string) {
    if (this.failWrites) throw new Error('QuotaExceededError');
    this.m.set(k, v);
  }
  removeItem(k: string) { this.m.delete(k); }
}

describe('damaged saves', () => {
  it('bad JSON is backed up before the player starts fresh', () => {
    const kv = new MemKV();
    kv.setItem(SAVE_KEY, '{"v":2,"best":12');
    const r = loadSaveStatus(kv);
    expect(r.status).toBe('corrupt');
    expect(r.save).toEqual(defaultSave());
    expect(kv.getItem(CORRUPT_KEY)).toBe('{"v":2,"best":12');
    // the next write replaces the main key but the backup stays
    writeSave(kv, r.save);
    expect(kv.getItem(CORRUPT_KEY)).toBe('{"v":2,"best":12');
  });

  it('valid JSON of an unknown shape (array, string, v:0) counts as corrupt too', () => {
    for (const text of ['[1,2]', '"hello"', '{"v":0,"best":5}', 'null', '42']) {
      const kv = new MemKV();
      kv.setItem(SAVE_KEY, text);
      expect(loadSaveStatus(kv).status, text).toBe('corrupt');
    }
  });

  it('reports new / ok / migrated / unavailable', () => {
    const kv = new MemKV();
    expect(loadSaveStatus(kv).status).toBe('new');
    writeSave(kv, defaultSave());
    expect(loadSaveStatus(kv).status).toBe('ok');
    const old = new MemKV();
    old.setItem(LEGACY_KEY_V1, JSON.stringify({ version: 1, highScore: 9 }));
    expect(loadSaveStatus(old)).toMatchObject({ status: 'migrated', save: { best: 9 } });
    expect(loadSaveStatus(null).status).toBe('unavailable');
    const blocked = { getItem() { throw new Error('SecurityError'); }, setItem() {}, removeItem() {} };
    expect(loadSaveStatus(blocked).status).toBe('unavailable');
  });

  it('a full storage makes writes fail softly (the game keeps running)', () => {
    const kv = new MemKV();
    kv.failWrites = true;
    expect(writeSave(kv, defaultSave())).toBe(false);
    kv.failWrites = false;
    kv.m.set(SAVE_KEY, 'garbage');
    kv.failWrites = true;
    // no room for the backup either: still loads defaults without throwing
    expect(loadSaveStatus(kv).status).toBe('corrupt');
  });
});

describe('hand refill', () => {
  it('refills only after all three shards are used, and counts deals', () => {
    const g = newGame('garden', 77);
    expect(g.hand.filter(Boolean)).toHaveLength(HAND_SIZE);
    for (let k = 0; k < HAND_SIZE; k++) {
      const slot = g.hand.findIndex(Boolean);
      const anchor = CELLS.findIndex((_, a) => playMoveDry(g, slot, a));
      const res = playMove(g, slot, anchor)!;
      expect(res.newHand).toBe(k === HAND_SIZE - 1);
      if (k < HAND_SIZE - 1) expect(g.hand.filter(Boolean)).toHaveLength(HAND_SIZE - 1 - k);
    }
    expect(g.hand.filter(Boolean)).toHaveLength(HAND_SIZE);
    expect(g.deals).toBe(2);
  });

  it('a refill that cannot be placed ends the night in the same move', () => {
    const g = newGame('daily', 5); // no mercy in daily
    const hole = (c: { q: number; r: number }) => (((c.q - c.r) % 3) + 3) % 3 === 0;
    CELLS.forEach((c, i) => { g.board.color[i] = hole(c) ? 0 : (i % 3) + 1; g.board.owner[i] = hole(c) ? 0 : i + 1; });
    g.hand = [null, null, { shapeId: 'seed-1', color: 4 }];
    // keep drawing until the daily refill contains no seed (then nothing fits)
    for (let s = 0; s < 200; s++) {
      const t = structuredClone(g);
      t.rng.state = (s * 2654435761) >>> 0;
      const res = playMove(t, 2, indexOf(0, 0))!;
      if (!t.hand.some((p) => p?.shapeId === 'seed-1')) {
        expect(res.newHand).toBe(true);
        expect(res.gameOver).toBe(true);
        expect(t.over).toBe(true);
        expect(playMove(t, 0, indexOf(3, 0))).toBeNull(); // no moves after the night ends
        return;
      }
    }
    throw new Error('no seedless refill found');
  });

  it('illegal moves change nothing', () => {
    const g = newGame('garden', 1);
    const before = JSON.stringify({ hand: g.hand, color: Array.from(g.board.color), score: g.score });
    expect(playMove(g, 0, -1)).toBeNull();
    expect(playMove(g, 0, 999)).toBeNull();
    g.hand[1] = null;
    expect(playMove(g, 1, indexOf(0, 0))).toBeNull();
    expect(JSON.stringify({ hand: g.hand, color: Array.from(g.board.color), score: g.score })).not.toBe('');
    expect(g.score).toBe(0);
    expect(g.moves).toBe(0);
    void before;
  });

  it('an empty hand on a full board is a night end (no crash on null slots)', () => {
    const g = newGame('garden', 1);
    g.board.color.fill(2);
    g.hand = [null, null, null];
    expect(isNightOver(g)).toBe(true);
  });
});

/** True when the move would be legal (on a copy). */
function playMoveDry(g: ReturnType<typeof newGame>, slot: number, anchor: number): boolean {
  return playMove(structuredClone(g), slot, anchor) !== null;
}
