import type { BoardRenderer, BoardViewOptions } from './board.ts';
import { CanvasBoardView } from './CanvasBoardView.ts';
import { PixiBoardView } from './BoardView.ts';

export type RendererRequest = 'auto' | 'fallback';

export async function createBoard(host: HTMLElement, options: BoardViewOptions, request: RendererRequest = 'auto'): Promise<BoardRenderer> {
  if (request === 'auto') {
    const pixi = new PixiBoardView(options);
    try {
      await pixi.mount(host);
      return pixi;
    } catch (err) {
      console.error('[star-net] PixiJS board renderer failed; switching to the Canvas 2D fallback renderer.', err);
      pixi.destroy();
    }
  } else {
    console.info('[star-net] Canvas 2D fallback renderer forced by ?renderer=fallback');
  }
  const flat = new CanvasBoardView(options);
  await flat.mount(host);
  return flat;
}
