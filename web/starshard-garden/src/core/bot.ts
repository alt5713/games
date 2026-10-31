/**
 * Greedy one-move bot: used for hints and for the balance simulation.
 * Scores every legal (slot, anchor) by points gained plus a board-health heuristic.
 */
import { evaluateBloom } from './bloom';
import { placementCells, type Board } from './board';
import { CELL_COUNT, NEIGHBORS } from './hex';
import { shapeOf } from './pieces';
import type { GameState } from './game';

export interface BotMove {
  slot: number;
  anchor: number;
  cells: number[];
  value: number;
}

export interface BotWeights {
  points: number;
  empty: number;
  isolated: number;
  bigFirst: number;
}

export const DEFAULT_WEIGHTS: BotWeights = { points: 1, empty: 0.6, isolated: 4, bigFirst: 0.5 };

/** Empty cells whose neighbours are all filled (only a 1-cell piece can use them). */
function isolatedCount(color: Uint8Array): number {
  let n = 0;
  for (let i = 0; i < CELL_COUNT; i++) {
    if (color[i]) continue;
    if (NEIGHBORS[i].every((j) => color[j] !== 0)) n++;
  }
  return n;
}

function emptyCount(color: Uint8Array): number {
  let n = 0;
  for (let i = 0; i < CELL_COUNT; i++) if (!color[i]) n++;
  return n;
}

export function bestMove(s: GameState, w: BotWeights = DEFAULT_WEIGHTS): BotMove | null {
  let best: BotMove | null = null;
  const scratch: Board = { color: new Uint8Array(CELL_COUNT), owner: new Int32Array(CELL_COUNT), lit: new Uint8Array(CELL_COUNT) };
  for (let slot = 0; slot < s.hand.length; slot++) {
    const piece = s.hand[slot];
    if (!piece) continue;
    const size = shapeOf(piece).size;
    for (let a = 0; a < CELL_COUNT; a++) {
      const cells = placementCells(s.board, piece, a);
      if (!cells) continue;
      scratch.color.set(s.board.color);
      scratch.owner.set(s.board.owner);
      scratch.lit.set(s.board.lit);
      for (const i of cells) {
        scratch.color[i] = piece.color;
        scratch.owner[i] = s.serial + 1;
        scratch.lit[i] = 0;
      }
      const bloom = evaluateBloom(scratch, cells, s.serial + 1);
      for (const i of bloom.cleared) scratch.color[i] = 0;
      const value =
        w.points * (bloom.points + size) +
        w.empty * emptyCount(scratch.color) -
        w.isolated * isolatedCount(scratch.color) +
        w.bigFirst * size;
      if (!best || value > best.value) best = { slot, anchor: a, cells, value };
    }
  }
  return best;
}
