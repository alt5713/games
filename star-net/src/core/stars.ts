import type { Board, Cell, StarKind } from './types.ts';
import { CELLS } from './types.ts';
import type { Rng } from './rng.ts';

export const BASE_POINTS: Record<StarKind, number> = {
  dew: 1,
  crescent: 2,
  meteor: 3,
  twin: 4,
  polaris: 7,
};

const BASE_WEIGHTS: Record<StarKind, number> = {
  dew: 34,
  crescent: 26,
  meteor: 20,
  twin: 11,
  polaris: 4,
};

export const EMPTY_WEIGHT = 5;

export function weightsFor(stage: number): (readonly [Cell, number])[] {
  const s = Math.max(0, stage - 1);
  return [
    ['dew', BASE_WEIGHTS.dew - s * 1.2],
    ['crescent', BASE_WEIGHTS.crescent],
    ['meteor', BASE_WEIGHTS.meteor + s * 0.3],
    ['twin', BASE_WEIGHTS.twin + s * 0.6],
    ['polaris', BASE_WEIGHTS.polaris + s * 0.3],
    [null, EMPTY_WEIGHT],
  ];
}

export function rollCell(rng: Rng, stage: number): Cell {
  return rng.weighted(weightsFor(stage));
}

export function rollBoard(rng: Rng, stage: number, keep: Board | null = null, locks: readonly number[] = []): Board {
  const board: Board = [];
  for (let i = 0; i < CELLS; i++) {
    const kept = keep && locks.includes(i) ? keep[i] : undefined;
    board.push(kept !== undefined ? kept : rollCell(rng, stage));
  }
  return board;
}
