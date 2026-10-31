import type { SaveState } from '../core/types';
import { standaloneSVG, type BottleOpts } from './art';

export type FrameId = 'plain' | 'wood' | 'lace' | 'star' | 'gold';

export function framesFor(state: SaveState): FrameId[] {
  const f: FrameId[] = ['plain', 'wood'];
  if (state.shop.owned.includes('photo_pack')) f.push('lace', 'star');
  if (state.shop.owned.includes('supporter')) f.push('gold');
  return f;
}

/** 병 전체를 세로 9:16 캔버스(1080x1920)에 그려 PNG Blob으로 */
export async function renderPhoto(state: SaveState, o: BottleOpts, frame: FrameId, label: string, small: string): Promise<Blob> {
  const W = 1080, H = 1920;
  const canvas = document.createElement('canvas');
  canvas.width = W; canvas.height = H;
  const c = canvas.getContext('2d')!;
  const frameColor: Record<FrameId, [string, string]> = {
    plain: ['#fffaf3', '#f3e6d6'], wood: ['#d8b48a', '#b08a60'], lace: ['#fff6fa', '#f3c6d6'], star: ['#3f4a7a', '#8d8fb8'], gold: ['#f6e3a6', '#d4ae4c'],
  };
  const [f1, f2] = frameColor[frame];
  const g = c.createLinearGradient(0, 0, W, H);
  g.addColorStop(0, f1); g.addColorStop(1, f2);
  c.fillStyle = g;
  c.fillRect(0, 0, W, H);
  if (frame === 'lace') { c.fillStyle = '#ffffff'; for (let x = 30; x < W; x += 60) for (const y of [30, H - 30]) { c.beginPath(); c.arc(x, y, 18, 0, Math.PI * 2); c.fill(); } }
  if (frame === 'star') { c.fillStyle = '#fff6b0'; for (let i = 0; i < 60; i++) { c.beginPath(); c.arc((i * 997) % W, (i * 613) % H, 3 + (i % 3), 0, Math.PI * 2); c.fill(); } }
  // 병 그림
  const inner = { x: 60, y: 60, w: W - 120, h: H - 300 };
  c.fillStyle = '#ffffff';
  roundRect(c, inner.x - 6, inner.y - 6, inner.w + 12, inner.h + 12, 36); c.fill();
  const svg = standaloneSVG(state, o, inner.w, inner.h);
  const img = await loadSvg(svg);
  c.save();
  roundRect(c, inner.x, inner.y, inner.w, inner.h, 30); c.clip();
  c.drawImage(img, inner.x, inner.y, inner.w, inner.h);
  if (frame === 'star' || frame === 'lace') { c.fillStyle = frame === 'star' ? 'rgba(255,214,150,.12)' : 'rgba(255,200,220,.10)'; c.fillRect(inner.x, inner.y, inner.w, inner.h); }
  c.restore();
  // 라벨
  const dark = frame === 'star';
  c.fillStyle = dark ? '#fff' : '#4a4e69';
  c.textAlign = 'center';
  c.font = '600 64px "Apple SD Gothic Neo", "Noto Sans KR", sans-serif';
  c.fillText(label, W / 2, H - 150);
  c.font = '400 34px "Apple SD Gothic Neo", "Noto Sans KR", sans-serif';
  c.fillStyle = dark ? 'rgba(255,255,255,.8)' : '#7a7f9a';
  c.fillText(small, W / 2, H - 90);
  return new Promise((res, rej) => canvas.toBlob((b) => (b ? res(b) : rej(new Error('toBlob'))), 'image/png'));
}

function roundRect(c: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number) {
  c.beginPath();
  c.moveTo(x + r, y);
  c.arcTo(x + w, y, x + w, y + h, r);
  c.arcTo(x + w, y + h, x, y + h, r);
  c.arcTo(x, y + h, x, y, r);
  c.arcTo(x, y, x + w, y, r);
  c.closePath();
}

function loadSvg(svg: string): Promise<HTMLImageElement> {
  return new Promise((res, rej) => {
    const img = new Image();
    const url = URL.createObjectURL(new Blob([svg], { type: 'image/svg+xml' }));
    img.onload = () => { URL.revokeObjectURL(url); res(img); };
    img.onerror = () => { URL.revokeObjectURL(url); rej(new Error('svg load')); };
    img.src = url;
  });
}
