import { describe, expect, it } from 'vitest';
import { Rng } from '../../src/core/rng';
import { Pool } from '../../src/core/pool';
import { normalize, clamp } from '../../src/core/vec';

describe('Rng', () => {
  it('같은 시드는 같은 수열', () => {
    const a = new Rng(42);
    const b = new Rng(42);
    for (let i = 0; i < 100; i++) expect(a.next()).toBe(b.next());
  });
  it('범위와 가중치', () => {
    const r = new Rng(7);
    for (let i = 0; i < 1000; i++) {
      const v = r.int(2, 5);
      expect(v).toBeGreaterThanOrEqual(2);
      expect(v).toBeLessThanOrEqual(5);
    }
    expect(r.weighted([0, 0])).toBe(-1);
    for (let i = 0; i < 100; i++) expect(r.weighted([0, 1, 0])).toBe(1);
  });
});

describe('Pool', () => {
  const mk = () => new Pool(4, () => ({ poolIndex: -1, v: 0 }));
  it('용량까지 acquire, 초과 시 null + dropped', () => {
    const p = mk();
    for (let i = 0; i < 4; i++) expect(p.acquire()).not.toBeNull();
    expect(p.acquire()).toBeNull();
    expect(p.dropped).toBe(1);
  });
  it('release 는 swap-remove 로 활성 구간을 유지하고 객체를 재사용', () => {
    const p = mk();
    const a = p.acquire()!;
    const b = p.acquire()!;
    const c = p.acquire()!;
    a.v = 1;
    b.v = 2;
    c.v = 3;
    p.release(a);
    expect(p.count).toBe(2);
    const live = p.items.slice(0, p.count).map((x) => x.v).sort();
    expect(live).toEqual([2, 3]);
    for (let i = 0; i < p.count; i++) expect(p.items[i].poolIndex).toBe(i);
    p.release(a); // 두 번 release 는 무시
    expect(p.count).toBe(2);
    const d = p.acquire()!;
    expect(d).toBe(a); // 같은 객체 재사용
  });
  it('releaseWhere', () => {
    const p = mk();
    for (let i = 0; i < 4; i++) p.acquire()!.v = i;
    expect(p.releaseWhere((x) => x.v % 2 === 0)).toBe(2);
    expect(p.items.slice(0, p.count).map((x) => x.v).sort()).toEqual([1, 3]);
  });
});

describe('vec', () => {
  it('normalize / clamp', () => {
    expect(normalize(0, 0)).toEqual({ x: 0, y: 0 });
    const n = normalize(3, 4);
    expect(n.x).toBeCloseTo(0.6);
    expect(clamp(5, 0, 3)).toBe(3);
  });
});
