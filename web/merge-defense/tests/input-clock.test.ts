import { describe, expect, it } from 'vitest';
import { MAX_STEPS_PER_FRAME, PREP_FIRST, PREP_NEXT, RunClock } from '../src/core/clock';
import { DRAG_THRESHOLD, DragTracker } from '../src/core/drag';
import { LAYOUTS } from '../src/core/grid';
import { DT, GameSim } from '../src/core/sim';
import { WAVES } from '../src/core/waves';
import { needsRotateHint } from '../src/ui/orientation';

const sim = () => new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: WAVES.slice(0, 10), startGold: 0 });

describe('drag tracker edge cases', () => {
  it('a press without movement is a tap, small jitter too', () => {
    const d = new DragTracker();
    expect(d.begin(1, 7, 100, 100)).toBe(true);
    expect(d.move(1, 100 + DRAG_THRESHOLD - 2, 100)).toBe(false);
    expect(d.end(1, 102, 101)).toEqual({ kind: 'tap', unitId: 7 });
    expect(d.active).toBeNull();
  });

  it('moving past the threshold becomes a drop at the release point', () => {
    const d = new DragTracker();
    d.begin(1, 7, 100, 100);
    expect(d.move(1, 140, 100)).toBe(true);
    expect(d.isDragging(7)).toBe(true);
    expect(d.end(1, 200, 220)).toEqual({ kind: 'drop', unitId: 7, x: 200, y: 220 });
  });

  it('a second finger cannot hijack or finish the drag', () => {
    const d = new DragTracker();
    d.begin(1, 7, 100, 100);
    expect(d.begin(2, 9, 300, 300)).toBe(false);
    expect(d.move(2, 400, 400)).toBe(false);
    expect(d.end(2, 400, 400)).toBeNull();
    expect(d.active?.unitId).toBe(7);
    expect(d.end(1, 100, 100)).toEqual({ kind: 'tap', unitId: 7 });
  });

  it('a cancelled drag ignores the later release', () => {
    const d = new DragTracker();
    d.begin(1, 7, 100, 100);
    d.move(1, 200, 200);
    expect(d.cancel()).toBe(7);
    expect(d.end(1, 300, 300)).toBeNull();
    expect(d.cancel()).toBeNull();
  });

  it('a quick flick that releases far away without move events still drops', () => {
    const d = new DragTracker();
    d.begin(1, 7, 100, 100);
    expect(d.end(1, 180, 100)).toEqual({ kind: 'drop', unitId: 7, x: 180, y: 100 });
  });
});

describe('dropUnit resolves every drop target', () => {
  it('merge, mismatch, same cell, move, path and outside', () => {
    const s = sim();
    const [c0, c1, c2, c3, c4] = s.layout.slots;
    const a = s.placeUnit('beat', 1, c0);
    const b = s.placeUnit('beat', 1, c1);
    const c = s.placeUnit('chord', 1, c2);
    const d = s.placeUnit('beat', 2, c3);
    expect(s.dropUnit(a.id, c0)).toBe('same');
    expect(s.dropUnit(a.id, c2)).toBe('mismatch'); // other type
    expect(s.dropUnit(a.id, c3)).toBe('mismatch'); // other tier
    expect(s.dropUnit(a.id, { col: 0, row: 0 })).toBe('invalid'); // path cell
    expect(s.dropUnit(a.id, { col: -1, row: 3 })).toBe('invalid'); // outside board
    expect(s.dropUnit(a.id, { col: 99, row: 99 })).toBe('invalid');
    expect(s.dropUnit(a.id, c4)).toBe('move');
    expect(s.unitAt(c4)?.id).toBe(a.id);
    expect(s.dropUnit(a.id, c1)).toBe('merge');
    expect(s.units.find((u) => u.id === b.id)?.tier).toBe(2);
    expect(s.units.some((u) => u.id === a.id)).toBe(false);
    // the merged-away unit can no longer be dropped (stale drag after merge)
    expect(s.dropUnit(a.id, c4)).toBe('blocked');
    // tier-2 pair merges into tier 3
    expect(s.dropUnit(b.id, c3)).toBe('merge');
    expect(d.tier).toBe(3);
    expect(c.tier).toBe(1);
  });

  it('max tier units never merge', () => {
    const s = sim();
    const a = s.placeUnit('spark', 7, s.layout.slots[0]);
    s.placeUnit('spark', 7, s.layout.slots[1]);
    expect(s.dropUnit(a.id, s.layout.slots[1])).toBe('mismatch');
  });

  it('drops are blocked after the run ends', () => {
    const s = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [{ hpMul: 1, bonus: 0, groups: [{ enemy: 'buzz', count: 1, interval: 1, delay: 0 }] }], startLives: 1 });
    const a = s.placeUnit('beat', 1, { col: 3, row: 8 });
    s.placeUnit('beat', 1, { col: 4, row: 8 });
    s.startWave();
    while (!s.over) s.step();
    expect(s.dropUnit(a.id, { col: 4, row: 8 })).toBe('blocked');
  });

  it('merging during the card pick is allowed and does not change the phase', () => {
    const s = sim();
    s.phase = 'cardPick';
    const a = s.placeUnit('echo', 1, s.layout.slots[0]);
    s.placeUnit('echo', 1, s.layout.slots[1]);
    expect(s.dropUnit(a.id, s.layout.slots[1])).toBe('merge');
    expect(s.phase).toBe('cardPick');
  });
});

describe('run clock: pause and 2x speed', () => {
  it('1x runs one step per 1/60s, 2x runs two', () => {
    const c = new RunClock();
    expect(c.advance(1000 / 60, false).steps).toBe(1);
    c.toggleSpeed();
    expect(c.speed).toBe(2);
    expect(c.advance(1000 / 60, false).steps).toBe(2);
  });

  it('simulated time over many frames matches real time x speed', () => {
    for (const speed of [1, 2] as const) {
      const c = new RunClock();
      if (speed === 2) c.toggleSpeed();
      let steps = 0;
      for (let i = 0; i < 600; i++) steps += c.advance(1000 / 60, false).steps;
      expect(steps * DT).toBeCloseTo(10 * speed, 1);
    }
  });

  it('nothing advances while paused, for any reason, and speed survives pausing', () => {
    const c = new RunClock();
    c.toggleSpeed();
    c.pause('user');
    c.pause('hidden');
    expect(c.advance(50, true)).toEqual({ steps: 0, prepExpired: false });
    expect(c.prepTimer).toBe(PREP_FIRST);
    c.resume('user');
    expect(c.paused).toBe(true); // still hidden
    c.resume('hidden');
    expect(c.paused).toBe(false);
    expect(c.speed).toBe(2);
    expect(c.advance(1000 / 60, false).steps).toBe(2);
  });

  it('a huge delta after returning to the tab is clamped (no burst of ticks)', () => {
    const c = new RunClock();
    c.toggleSpeed();
    const r = c.advance(60_000, true);
    expect(r.steps).toBeLessThanOrEqual(MAX_STEPS_PER_FRAME);
    expect(c.prepTimer).toBeCloseTo(PREP_FIRST - 0.2, 5);
    expect(c.advance(0, true).steps).toBe(0);
    expect(c.advance(Number.NaN, true).steps).toBe(0);
    expect(c.advance(-5, true).steps).toBe(0);
  });

  it('prep countdown runs faster at 2x and the next countdown is shorter', () => {
    const c = new RunClock();
    c.toggleSpeed();
    let expired = false;
    let frames = 0;
    while (!expired) {
      expired = c.advance(100, true).prepExpired;
      frames++;
    }
    expect(frames).toBe(Math.ceil(PREP_FIRST / 0.2));
    c.waveStarted();
    expect(c.prepTimer).toBe(PREP_NEXT);
  });

  it('prep countdown does not tick outside the prep phase', () => {
    const c = new RunClock();
    c.advance(100, false);
    expect(c.prepTimer).toBe(PREP_FIRST);
  });
});

describe('screen rotation', () => {
  it('asks to rotate only for phones held sideways', () => {
    expect(needsRotateHint(844, 390, true)).toBe(true);
    expect(needsRotateHint(390, 844, true)).toBe(false);
    expect(needsRotateHint(1280, 720, false)).toBe(false); // desktop window
    expect(needsRotateHint(1180, 820, true)).toBe(false); // tablet landscape letterboxes fine
  });
});
