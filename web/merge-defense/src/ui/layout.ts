import { COLS, ROWS, type Cell } from '../core/grid';
import { BOARD_X, BOARD_Y, CELL } from './theme';

/** Board cell -> game pixel (cell center). Pure so tests can cover input mapping. */
export const cellToPx = (col: number, row: number) => ({ x: BOARD_X + (col + 0.5) * CELL, y: BOARD_Y + (row + 0.5) * CELL });

/** Game pixel -> board cell (may be outside the board; callers validate). */
export const pxToCell = (x: number, y: number): Cell => ({ col: Math.floor((x - BOARD_X) / CELL), row: Math.floor((y - BOARD_Y) / CELL) });

/** Sim coordinates (cell units, centers at +0.5) -> game pixels. */
export const simToPx = (x: number, y: number) => ({ x: BOARD_X + x * CELL, y: BOARD_Y + y * CELL });

export const BOARD_PX = { x: BOARD_X, y: BOARD_Y, w: COLS * CELL, h: ROWS * CELL };
