import { describe, expect, it } from 'vitest';
import { validateLevel, type LevelData } from '../../src/core/level';
import samples from '../../src/data/sample-levels.json';
import schema from '../../src/data/level.schema.json';

describe('level schema', () => {
  it('ships exactly 5 sample levels that validate', () => {
    expect(samples).toHaveLength(5);
    for (const l of samples) expect(validateLevel(l), l.id).toEqual([]);
  });

  it('json schema lists every LevelData key as required', () => {
    const keys: (keyof LevelData)[] = ['schemaVersion', 'id', 'index', 'name', 'art', 'width', 'height', 'grid', 'lanes', 'slots', 'beltCapacity', 'stepMs', 'difficulty'];
    expect([...schema.required].sort()).toEqual([...keys].sort());
  });

  it('detects ammo/block imbalance', () => {
    const bad = structuredClone(samples[1]) as LevelData;
    bad.lanes[0][0].a += 1;
    expect(validateLevel(bad).join()).toMatch(/ammo 16 != blocks 25|ammo 26 != blocks 25/);
  });

  it('detects malformed fields', () => {
    expect(validateLevel(null)).not.toEqual([]);
    const bad = { ...(samples[0] as LevelData), width: 99 };
    expect(validateLevel(bad)).toContain('width must be 4..32');
    const bad2 = { ...(samples[0] as LevelData), grid: ['..', '..'] };
    expect(validateLevel(bad2).length).toBeGreaterThan(0);
  });
});
