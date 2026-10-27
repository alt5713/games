import { charToColor, PALETTE } from '../core/palette';

/** 레벨 그리드를 캔버스에 픽셀아트로 그린다. hidden 이면 실루엣만. */
export function artCanvas(grid: string[], px: number, hidden = false, className = 'art'): HTMLCanvasElement {
  const h = grid.length;
  const w = grid[0].length;
  const n = Math.max(w, h);
  const c = document.createElement('canvas');
  c.className = className;
  c.width = n * px;
  c.height = n * px;
  const ctx = c.getContext('2d');
  if (!ctx) return c;
  const ox = Math.floor((n - w) / 2) * px;
  const oy = Math.floor((n - h) / 2) * px;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const v = charToColor(grid[y][x]);
      if (v < 0) continue;
      ctx.fillStyle = hidden ? '#2f2860' : PALETTE[v].css;
      ctx.fillRect(ox + x * px, oy + y * px, px - (px > 4 ? 1 : 0), px - (px > 4 ? 1 : 0));
    }
  }
  return c;
}
