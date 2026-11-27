import { SIZE } from '../core/types.ts';

export interface BoardLayout {
  cx: number;
  cy: number;
  hoop: number;
  cell: number;
  originX: number;
  originY: number;
}

export function boardLayout(width: number, height: number): BoardLayout {
  const size = Math.max(1, Math.min(width, height));
  const hoop = size * 0.47;
  const span = hoop * 1.22;
  const cell = span / SIZE;
  const cx = width / 2;
  const cy = height / 2;
  return { cx, cy, hoop, cell, originX: cx - span / 2, originY: cy - span / 2 };
}

export function cellCenter(layout: BoardLayout, index: number): { x: number; y: number } {
  const r = Math.floor(index / SIZE);
  const c = index % SIZE;
  return { x: layout.originX + (c + 0.5) * layout.cell, y: layout.originY + (r + 0.5) * layout.cell };
}

export function cellAt(layout: BoardLayout, x: number, y: number): number {
  const c = Math.floor((x - layout.originX) / layout.cell);
  const r = Math.floor((y - layout.originY) / layout.cell);
  return r >= 0 && r < SIZE && c >= 0 && c < SIZE ? r * SIZE + c : -1;
}
