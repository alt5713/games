import type { Board, Pattern, ScoredPattern, ShakeScore, StarKind } from './types.ts';
import { findPatterns } from './patterns.ts';

export interface ScoreContext {
  points: Record<StarKind, number>;
  patternBonus: number;
  diagonal: boolean;
  ringDouble: boolean;
  twinRepeat: boolean;
}

export function baseMultiplier(pattern: Pattern): number {
  const n = pattern.cells.length;
  switch (pattern.type) {
    case 'line':
      return n >= 4 ? 2 : 1;
    case 'cluster':
      return n >= 9 ? 4 : n >= 6 ? 3 : 2;
    case 'ring':
      return n > 4 ? 3 : 2;
  }
}

export function scorePattern(board: Board, pattern: Pattern, ctx: ScoreContext): ScoredPattern {
  const points = pattern.cells.reduce((sum, i) => {
    const kind = board[i];
    return sum + (kind ? ctx.points[kind] : 0);
  }, 0);
  const mult = (baseMultiplier(pattern) + ctx.patternBonus) * (pattern.type === 'ring' && ctx.ringDouble ? 2 : 1);
  const repeats = pattern.kind === 'twin' && ctx.twinRepeat ? 2 : 1;
  return { ...pattern, points, mult, repeats, score: points * mult * repeats };
}

export function scoreBoard(board: Board, ctx: ScoreContext): ShakeScore {
  const patterns = findPatterns(board, { diagonal: ctx.diagonal }).map((p) => scorePattern(board, p, ctx));
  return { total: patterns.reduce((sum, p) => sum + p.score, 0), patterns };
}
