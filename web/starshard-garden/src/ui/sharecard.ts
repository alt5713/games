/** Renders a shareable result card (PNG) on an offscreen canvas. */
import { t } from '../core/i18n';
import { drawFlower, drawGem, hexPath } from './draw';
import { drawMomo } from './momo';
import { GEM } from './theme';

export interface CardData {
  score: number;
  best: number;
  newBest: boolean;
  modeLabel: string;
  dateLabel: string;
  lines: number;
  cross: number;
  /** [codex id, count] pairs. */
  codex: [string, number][];
  codexName: (id: string) => string;
  supporter: boolean;
}

export const CARD_W = 720;
export const CARD_H = 960;

export function renderCard(d: CardData): HTMLCanvasElement {
  const cv = document.createElement('canvas');
  cv.width = CARD_W;
  cv.height = CARD_H;
  const ctx = cv.getContext('2d')!;
  const g = ctx.createLinearGradient(0, 0, 0, CARD_H);
  g.addColorStop(0, '#0d0b2b');
  g.addColorStop(1, '#3a2a78');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, CARD_W, CARD_H);
  // stars (deterministic so cards look the same)
  let seed = d.score * 9301 + 49297;
  const rnd = () => ((seed = (seed * 9301 + 49297) % 233280) / 233280);
  ctx.fillStyle = '#fffbe6';
  for (let i = 0; i < 90; i++) {
    ctx.globalAlpha = 0.3 + rnd() * 0.7;
    ctx.beginPath();
    ctx.arc(rnd() * CARD_W, rnd() * CARD_H * 0.7, 0.6 + rnd() * 1.8, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.globalAlpha = 1;
  // decorative hex garden
  ctx.fillStyle = 'rgba(255,255,255,0.05)';
  hexPath(ctx, CARD_W / 2, 470, 300, true);
  ctx.fill();
  for (let i = 0; i < 7; i++) {
    const a = (Math.PI / 3) * i;
    const x = CARD_W / 2 + (i === 6 ? 0 : Math.cos(a) * 250);
    const y = 690 + (i === 6 ? 0 : Math.sin(a) * 60);
    drawGem(ctx, (i % 5) + 1, x, y, 26, false, 1);
  }
  drawFlower(ctx, 130, 240, 34, GEM[1], 0.3);
  drawFlower(ctx, 600, 300, 26, GEM[5], 1.1);
  drawFlower(ctx, 580, 120, 18, GEM[3], 0.6);

  ctx.textAlign = 'center';
  ctx.textBaseline = 'alphabetic';
  ctx.fillStyle = '#ffd98a';
  ctx.font = '700 26px system-ui, sans-serif';
  ctx.fillText(`StarRoad · ${t('title')}`, CARD_W / 2, 80);
  ctx.fillStyle = '#e8e2ff';
  ctx.font = '600 24px system-ui, sans-serif';
  ctx.fillText(`${d.modeLabel}  ${d.dateLabel}`, CARD_W / 2, 122);
  ctx.fillStyle = '#ffe3a3';
  ctx.font = '900 150px system-ui, sans-serif';
  ctx.fillText(String(d.score), CARD_W / 2, 300);
  ctx.fillStyle = '#e8e2ff';
  ctx.font = '700 28px system-ui, sans-serif';
  ctx.fillText(d.newBest ? `★ ${t('newBest')}` : `${t('resultBest')} ${d.best}`, CARD_W / 2, 350);
  ctx.font = '600 26px system-ui, sans-serif';
  ctx.fillText(`${t('resultLines')} ${d.lines}   ·   ${t('resultCross')} ${d.cross}`, CARD_W / 2, 420);
  const names = d.codex.slice(0, 6).map(([id, n]) => `${d.codexName(id)} ×${n}`);
  ctx.font = '600 24px system-ui, sans-serif';
  ctx.fillStyle = '#ffd1e3';
  if (names.length) {
    ctx.fillText(`${t('resultConst')}`, CARD_W / 2, 480);
    for (let i = 0; i < names.length; i += 2) ctx.fillText(names.slice(i, i + 2).join('   '), CARD_W / 2, 520 + (i / 2) * 36);
  } else {
    ctx.fillText(t('noConst'), CARD_W / 2, 500);
  }
  drawMomo(ctx, 140, 830, 150, d.newBest ? 'wow' : 'happy', 0);
  if (d.supporter) {
    ctx.fillStyle = '#ffd98a';
    ctx.beginPath();
    ctx.roundRect(CARD_W - 230, 820, 190, 48, 24);
    ctx.fill();
    ctx.fillStyle = '#3b2a10';
    ctx.font = '800 24px system-ui, sans-serif';
    ctx.fillText(`♥ ${t('supporterBadge')}`, CARD_W - 135, 853);
  }
  ctx.fillStyle = 'rgba(232,226,255,0.7)';
  ctx.font = '500 20px system-ui, sans-serif';
  ctx.fillText('StarRoad', CARD_W / 2, CARD_H - 30);
  return cv;
}

/** Shares the card via the Web Share API when files are supported; otherwise downloads it. */
export async function shareCard(cv: HTMLCanvasElement, fileName: string): Promise<'shared' | 'downloaded' | 'failed'> {
  const blob = await new Promise<Blob | null>((res) => cv.toBlob(res, 'image/png'));
  if (!blob) return 'failed';
  const file = new File([blob], fileName, { type: 'image/png' });
  const nav = navigator as Navigator & { canShare?: (d: ShareData) => boolean };
  try {
    if (nav.share && nav.canShare?.({ files: [file] })) {
      await nav.share({ files: [file], title: t('shareTitle') });
      return 'shared';
    }
  } catch {
    /* user cancelled or share failed: fall back to download */
  }
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = fileName;
  document.body.append(a);
  a.click();
  a.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 2000);
  return 'downloaded';
}
