import { describe, expect, it } from 'vitest';
import { Board } from '../../src/core/board';
import { pathCell, pathLength, pathPoint } from '../../src/core/conveyor';

const grid = ['0.1', '.2.', '334'];

describe('Board', () => {
  it('parses grid and counts colors', () => {
    const b = Board.fromGrid(grid);
    expect(b.width).toBe(3);
    expect(b.height).toBe(3);
    expect(b.remaining).toBe(6);
    expect(b.countOf(3)).toBe(2);
    expect(b.get(1, 0)).toBe(-1);
    expect(b.toGrid()).toEqual(grid);
  });

  it('rejects ragged or invalid grids', () => {
    expect(() => Board.fromGrid(['00', '0'])).toThrow();
    expect(() => Board.fromGrid(['0z'])).toThrow();
  });

  it('finds first block in a line from each side', () => {
    const b = Board.fromGrid(grid);
    expect(b.firstInLine('bottom', 1)).toEqual({ x: 1, y: 2, color: 3 });
    expect(b.firstInLine('top', 1)).toEqual({ x: 1, y: 1, color: 2 });
    expect(b.firstInLine('left', 1)).toEqual({ x: 1, y: 1, color: 2 });
    expect(b.firstInLine('right', 0)).toEqual({ x: 2, y: 0, color: 1 });
  });

  it('remove updates counts and exposure', () => {
    const b = Board.fromGrid(grid);
    expect(b.remove(1, 2)).toBe(3);
    expect(b.remove(1, 2)).toBe(-1);
    expect(b.remaining).toBe(5);
    expect(b.firstInLine('bottom', 1)).toEqual({ x: 1, y: 1, color: 2 });
  });

  it('every block of a 3x3 is exposed except none hidden; center of 5x5 solid is hidden', () => {
    expect(Board.fromGrid(grid).exposedBlocks()).toHaveLength(6);
    const solid = Board.fromGrid(['00000', '00000', '00100', '00000', '00000']);
    const exp = solid.exposedCountByColor();
    expect(exp[1]).toBe(0);
    expect(exp[0]).toBe(16);
  });

  it('clone is independent', () => {
    const a = Board.fromGrid(grid);
    const b = a.clone();
    b.remove(0, 0);
    expect(a.remaining).toBe(6);
    expect(b.remaining).toBe(5);
  });
});

describe('conveyor path', () => {
  it('walks bottom → right → top → left', () => {
    const w = 3;
    const h = 2;
    expect(pathLength(w, h)).toBe(10);
    const cells = Array.from({ length: 10 }, (_, i) => pathCell(i, w, h));
    expect(cells.map((c) => c.side[0]).join('')).toBe('bbbrrtttll');
    expect(cells.map((c) => c.line).join('')).toBe('0121021001');
    expect(() => pathCell(10, w, h)).toThrow();
  });
  it('path points sit just outside the board', () => {
    expect(pathPoint(0, 3, 2)).toEqual({ x: 0.5, y: 2.5 });
    expect(pathPoint(3, 3, 2)).toEqual({ x: 3.5, y: 1.5 });
    expect(pathPoint(5, 3, 2)).toEqual({ x: 2.5, y: -0.5 });
    expect(pathPoint(8, 3, 2)).toEqual({ x: -0.5, y: 0.5 });
  });
});
