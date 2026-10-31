/** Drag-and-drop snapping: maps a pointer position to the best anchor cell. Pure. */
import { placementCells, type Board } from '../core/board';
import { CELLS, hexToPixel, indexOf, pixelToFractional } from '../core/hex';
import { shapeOf, type Piece } from '../core/pieces';
import type { Layout } from './layout';

/** Pixel centroid of a piece's cells, relative to its anchor, at hex size `size`. */
export function pieceCentroid(piece: Piece, size: number): { x: number; y: number } {
  const cells = shapeOf(piece).cells;
  let x = 0;
  let y = 0;
  for (const c of cells) {
    const p = hexToPixel(c.q, c.r, size);
    x += p.x;
    y += p.y;
  }
  return { x: x / cells.length, y: y / cells.length };
}

export interface Snap {
  anchor: number;
  cells: number[];
}

/**
 * The piece is drawn with its centroid at (px, py). Finds the legal anchor whose
 * centroid is closest, within `tolerance` hex sizes; null if none.
 */
export function snapAnchor(l: Layout, board: Board, piece: Piece, px: number, py: number, tolerance = 0.95): Snap | null {
  const cen = pieceCentroid(piece, l.cell);
  const ox = px - l.boardCx - cen.x;
  const oy = py - l.boardCy - cen.y;
  const f = pixelToFractional(ox, oy, l.cell);
  const bq = Math.round(f.q);
  const br = Math.round(f.r);
  let best: Snap | null = null;
  let bestD = (tolerance * l.cell) ** 2;
  for (let dq = -2; dq <= 2; dq++) {
    for (let dr = -2; dr <= 2; dr++) {
      const a = indexOf(bq + dq, br + dr);
      if (a < 0) continue;
      const c = CELLS[a];
      const p = hexToPixel(c.q, c.r, l.cell);
      const d = (p.x - ox) ** 2 + (p.y - oy) ** 2;
      if (d >= bestD) continue;
      const cells = placementCells(board, piece, a);
      if (cells) {
        best = { anchor: a, cells };
        bestD = d;
      }
    }
  }
  return best;
}

/** Index of the hand slot under (x, y), or -1. */
export function slotAt(l: Layout, x: number, y: number): number {
  for (let i = 0; i < l.slots.length; i++) {
    const s = l.slots[i];
    if (x >= s.x && x < s.x + s.w && y >= s.y - l.cell * 0.6 && y < s.y + s.h) return i;
  }
  return -1;
}
