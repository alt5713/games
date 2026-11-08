import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import { snapshotAll, loadModels } from './models-snapshot.js';

// Fixture recorded from the pre-refactor models.js (commit db4c02e). Any change to a character's
// boxes, sizes, colors, positions, shadow flags, child order or geometry sharing fails here.
const fixture = JSON.parse(fs.readFileSync('tests/unit/fixtures/models-v1.json', 'utf8'));

describe('models.js refactor keeps every model identical', () => {
  const now = snapshotAll();
  for (const key of Object.keys(fixture)) {
    it(key, () => expect(now[key]).toEqual(fixture[key]));
  }
  it('mesh counts per character', () => {
    const count = n => (n.t === 'Mesh' ? 1 : 0) + n.c.reduce((a, c) => a + count(c), 0);
    expect(['frog', 'duckling', 'hen', 'pig', 'penguin'].map(id => count(now['char:' + id]))).toEqual([8, 8, 11, 12, 9]);
  });
});

describe('cars stay readable on every road (quality step 1 follow-up)', () => {
  const M = loadModels();
  const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
  const lum = h => { const c = hex(h).map(v => v / 255).map(v => (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4)); return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]; };
  const ratio = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };
  const dist = (a, b) => Math.hypot(...hex(a).map((v, i) => v - hex(b)[i]));
  // "buried" = both close in RGB and low luminance contrast against the road
  const buried = (car, road) => dist(car, road) < 60 && ratio(car, road) < 1.6;
  for (const t of Object.keys(M.THEMES)) {
    it(`theme ${t}: no car color is buried in the road`, () => {
      const road = M.THEMES[t].road;
      const colors = new Set();
      for (let i = 0; i < 300; i++) colors.add('#' + M.createVehicle(false, t).children[0].material.color.getHexString());
      for (const c of colors) expect(buried(c, road), `${c} on ${road}`).toBe(false);
    });
  }
  it('cyber keeps all 9 colors (its dark road already separates them)', () => {
    expect(M.THEMES.cyber.carSkip).toBeUndefined();
  });
});
