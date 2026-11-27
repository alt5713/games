import type { Board, Pattern, StarKind } from './types.ts';
import { SIZE, idx } from './types.ts';

export interface PatternOptions {
  diagonal: boolean;
}

function runsAlong(board: Board, path: number[], out: Pattern[]): void {
  let start = 0;
  for (let i = 1; i <= path.length; i++) {
    const prev = board[path[i - 1] as number];
    const cur = i < path.length ? board[path[i] as number] : undefined;
    if (cur !== prev || i === path.length) {
      const len = i - start;
      if (prev && len >= 3) out.push({ type: 'line', kind: prev, cells: path.slice(start, i) });
      start = i;
    }
  }
}

function linePaths(diagonal: boolean): number[][] {
  const paths: number[][] = [];
  for (let r = 0; r < SIZE; r++) paths.push(Array.from({ length: SIZE }, (_, c) => idx(r, c)));
  for (let c = 0; c < SIZE; c++) paths.push(Array.from({ length: SIZE }, (_, r) => idx(r, c)));
  if (diagonal) {
    for (let d = -(SIZE - 3); d <= SIZE - 3; d++) {
      const down: number[] = [];
      const up: number[] = [];
      for (let r = 0; r < SIZE; r++) {
        const c = r + d;
        if (c >= 0 && c < SIZE) down.push(idx(r, c));
        const c2 = SIZE - 1 - r + d;
        if (c2 >= 0 && c2 < SIZE) up.push(idx(r, c2));
      }
      paths.push(down, up);
    }
  }
  return paths;
}

const PATHS = { plain: linePaths(false), diagonal: linePaths(true) };

export function findLines(board: Board, diagonal: boolean): Pattern[] {
  const out: Pattern[] = [];
  for (const path of diagonal ? PATHS.diagonal : PATHS.plain) runsAlong(board, path, out);
  return out;
}

export function findClusters(board: Board): Pattern[] {
  const seen = new Set<number>();
  const out: Pattern[] = [];
  for (let start = 0; start < board.length; start++) {
    const kind = board[start];
    if (!kind || seen.has(start)) continue;
    const cells: number[] = [];
    const stack = [start];
    seen.add(start);
    while (stack.length) {
      const cur = stack.pop() as number;
      cells.push(cur);
      const r = Math.floor(cur / SIZE);
      const c = cur % SIZE;
      const next = [
        r > 0 ? cur - SIZE : -1,
        r < SIZE - 1 ? cur + SIZE : -1,
        c > 0 ? cur - 1 : -1,
        c < SIZE - 1 ? cur + 1 : -1,
      ];
      for (const n of next) {
        if (n >= 0 && !seen.has(n) && board[n] === kind) {
          seen.add(n);
          stack.push(n);
        }
      }
    }
    if (cells.length >= 4) out.push({ type: 'cluster', kind, cells: cells.sort((a, b) => a - b) });
  }
  return out;
}

interface Rect {
  r0: number;
  c0: number;
  r1: number;
  c1: number;
  kind: StarKind;
}

function perimeter(rect: Rect): number[] {
  const cells: number[] = [];
  for (let r = rect.r0; r <= rect.r1; r++) {
    for (let c = rect.c0; c <= rect.c1; c++) {
      if (r === rect.r0 || r === rect.r1 || c === rect.c0 || c === rect.c1) cells.push(idx(r, c));
    }
  }
  return cells;
}

function contains(outer: Rect, inner: Rect): boolean {
  return outer !== inner && outer.r0 <= inner.r0 && outer.c0 <= inner.c0 && outer.r1 >= inner.r1 && outer.c1 >= inner.c1;
}

export function findRings(board: Board): Pattern[] {
  const rings: Rect[] = [];
  for (let r0 = 0; r0 < SIZE - 1; r0++) {
    for (let c0 = 0; c0 < SIZE - 1; c0++) {
      const kind = board[idx(r0, c0)];
      if (!kind) continue;
      for (let r1 = r0 + 1; r1 < SIZE; r1++) {
        for (let c1 = c0 + 1; c1 < SIZE; c1++) {
          const rect = { r0, c0, r1, c1, kind };
          if (perimeter(rect).every((i) => board[i] === kind)) rings.push(rect);
        }
      }
    }
  }
  return rings
    .filter((ring) => !rings.some((other) => other.kind === ring.kind && contains(other, ring)))
    .map((ring) => ({ type: 'ring' as const, kind: ring.kind, cells: perimeter(ring) }));
}

export function findPatterns(board: Board, options: PatternOptions): Pattern[] {
  return [...findLines(board, options.diagonal), ...findClusters(board), ...findRings(board)];
}
