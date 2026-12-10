import type { Board, ScoredPattern } from '../core/types.ts';

export interface BoardSnapshot {
  board: Board;
  locks: number[];
  focus: number;
  showFocus: boolean;
  interactive: boolean;
  dim: boolean;
}

export interface BoardViewOptions {
  onCellTap: (index: number) => void;
  reduceMotion: () => boolean;
  onContextLost?: () => void;
}

export type RendererKind = 'pixi-webgl' | 'pixi-webgpu' | 'pixi-canvas' | 'canvas2d';

export interface BoardRenderer {
  readonly kind: RendererKind;
  readonly canvas: HTMLCanvasElement;
  mount(host: HTMLElement): Promise<void>;
  resize(): void;
  update(next: BoardSnapshot): void;
  animateShake(changed: number[], transformed: number[], patterns: ScoredPattern[]): void;
  animateRedraw(changed: number[]): void;
  clearHighlights(): void;
  destroy(): void;
}

export const EMPTY_SNAPSHOT: BoardSnapshot = { board: [], locks: [], focus: 0, showFocus: false, interactive: false, dim: true };

export function hostSize(host: HTMLElement): { width: number; height: number } {
  return { width: Math.max(1, Math.round(host.clientWidth)), height: Math.max(1, Math.round(host.clientHeight)) };
}

export function boardChanged(prev: BoardSnapshot, next: BoardSnapshot): boolean {
  return next.board.length !== prev.board.length || next.board.some((k, i) => k !== prev.board[i]);
}
