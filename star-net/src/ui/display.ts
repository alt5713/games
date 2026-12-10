import type { ShakeScore } from '../core/types.ts';

export function displayMultiplier(last: ShakeScore | null): number {
  if (!last || last.patterns.length === 0) return 1;
  return Math.max(...last.patterns.map((p) => p.mult));
}

export function fillRatio(jar: number, target: number): number {
  return target > 0 ? Math.max(0, Math.min(1, jar / target)) : 0;
}
