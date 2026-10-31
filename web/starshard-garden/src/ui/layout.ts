/**
 * Screen layout in CSS pixels. Pure so that e2e tests can compute the same
 * coordinates as the game (hand slots, cell centres) without debug hooks.
 */
import { CELLS, hexToPixel } from '../core/hex';

export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface Layout {
  width: number;
  height: number;
  /** The portrait play column (centred on wide screens). */
  column: Rect;
  hudHeight: number;
  boardCx: number;
  boardCy: number;
  /** Hex circumradius on the board. */
  cell: number;
  tray: Rect;
  slots: Rect[];
  /** Hex size for pieces resting in the tray. */
  trayCell: number;
  momo: { x: number; y: number; size: number };
}

const SQRT3 = Math.sqrt(3);
/** Board extent in units of the hex size (radius 4, pointy-top). */
const BOARD_W = SQRT3 * 9;
const BOARD_H = 14;

/**
 * @param safeTop / safeBottom  device safe-area insets (notch, home indicator) in CSS px;
 *   the HUD moves below the notch and the tray stays above the home indicator.
 */
export function computeLayout(width: number, height: number, safeTop = 0, safeBottom = 0): Layout {
  const colW = Math.min(width, Math.max(320, height * 0.64));
  const column = { x: (width - colW) / 2, y: 0, w: colW, h: height };
  const hudHeight = Math.round(Math.min(96, Math.max(64, height * 0.1))) + safeTop;
  const trayH = Math.round(Math.min(220, Math.max(130, height * 0.22)));
  const tray = { x: column.x, y: height - safeBottom - trayH, w: colW, h: trayH };
  const availH = tray.y - hudHeight;
  const cell = Math.min((colW * 0.94) / BOARD_W, (availH * 0.94) / BOARD_H);
  const boardCx = column.x + colW / 2;
  const boardCy = hudHeight + availH / 2;
  const slotW = colW / 3;
  const slots = [0, 1, 2].map((i) => ({ x: column.x + slotW * i, y: tray.y, w: slotW, h: trayH }));
  const trayCell = Math.min(cell * 0.62, slotW / (SQRT3 * 4.6), trayH / 9);
  const momoSize = Math.max(44, Math.min(78, colW * 0.15));
  const momo = { x: column.x + momoSize * 0.75, y: tray.y - momoSize * 0.55, size: momoSize };
  return { width, height, column, hudHeight, boardCx, boardCy, cell, tray, slots, trayCell, momo };
}

/** Screen position of a board cell centre. */
export function cellCenter(l: Layout, index: number): { x: number; y: number } {
  const c = CELLS[index];
  const p = hexToPixel(c.q, c.r, l.cell);
  return { x: l.boardCx + p.x, y: l.boardCy + p.y };
}

export function slotCenter(l: Layout, slot: number): { x: number; y: number } {
  const s = l.slots[slot];
  return { x: s.x + s.w / 2, y: s.y + s.h / 2 };
}

/** Vertical lift applied to a dragged piece on touch so the finger does not cover it. */
export function dragLift(l: Layout, pointerType: string): number {
  return pointerType === 'touch' ? l.cell * 2.6 : 0;
}
