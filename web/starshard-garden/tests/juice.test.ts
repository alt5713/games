import { describe, expect, it } from 'vitest';
import { CELLS, NEIGHBORS, hexDistance, indexOf, LINES } from '../src/core/hex';
import { createBoard } from '../src/core/board';
import { JUICE, approach, bloomWaveDelays, constellationEdges, lineEnds, litLinks, settleScale } from '../src/ui/juice';
import { MAX_PARTICLES, Particles } from '../src/ui/particles';
import { Momo } from '../src/ui/momo';

describe('planting pop', () => {
  it('starts enlarged, settles exactly at 1 and never shrinks the shard much', () => {
    expect(settleScale(0)).toBeCloseTo(JUICE.settleFrom);
    expect(settleScale(1)).toBe(1);
    expect(settleScale(2)).toBe(1);
    for (let k = 0; k <= 1; k += 0.05) {
      expect(settleScale(k)).toBeGreaterThan(0.9);
      expect(settleScale(k)).toBeLessThanOrEqual(JUICE.settleFrom + 1e-9);
    }
  });
});

describe('bloom wave', () => {
  it('ripples outward from the planted cells', () => {
    const row = LINES.find((l) => l.dir === 0 && l.value === 0)!.cells; // 9-cell middle row
    const placed = [row[0]];
    const d = bloomWaveDelays(row, placed);
    expect(d[0]).toBe(0);
    for (let k = 1; k < row.length; k++) expect(d[k]).toBe(k * JUICE.waveStepMs);
    expect(bloomWaveDelays(row, [])).toEqual(row.map(() => 0));
  });

  it('a full 3-direction cross bloom finishes its wave in under a second', () => {
    const all = CELLS.map((_, i) => i);
    const delays = bloomWaveDelays(all, [indexOf(0, 0)]);
    expect(Math.max(...delays) + JUICE.fadeMs).toBeLessThan(1000);
  });

  it('beams span the whole line', () => {
    for (const l of LINES) {
      const [a, b] = lineEnds(l.id);
      expect(hexDistance(CELLS[a], CELLS[b])).toBe(l.cells.length - 1);
    }
  });
});

describe('constellation links', () => {
  it('form a spanning tree of neighbouring cells', () => {
    const group = [indexOf(0, 0), indexOf(1, 0), indexOf(1, -1), indexOf(2, -1), indexOf(0, 1)];
    const edges = constellationEdges(group);
    expect(edges).toHaveLength(group.length - 1);
    const reached = new Set([group[0]]);
    for (const [a, b] of edges) {
      expect(NEIGHBORS[a]).toContain(b);
      expect(reached.has(a)).toBe(true);
      reached.add(b);
    }
    expect(reached.size).toBe(group.length);
    expect(constellationEdges([indexOf(0, 0)])).toEqual([]);
  });

  it('resting links only join lit neighbours of the same colour', () => {
    const b = createBoard();
    const [x, y, z] = [indexOf(0, 0), indexOf(1, 0), indexOf(2, 0)];
    b.color[x] = 2; b.color[y] = 2; b.color[z] = 3;
    b.lit[x] = 1; b.lit[y] = 1; b.lit[z] = 1;
    expect(litLinks(b.color, b.lit)).toEqual([[x, y]]);
    b.lit[y] = 0;
    expect(litLinks(b.color, b.lit)).toEqual([]);
  });
});

describe('ghost easing and effect budget', () => {
  it('approaches the target frame-rate independently and lands exactly', () => {
    let a = 100;
    for (let i = 0; i < 4; i++) a = approach(a, 0, 16.7);
    let b = 100;
    for (let i = 0; i < 2; i++) b = approach(b, 0, 33.4);
    expect(a).toBeCloseTo(b, 5);
    let c = 30;
    for (let i = 0; i < 60; i++) c = approach(c, 0, 16);
    expect(c).toBe(0);
    expect(approach(5, 0, 0)).toBe(5);
  });

  it('the biggest possible bloom stays within the particle cap', () => {
    const p = new Particles();
    for (let i = 0; i < CELLS.length; i++) p.bloomAt(0, 0, 10, 'x', 0, i * 10);
    p.shower(0, 0, 100, 0, 40);
    p.ring(0, 0, 10, 'x', 0);
    expect(p.count).toBeLessThanOrEqual(MAX_PARTICLES);
  });

  it('Momo looks toward the dragged shard (bounded gaze)', () => {
    const m = new Momo();
    m.lookAt(500, -500);
    const fake = { save() {}, restore() {}, translate() {}, scale() {}, beginPath() {}, ellipse() {}, fill() {}, moveTo() {}, quadraticCurveTo() {}, lineTo() {}, closePath() {}, roundRect() {}, stroke() {}, arc() {}, rotate() {}, fillText() {}, measureText: () => ({ width: 10 }), createRadialGradient: () => ({ addColorStop() {} }) } as unknown as CanvasRenderingContext2D;
    for (let i = 0; i < 40; i++) m.draw(fake, 0, 0, 60, i * 16);
    expect(m.gaze.x).toBeGreaterThan(0.5);
    expect(m.gaze.y).toBeLessThan(-0.5);
    expect(Math.hypot(m.gaze.x, m.gaze.y)).toBeLessThanOrEqual(1.0001);
  });
});
