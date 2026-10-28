import { describe, expect, it } from 'vitest';
import {
  beatLengthMs, beatPhase, calibrateOffset, judge, nearestBeat, perceivedT0, rating, RATING_THRESHOLDS, RhythmTracker, WINDOWS,
} from '../../src/core/beat';
import { needsRotateHint, PauseState } from '../../src/core/pause';

const grid = { bpm: 120, t0: 1000 }; // 500ms 박자

describe('beat timing', () => {
  it('finds the nearest beat with a signed offset', () => {
    expect(beatLengthMs(120)).toBe(500);
    expect(nearestBeat(grid, 1000)).toEqual({ beat: 0, offsetMs: 0 });
    expect(nearestBeat(grid, 1530)).toEqual({ beat: 1, offsetMs: 30 });
    expect(nearestBeat(grid, 1940)).toEqual({ beat: 2, offsetMs: -60 });
    expect(nearestBeat(grid, 900).beat).toBe(0);
    expect(beatPhase(grid, 1250)).toBeCloseTo(0.5);
    expect(beatPhase(grid, 750)).toBeCloseTo(0.5);
  });

  it('judges by window edges (inclusive)', () => {
    expect(judge(0)).toBe('perfect');
    expect(judge(-WINDOWS.perfect)).toBe('perfect');
    expect(judge(WINDOWS.perfect + 1)).toBe('great');
    expect(judge(-WINDOWS.great)).toBe('great');
    expect(judge(WINDOWS.good)).toBe('good');
    expect(judge(WINDOWS.good + 1)).toBe('miss');
  });

  it('compensates output latency and the user offset', () => {
    expect(perceivedT0(grid, 40, 20)).toBe(1060);
    const tr = new RhythmTracker();
    // 박자 1500ms + 지연 40 + 보정 20 = 1560 에 탭하면 완벽
    expect(tr.judgeTap(grid, 1560, 40, 20)).toMatchObject({ judgement: 'perfect', offsetMs: 0, beat: 1 });
    // 보정 없이 같은 탭은 60ms 늦음 → great
    expect(new RhythmTracker().judgeTap(grid, 1560).judgement).toBe('great');
  });

  it('tracks combo, max combo, accuracy and blocks double-dipping one beat', () => {
    const tr = new RhythmTracker();
    expect(tr.judgeTap(grid, 1500).combo).toBe(1);
    expect(tr.judgeTap(grid, 1510).judgement).toBe('miss'); // 같은 박자 연타
    expect(tr.combo).toBe(0);
    tr.judgeTap(grid, 2000);
    tr.judgeTap(grid, 2580); // 80ms → great
    expect(tr.counts).toEqual({ perfect: 2, great: 1, good: 0, miss: 1 });
    expect(tr.maxCombo).toBe(2);
    expect(tr.accuracy).toBeCloseTo((2 + 0.75) / 4);
    expect(new RhythmTracker().accuracy).toBe(0);
  });

  it('rates clears ★1..★3; ★3 needs no continues', () => {
    expect(rating(0, 0)).toBe(1);
    expect(rating(RATING_THRESHOLDS.two, 0)).toBe(2);
    expect(rating(RATING_THRESHOLDS.three, 0)).toBe(3);
    expect(rating(1, 1)).toBe(2);
  });
});

describe('audio latency calibration', () => {
  it('uses the median offset, ignores outliers and clamps', () => {
    const taps = [1580, 2070, 2590, 3075, 3580, 4240 /* outlier */, 4585];
    expect(calibrateOffset(grid, taps, 0)).toBe(80);
    // 시스템 지연 50ms 를 이미 알고 있으면 그만큼 뺀 나머지만 사용자 보정
    expect(calibrateOffset(grid, taps, 50)).toBe(30);
    expect(calibrateOffset(grid, [1500, 2000], 0)).toBeNull();
    const slow = { bpm: 60, t0: 0 };
    const late = [0, 1, 2, 3, 4, 5].map((i) => i * 1000 + 320);
    expect(calibrateOffset(slow, late, 0)).toBe(250);
  });
});

describe('pause reasons', () => {
  it('resumes only after every reason is cleared', () => {
    const p = new PauseState();
    p.add('menu');
    p.add('hidden');
    p.remove('hidden');
    expect(p.paused).toBe(true);
    expect(p.list()).toEqual(['menu']);
    p.remove('menu');
    expect(p.paused).toBe(false);
    p.add('rotate');
    p.clear();
    expect(p.paused).toBe(false);
  });

  it('asks to rotate only for landscape touch screens', () => {
    expect(needsRotateHint(915, 412, true)).toBe(true);
    expect(needsRotateHint(412, 915, true)).toBe(false);
    expect(needsRotateHint(1280, 800, false)).toBe(false);
  });
});
