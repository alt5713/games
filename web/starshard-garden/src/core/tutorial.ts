/**
 * First-play tutorial for young players: three tiny guided moves on a prepared
 * garden (drag → row bloom → constellation), then the real round starts.
 * Pure data + rules so the steps can be unit-tested; the UI lives in src/ui/app.ts.
 */
import { createBoard, placementCells, type Board } from './board';
import { indexOf } from './hex';
import type { GameState, MoveResult } from './game';
import type { ColorId, Piece } from './pieces';
import type { StringKey } from './i18n';

export type TutorialStepId = 'drag' | 'bloom' | 'star';

export interface TutorialStep {
  id: TutorialStepId;
  /** One short sentence (kids). */
  textKey: StringKey;
  /** Planted cells as [q, r, colour]. */
  planted: [number, number, ColorId][];
  piece: Piece;
  /** Hand slot the shard sits in (the middle one is easiest to reach). */
  slot: number;
  /** Cells the shard should cover. */
  target: [number, number][];
  /** Only the target spot is accepted (otherwise the shard hops back). */
  strict: boolean;
}

export const TUTORIAL_STEPS: readonly TutorialStep[] = [
  {
    id: 'drag',
    textKey: 'tutStep1',
    planted: [],
    piece: { shapeId: 'sprout-2', color: 4 },
    slot: 1,
    target: [[0, 0], [1, 0]],
    strict: false,
  },
  {
    id: 'bloom',
    // The top row (r = -4) has 5 cells: 3 are planted, the shard fills the last 2.
    textKey: 'tutStep2',
    planted: [[0, -4, 1], [1, -4, 2], [2, -4, 1]],
    piece: { shapeId: 'sprout-2', color: 5 },
    slot: 1,
    target: [[3, -4], [4, -4]],
    strict: true,
  },
  {
    id: 'star',
    textKey: 'tutStep3',
    planted: [[-1, 0, 3], [0, 0, 3]],
    piece: { shapeId: 'seed-1', color: 3 },
    slot: 1,
    target: [[1, 0]],
    strict: true,
  },
];

export function targetCells(step: TutorialStep): number[] {
  return step.target.map(([q, r]) => indexOf(q, r)).sort((a, b) => a - b);
}

/** Anchor cell that makes `piece` cover exactly `cells` on `board`, or -1. */
export function anchorFor(board: Board, piece: Piece, cells: readonly number[]): number {
  const want = [...cells].sort((a, b) => a - b).join(',');
  for (let a = 0; a < board.color.length; a++) {
    const got = placementCells(board, piece, a);
    if (got && [...got].sort((x, y) => x - y).join(',') === want) return a;
  }
  return -1;
}

/** Prepares the garden and hand for a step (mutates the round). Returns the target anchor. */
export function setupStep(g: GameState, step: TutorialStep): number {
  g.board = createBoard();
  let serial = 100;
  for (const [q, r, c] of step.planted) {
    const i = indexOf(q, r);
    g.board.color[i] = c;
    g.board.owner[i] = serial++;
  }
  g.serial = serial;
  g.hand = [null, null, null];
  g.hand[step.slot] = { ...step.piece };
  g.over = false;
  return anchorFor(g.board, step.piece, targetCells(step));
}

/** Whether a drop on `anchor` is accepted in this step. */
export function acceptsDrop(step: TutorialStep, targetAnchor: number, anchor: number): boolean {
  return !step.strict || anchor === targetAnchor;
}

/** Whether the move completed what the step teaches. */
export function stepDone(step: TutorialStep, res: MoveResult): boolean {
  if (step.id === 'bloom') return res.bloom.lines.length > 0;
  if (step.id === 'star') return res.bloom.constellations.length > 0;
  return res.placed.length > 0;
}
