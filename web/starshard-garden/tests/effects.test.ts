import { describe, expect, it } from 'vitest';
import { MAX_PARTICLES, Particles } from '../src/ui/particles';
import { Momo } from '../src/ui/momo';

describe('particles', () => {
  it('caps the pool size', () => {
    const p = new Particles();
    for (let i = 0; i < 500; i++) p.bloomAt(0, 0, 10, '#fff', 0);
    expect(p.count).toBe(MAX_PARTICLES);
  });

  it('reduced motion keeps only the flower per bloom and skips showers/rings', () => {
    const p = new Particles();
    p.reduced = true;
    p.bloomAt(0, 0, 10, '#fff', 0);
    p.shower(0, 0, 10, 0);
    p.ring(0, 0, 10, '#fff', 0);
    expect(p.count).toBe(1);
  });
});

describe('Momo reactions', () => {
  it('happy and wow are temporary; sleep and worry persist until reset/calm', () => {
    const m = new Momo();
    m.react('happy', 'hi', 0, 1000);
    expect(m.mood).toBe('happy');
    expect(m.speech).toBe('hi');
    m.react('worry', '', 0);
    m.calm();
    expect(m.mood).toBe('idle');
    m.react('sleep', 'zzz', 0);
    m.calm();
    expect(m.mood).toBe('sleep');
    m.reset();
    expect(m.mood).toBe('idle');
  });
});
