/** Garden board state and placement rules. */
import { CELLS, CELL_COUNT, indexOf } from './hex';
import { shapeOf, type Piece } from './pieces';

export interface Board {
  /** Colour per cell (0 = empty). */
  color: Uint8Array;
  /** Serial number of the piece that filled the cell (0 = empty). */
  owner: Int32Array;
  /** 1 when the shard already shines in a constellation (cannot join another one). */
  lit: Uint8Array;
}

export function createBoard(): Board {
  return { color: new Uint8Array(CELL_COUNT), owner: new Int32Array(CELL_COUNT), lit: new Uint8Array(CELL_COUNT) };
}

export function cloneBoard(b: Board): Board {
  return { color: b.color.slice(), owner: b.owner.slice(), lit: b.lit.slice() };
}

export function filledCount(b: Board): number {
  let n = 0;
  for (let i = 0; i < CELL_COUNT; i++) if (b.color[i] !== 0) n++;
  return n;
}

/**
 * Cell indices the piece would cover with its anchor on cell `anchor`,
 * or null if any cell is outside the garden or already planted.
 */
export function placementCells(b: Board, piece: Piece, anchor: number): number[] | null {
  if (anchor < 0 || anchor >= CELL_COUNT) return null;
  const a = CELLS[anchor];
  const out: number[] = [];
  for (const o of shapeOf(piece).cells) {
    const i = indexOf(a.q + o.q, a.r + o.r);
    if (i < 0 || b.color[i] !== 0) return null;
    out.push(i);
  }
  return out;
}

export function canPlaceAt(b: Board, piece: Piece, anchor: number): boolean {
  return placementCells(b, piece, anchor) !== null;
}

/** Every anchor cell where the piece fits. */
export function validAnchors(b: Board, piece: Piece): number[] {
  const out: number[] = [];
  for (let i = 0; i < CELL_COUNT; i++) if (placementCells(b, piece, i)) out.push(i);
  return out;
}

export function canPlaceAnywhere(b: Board, piece: Piece): boolean {
  for (let i = 0; i < CELL_COUNT; i++) if (placementCells(b, piece, i)) return true;
  return false;
}

/** Plants the piece (mutates the board). Returns the filled cells, or null if it does not fit. */
export function plant(b: Board, piece: Piece, anchor: number, serial: number): number[] | null {
  const cells = placementCells(b, piece, anchor);
  if (!cells) return null;
  for (const i of cells) {
    b.color[i] = piece.color;
    b.owner[i] = serial;
    b.lit[i] = 0;
  }
  return cells;
}
