// 모든 그림은 단순 SVG 도형으로 만든 오리지널 플레이스홀더(파스텔 수채화 느낌).
import type { ItemDef, LayerId, PlantDef, SaveState, SeasonId, WeatherId } from '../core/types';
import { PLANT_BY_ID } from '../data/plants';
import { ITEM_BY_ID } from '../data/items';
import { NEIGHBOR_BY_ID } from '../data/neighbors';
import { GRID_COLS, GRID_ROWS, LAYER_IDS, LAYER_BY_ID } from '../data/layers';
import { SEASON_TINT } from '../core/season';
import { growthStage, effectiveNow, formatDuration, remainingMs } from '../core/time';

export const VB_W = 300;
export const VB_H = 640;
/** 층별 세로 범위(병 몸통 안). 아래(흙) → 위(하늘) */
export const LAYER_BOX: Record<LayerId, { y0: number; y1: number }> = {
  sky: { y0: 160, y1: 305 },
  moss: { y0: 305, y1: 450 },
  soil: { y0: 450, y1: 595 },
};
const GX0 = 34;
const GX1 = 266;
export const CELL_W = (GX1 - GX0) / GRID_COLS;

export function cellCenter(layer: LayerId, idx: number): { x: number; y: number; w: number; h: number } {
  const b = LAYER_BOX[layer];
  const top = b.y0 + 22;
  const h = (b.y1 - 6 - top) / GRID_ROWS;
  const col = idx % GRID_COLS;
  const row = Math.floor(idx / GRID_COLS);
  return { x: GX0 + CELL_W * col + CELL_W / 2, y: top + h * row + h, w: CELL_W, h };
}

export function defs(season: SeasonId, shape = 'classic'): string {
  const t = SEASON_TINT[season];
  return `<defs>
  <filter id="wc" x="-15%" y="-15%" width="130%" height="130%"><feTurbulence type="fractalNoise" baseFrequency="0.035" numOctaves="2" seed="7" result="n"/><feDisplacementMap in="SourceGraphic" in2="n" scale="3.2" xChannelSelector="R" yChannelSelector="G" result="d"/><feGaussianBlur in="d" stdDeviation="0.35"/></filter>
  <filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
  <filter id="glow" x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="4"/></filter>
  <linearGradient id="glass" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="${t.glass}" stop-opacity=".75"/><stop offset=".5" stop-color="#ffffff" stop-opacity=".25"/><stop offset="1" stop-color="${t.glass2}" stop-opacity=".7"/></linearGradient>
  <linearGradient id="soilG" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#d9b48f"/><stop offset="1" stop-color="#b98e6a"/></linearGradient>
  <linearGradient id="mossG" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#c8e6b4"/><stop offset="1" stop-color="#97c487"/></linearGradient>
  <linearGradient id="skyG" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fdf6ff"/><stop offset="1" stop-color="#e3f1fb"/></linearGradient>
  <radialGradient id="drop" cx=".35" cy=".35" r=".8"><stop offset="0" stop-color="#ffffff" stop-opacity=".95"/><stop offset=".45" stop-color="#bfe6fa" stop-opacity=".85"/><stop offset="1" stop-color="#7fbfe6" stop-opacity=".75"/></radialGradient>
  <radialGradient id="warm" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#fff6b0" stop-opacity=".95"/><stop offset="1" stop-color="#fff6b0" stop-opacity="0"/></radialGradient>
  <linearGradient id="cork" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#d9b089"/><stop offset="1" stop-color="#b48760"/></linearGradient>
  <linearGradient id="prismG" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffd6e6"/><stop offset=".35" stop-color="#fff3b8"/><stop offset=".65" stop-color="#cdf3dc"/><stop offset="1" stop-color="#d6dcff"/></linearGradient>
  <clipPath id="bodyClip"><path d="${bottlePath(shape)}"/></clipPath>
</defs>`;
}

export function bottlePath(shape: string): string {
  if (shape === 'gourd') {
    return 'M104,52 L104,96 C104,128 24,128 24,175 C24,240 44,280 40,305 C36,330 20,350 20,400 L20,560 Q20,598 60,598 L240,598 Q280,598 280,560 L280,400 C280,350 264,330 260,305 C256,280 276,240 276,175 C276,128 196,128 196,96 L196,52 Z';
  }
  if (shape === 'lamp') {
    return 'M104,52 L104,96 C104,130 24,140 24,200 L24,560 Q24,598 64,598 L236,598 Q276,598 276,560 L276,200 C276,140 196,130 196,96 L196,52 Z';
  }
  return 'M104,52 L104,96 C104,128 20,128 20,180 L20,560 Q20,598 60,598 L240,598 Q280,598 280,560 L280,180 C280,128 196,128 196,96 L196,52 Z';
}

const r = (n: number) => Math.round(n * 10) / 10;

// ───────── 식물 ─────────
export function plantArt(def: PlantDef, stage: 0 | 1 | 2 | 3, x: number, y: number, s = 1): string {
  const c = def.color, c2 = def.color2;
  let g = '';
  if (stage === 0) {
    g = `<ellipse cx="0" cy="-2" rx="9" ry="4" fill="#a57c58" opacity=".8"/><ellipse cx="0" cy="-4" rx="3" ry="2" fill="#e9d29a"/>`;
  } else if (stage === 1) {
    g = `<path d="M0,0 C0,-6 0,-9 0,-11" stroke="#7fbf6a" stroke-width="1.6" fill="none"/><ellipse cx="-4" cy="-12" rx="4.5" ry="2.6" fill="#9fd59a" transform="rotate(-25 -4 -12)"/><ellipse cx="4" cy="-12" rx="4.5" ry="2.6" fill="#8cc98a" transform="rotate(25 4 -12)"/>`;
  } else {
    const ripe = stage === 3;
    const k = ripe ? 1 : 0.72;
    switch (def.kind) {
      case 'sprig':
        g = `<path d="M0,0 L0,-${r(20 * k)}" stroke="${c2}" stroke-width="1.8"/>` +
          [-1, 0, 1].map((i) => `<circle cx="${r(i * 6 * k)}" cy="${r(-20 * k - (i === 0 ? 5 : 1))}" r="${r(5.5 * k)}" fill="${c}"/>`).join('') +
          `<ellipse cx="-6" cy="-8" rx="5" ry="2.5" fill="${c2}" transform="rotate(-30 -6 -8)"/>`;
        break;
      case 'flower':
        g = `<path d="M0,0 C1,-10 -1,-18 0,-${r(26 * k)}" stroke="#7fbf6a" stroke-width="1.8" fill="none"/><ellipse cx="-5" cy="-10" rx="5" ry="2.4" fill="#9fd59a" transform="rotate(-30 -5 -10)"/><ellipse cx="5" cy="-14" rx="5" ry="2.4" fill="#8cc98a" transform="rotate(30 5 -14)"/>`;
        g += ripe
          ? [0, 72, 144, 216, 288].map((a) => `<ellipse cx="0" cy="-7" rx="4.2" ry="6.5" fill="${c}" transform="translate(0 -26) rotate(${a})"/>`).join('') + `<circle cx="0" cy="-26" r="3.6" fill="${c2}"/>`
          : `<ellipse cx="0" cy="-${r(26 * k + 2)}" rx="3.5" ry="5" fill="${c}"/>`;
        break;
      case 'bush':
        g = `<ellipse cx="0" cy="-${r(11 * k)}" rx="${r(15 * k)}" ry="${r(11 * k)}" fill="${c2}"/><ellipse cx="-5" cy="-${r(15 * k)}" rx="${r(8 * k)}" ry="${r(6 * k)}" fill="#a6d79a" opacity=".8"/>` +
          (ripe ? [[-8, -9], [3, -15], [8, -7], [-2, -5], [-6, -17]].map(([bx, by]) => `<circle cx="${bx}" cy="${by}" r="2.8" fill="${c}"/><circle cx="${bx - 0.8}" cy="${by - 0.8}" r=".8" fill="#fff" opacity=".8"/>`).join('') : '');
        break;
      case 'mushroom':
        g = `<path d="M-3,0 L-2.5,-${r(12 * k)} L2.5,-${r(12 * k)} L3,0 Z" fill="${c2}"/><path d="M-${r(13 * k)},-${r(11 * k)} Q0,-${r(30 * k)} ${r(13 * k)},-${r(11 * k)} Z" fill="${c}"/>` +
          (ripe ? `<circle cx="-5" cy="-17" r="1.8" fill="#fff" opacity=".8"/><circle cx="4" cy="-20" r="1.4" fill="#fff" opacity=".8"/>` : '');
        break;
      case 'tuft':
        g = [[-8, -5, 7], [0, -9, 9], [8, -5, 7]].map(([bx, by, br]) => `<circle cx="${r(bx * k)}" cy="${r(by * k)}" r="${r(br * k)}" fill="${c}"/>`).join('') +
          `<circle cx="-2" cy="-${r(12 * k)}" r="${r(3 * k)}" fill="#b6dca4"/>` + (ripe ? `<circle cx="5" cy="-13" r="1.8" fill="#eaf7d8"/>` : '');
        break;
      case 'vine':
        g = `<path d="M0,0 C-10,-8 10,-14 0,-22 C-8,-28 6,-32 0,-${r(38 * k)}" stroke="${c2}" stroke-width="1.8" fill="none"/><ellipse cx="-6" cy="-10" rx="4" ry="2.2" fill="${c2}"/><ellipse cx="6" cy="-20" rx="4" ry="2.2" fill="${c2}"/>` +
          (ripe ? [[-5, -24], [5, -31], [-1, -38]].map(([sx, sy]) => star(sx, sy, 4.2, c)).join('') : '');
        break;
      case 'bulb':
        g = `<ellipse cx="0" cy="-3" rx="${r(10 * k)}" ry="${r(7 * k)}" fill="${ripe ? c : '#efe6da'}"/>` +
          `<path d="M0,-8 C-6,-16 -10,-20 -9,-26 M0,-8 C0,-18 1,-22 0,-28 M0,-8 C6,-16 10,-20 9,-25" stroke="${c2}" stroke-width="2.6" stroke-linecap="round" fill="none"/>`;
        break;
      case 'tree':
        g = `<path d="M-2.5,0 L-2,-${r(16 * k)} L2,-${r(16 * k)} L2.5,0 Z" fill="#a8825e"/><circle cx="0" cy="-${r(24 * k)}" r="${r(12 * k)}" fill="${c2}"/><circle cx="-6" cy="-${r(27 * k)}" r="${r(6 * k)}" fill="#ffffff" opacity=".18"/>` +
          (ripe ? [[-6, -22], [5, -27], [3, -18], [-1, -31]].map(([bx, by]) => `<circle cx="${bx}" cy="${by}" r="2.3" fill="${c}"/>`).join('') : '');
        break;
    }
    if (ripe) g += `<g class="ripe-spark">${star(10, -30, 3.2, '#fff6b0')}</g>`;
  }
  return `<g transform="translate(${r(x)} ${r(y)}) scale(${s})">${g}</g>`;
}

export function star(x: number, y: number, rad: number, fill: string): string {
  const pts: string[] = [];
  for (let i = 0; i < 10; i++) {
    const a = (Math.PI / 5) * i - Math.PI / 2;
    const rr = i % 2 === 0 ? rad : rad * 0.45;
    pts.push(`${r(x + Math.cos(a) * rr)},${r(y + Math.sin(a) * rr)}`);
  }
  return `<polygon points="${pts.join(' ')}" fill="${fill}" stroke="#f2c94c" stroke-width=".4"/>`;
}

// ───────── 가구·장식 ─────────
export function itemArt(def: ItemDef, rot: number, x: number, y: number, s = 1): string {
  const c = def.color, c2 = def.color2;
  let g = '';
  switch (def.shape) {
    case 'stool': g = `<rect x="-8" y="-8" width="3" height="8" rx="1" fill="${c2}"/><rect x="5" y="-8" width="3" height="8" rx="1" fill="${c2}"/><ellipse cx="0" cy="-10" rx="11" ry="4.5" fill="${c}"/>`; break;
    case 'chair': g = `<rect x="-9" y="-8" width="2.6" height="8" fill="${c2}"/><rect x="6.4" y="-8" width="2.6" height="8" fill="${c2}"/><rect x="-10" y="-11" width="20" height="4" rx="2" fill="${c}"/><path d="M-9,-11 Q-11,-26 0,-27 Q11,-26 9,-11 Z" fill="${c}" opacity=".9"/><path d="M0,-26 L0,-12" stroke="${c2}" stroke-width="1"/>`; break;
    case 'bench': g = `<rect x="-15" y="-7" width="3" height="7" fill="${c2}"/><rect x="12" y="-7" width="3" height="7" fill="${c2}"/><rect x="-17" y="-10" width="34" height="4" rx="2" fill="${c}"/><rect x="-16" y="-18" width="32" height="3" rx="1.5" fill="${c}"/>`; break;
    case 'sofa': g = `<rect x="-16" y="-14" width="32" height="12" rx="6" fill="${c}"/><rect x="-18" y="-10" width="7" height="10" rx="3.5" fill="${c2}"/><rect x="11" y="-10" width="7" height="10" rx="3.5" fill="${c2}"/><circle cx="-5" cy="-11" r="1.5" fill="#d6edc6"/><circle cx="6" cy="-9" r="1.2" fill="#d6edc6"/>`; break;
    case 'bed': g = `<rect x="-17" y="-9" width="34" height="9" rx="3" fill="${c2}"/><rect x="-16" y="-14" width="32" height="7" rx="3.5" fill="${c}"/><ellipse cx="-10" cy="-14" rx="6" ry="3.5" fill="#fff"/>`; break;
    case 'table': g = `<rect x="-2" y="-12" width="4" height="12" fill="${c2}"/><ellipse cx="0" cy="0" rx="8" ry="2" fill="${c2}" opacity=".6"/><ellipse cx="0" cy="-13" rx="14" ry="4.5" fill="${c}"/>`; break;
    case 'cushion': g = `<ellipse cx="0" cy="-5" rx="13" ry="5.5" fill="${c}"/><ellipse cx="0" cy="-7" rx="8" ry="2.5" fill="${c2}" opacity=".7"/>`; break;
    case 'shelf': g = `<rect x="-11" y="-28" width="22" height="28" rx="2" fill="${c}"/><rect x="-9" y="-25" width="18" height="10" fill="#fbf3e6"/><rect x="-9" y="-13" width="18" height="10" fill="#fbf3e6"/><rect x="-8" y="-24" width="3" height="9" fill="#f6b8c8"/><rect x="-4.5" y="-23" width="3" height="8" fill="#a9d8f0"/><rect x="-1" y="-24" width="3" height="9" fill="${c2}"/><rect x="-7" y="-12" width="3" height="9" fill="#9fd59a"/>`; break;
    case 'swing': g = `<path d="M-14,-34 Q0,-38 14,-34" stroke="${c2}" stroke-width="2.4" fill="none"/><path d="M-10,-34 L-8,-8 M10,-34 L8,-8" stroke="${c}" stroke-width="1.4"/><rect x="-11" y="-9" width="22" height="3.5" rx="1.7" fill="${c2}"/><ellipse cx="-9" cy="-24" rx="3" ry="1.6" fill="${c}"/><ellipse cx="9" cy="-18" rx="3" ry="1.6" fill="${c}"/>`; break;
    case 'path': g = `<ellipse cx="0" cy="-2" rx="18" ry="4.5" fill="${c2}" opacity=".55"/>` + [-11, -3, 5, 12].map((px, i) => `<ellipse cx="${px}" cy="${-2 - (i % 2)}" rx="4.6" ry="2.6" fill="${c}"/>`).join(''); break;
    case 'step': g = `<ellipse cx="-6" cy="-3" rx="8" ry="3.6" fill="${c}"/><ellipse cx="8" cy="-4" rx="6" ry="3" fill="${c}"/><path d="M-12,-4 q2,-3 4,0 M3,-5 q2,-2 4,0" stroke="${c2}" stroke-width="1.6" fill="none"/>`; break;
    case 'bridge': g = `<path d="M-18,0 Q0,-18 18,0" stroke="${c}" stroke-width="5" fill="none"/><path d="M-16,-6 Q0,-24 16,-6" stroke="${c2}" stroke-width="1.4" fill="none"/>` + [-10, -3, 4, 11].map((px) => `<path d="M${px},${-5 - (12 - Math.abs(px))} l0,7" stroke="${c2}" stroke-width="1.2"/>`).join(''); break;
    case 'stairs': g = [0, 1, 2].map((i) => `<rect x="${-15 + i * 7}" y="${-6 - i * 6}" width="${30 - i * 7}" height="6" rx="1.5" fill="${c}"/><rect x="${-15 + i * 7}" y="${-6 - i * 6}" width="${30 - i * 7}" height="1.8" rx=".9" fill="${c2}"/>`).join(''); break;
    case 'arch': g = `<path d="M-14,0 L-14,-18 Q0,-38 14,-18 L14,0" stroke="${c}" stroke-width="3.6" fill="none"/>` + [[-14, -16], [-8, -29], [3, -31], [12, -22]].map(([fx, fy]) => `<circle cx="${fx}" cy="${fy}" r="2.4" fill="${c2}"/>`).join(''); break;
    case 'lamp': g = `<circle cx="0" cy="-18" r="12" fill="url(#warm)" class="glowy"/><rect x="-1.2" y="-14" width="2.4" height="14" fill="#b9b4ad"/><ellipse cx="0" cy="0" rx="6" ry="1.8" fill="#b9b4ad"/><path d="M-8,-14 Q0,-28 8,-14 Z" fill="${c}"/><circle cx="0" cy="-13" r="2.6" fill="${c2}"/>`; break;
    case 'jar': g = `<circle cx="0" cy="-10" r="12" fill="url(#warm)" class="glowy"/><rect x="-7" y="-19" width="14" height="19" rx="5" fill="${c}" opacity=".8" stroke="#bcd8e8" stroke-width=".8"/><rect x="-5" y="-22" width="10" height="3.5" rx="1" fill="#c39a6b"/><circle cx="-2" cy="-9" r="1.6" fill="${c2}"/><circle cx="2.5" cy="-13" r="1.3" fill="${c2}"/><circle cx="1" cy="-5" r="1.1" fill="${c2}"/>`; break;
    case 'lantern': g = `<circle cx="0" cy="-16" r="13" fill="url(#warm)" class="glowy"/><path d="M0,-30 L0,-26" stroke="#9a7448" stroke-width="1.2"/><ellipse cx="0" cy="-17" rx="8" ry="10" fill="${c}"/><path d="M-8,-17 h16 M-7,-12 h14 M-7,-22 h14" stroke="${c2}" stroke-width=".8"/><rect x="-4" y="-27" width="8" height="2" fill="#9a7448"/><rect x="-4" y="-8" width="8" height="2" fill="#9a7448"/>`; break;
    case 'candle': g = `<circle cx="0" cy="-15" r="9" fill="url(#warm)" class="glowy"/><rect x="-4" y="-11" width="8" height="11" rx="2" fill="${c}"/><path d="M0,-12 Q-3,-16 0,-20 Q3,-16 0,-12 Z" fill="#ffcf6a"/>` + [0, 72, 144, 216, 288].map((a) => `<ellipse cx="0" cy="-4" rx="2" ry="3.5" fill="${c2}" transform="translate(0 -1) rotate(${a})" opacity=".85"/>`).join(''); break;
    case 'string': g = `<path d="M-17,-26 Q0,-14 17,-26" stroke="${c2}" stroke-width="1" fill="none"/>` + [-12, -6, 0, 6, 12].map((px) => `<circle cx="${px}" cy="${-22 + Math.abs(px) * -0.25 + 4}" r="4.5" fill="url(#warm)" class="glowy"/>${star(px, -21 + Math.abs(px) * -0.25 + 4, 2.4, c)}`).join('') + `<path d="M-17,-26 L-17,0 M17,-26 L17,0" stroke="${c2}" stroke-width="1.6"/>`; break;
    case 'crystal': g = `<circle cx="0" cy="-14" r="13" fill="url(#warm)" opacity=".6" class="glowy"/><polygon points="0,-28 7,-14 3,0 -3,0 -7,-14" fill="url(#prismG)" stroke="#fff" stroke-width=".8"/><path d="M0,-28 L0,0" stroke="#fff" stroke-width=".6" opacity=".7"/>`; break;
    case 'pond': g = `<ellipse cx="0" cy="-3" rx="17" ry="5.5" fill="${c2}"/><ellipse cx="0" cy="-3.5" rx="14" ry="4" fill="${c}"/><ellipse cx="-5" cy="-4.5" rx="4" ry="1" fill="#fff" opacity=".7"/>` + [-16, -9, 13].map((px) => `<ellipse cx="${px}" cy="-2" rx="3" ry="2" fill="#c9c3ba"/>`).join(''); break;
    case 'fountain': g = `<ellipse cx="0" cy="-3" rx="14" ry="4" fill="${c2}"/><rect x="-2" y="-16" width="4" height="13" fill="${c2}"/><ellipse cx="0" cy="-16" rx="6" ry="2" fill="${c2}"/><path d="M0,-17 Q-6,-28 -10,-12 M0,-17 Q6,-28 10,-12" stroke="${c}" stroke-width="1.8" fill="none"/><circle cx="0" cy="-22" r="2.4" fill="url(#drop)"/>`; break;
    case 'pot': g = `<path d="M-8,-12 L8,-12 L6,0 L-6,0 Z" fill="${c}"/><rect x="-9" y="-14" width="18" height="3" rx="1.2" fill="${c}"/><path d="M0,-14 Q-6,-22 -8,-26 M0,-14 Q0,-24 1,-28 M0,-14 Q6,-22 7,-25" stroke="#7fbf6a" stroke-width="2" fill="none"/><circle cx="-8" cy="-26" r="2.4" fill="${c2}"/><circle cx="7" cy="-25" r="2.2" fill="${c2}"/>`; break;
    case 'sign': g = `<rect x="-1.4" y="-22" width="2.8" height="22" fill="${c}"/><rect x="-11" y="-24" width="22" height="10" rx="2" fill="${c}"/><rect x="-9" y="-22" width="18" height="6" rx="1" fill="${c2}"/><path d="M-6,-19 h12" stroke="#c39a6b" stroke-width=".8"/>`; break;
    case 'chime': g = `<path d="M-10,-30 L10,-30" stroke="${c2}" stroke-width="2"/>` + [-7, -2, 3, 8].map((px, i) => `<path d="M${px},-30 L${px},${-22 + i * 2}" stroke="#ccc" stroke-width=".6"/><rect x="${px - 1.5}" y="${-22 + i * 2}" width="3" height="${9 - i}" rx="1.2" fill="${c}" stroke="#a9c8dc" stroke-width=".5"/>`).join(''); break;
    case 'pile': g = [[-8, -3, 6], [5, -3, 6.5], [-2, -9, 5.5], [9, -9, 3.6]].map(([px, py, pr]) => `<ellipse cx="${px}" cy="${py}" rx="${pr}" ry="${pr * 0.7}" fill="${c}" stroke="#fff" stroke-width=".7"/>`).join('') + star(-2, -15, 3, '#fff6b0'); break;
    case 'rug': g = `<ellipse cx="0" cy="-2" rx="18" ry="4.8" fill="${c}"/><ellipse cx="0" cy="-2" rx="12" ry="3" fill="${c2}"/><ellipse cx="0" cy="-2" rx="6" ry="1.5" fill="${c}"/>`; break;
    case 'fence': g = [-14, -7, 0, 7, 14].map((px) => `<path d="M${px - 2},0 L${px - 2},-14 L${px},-17 L${px + 2},-14 L${px + 2},0 Z" fill="${c}"/>`).join('') + `<rect x="-17" y="-11" width="34" height="2.4" fill="${c2}"/><rect x="-17" y="-5" width="34" height="2.4" fill="${c2}"/>`; break;
    case 'cloud': g = `<g filter="url(#soft)" opacity=".5"><ellipse cx="0" cy="-8" rx="16" ry="7" fill="${c2}"/></g><circle cx="-8" cy="-8" r="6" fill="${c}"/><circle cx="0" cy="-12" r="8" fill="${c}"/><circle cx="8" cy="-8" r="6" fill="${c}"/><rect x="-14" y="-8" width="28" height="7" rx="3.5" fill="${c}"/>`; break;
    case 'prism': g = `<polygon points="0,-26 12,0 -12,0" fill="url(#prismG)" stroke="#fff" stroke-width="1"/><path d="M12,-4 L20,-8 M12,-2 L21,-3 M12,0 L20,2" stroke="#f6b8c8" stroke-width="1.2"/><path d="M12,-2 L21,-3" stroke="#a9d8f0" stroke-width="1"/>`; break;
    case 'basket': g = `<path d="M-11,-10 L11,-10 L8,0 L-8,0 Z" fill="${c}"/><path d="M-10,-6 h20 M-9,-3 h18" stroke="#9a7448" stroke-width=".8"/><path d="M-9,-10 Q0,-24 9,-10" stroke="${c}" stroke-width="1.8" fill="none"/>` + [[-5, -11], [0, -12], [5, -11], [-2, -14], [3, -14]].map(([bx, by]) => `<circle cx="${bx}" cy="${by}" r="2.4" fill="${c2}"/>`).join(''); break;
  }
  const tf = rotTransform(rot);
  return `<g transform="translate(${r(x)} ${r(y)}) scale(${s})"><g transform="${tf}"><g filter="url(#wc)">${g}</g></g></g>`;
}

/** 회전(두 번 탭): 앞 → 좌우 반전 → 비스듬히 → 반전+비스듬히 */
export function rotTransform(rot: number): string {
  switch (rot % 4) {
    case 1: return 'scale(-1 1)';
    case 2: return 'skewX(-14) scale(.92 1)';
    case 3: return 'scale(-1 1) skewX(-14) scale(.92 1)';
    default: return '';
  }
}

// ───────── 이웃(병톨이) ─────────
function eyes(x1: number, x2: number, y: number, rr = 2.2): string {
  return [x1, x2].map((ex) => `<circle cx="${ex}" cy="${y}" r="${rr}" fill="#3f4660"/><circle cx="${ex - rr * 0.35}" cy="${y - rr * 0.4}" r="${rr * 0.42}" fill="#fff"/><circle cx="${ex + rr * 0.35}" cy="${y + rr * 0.3}" r="${rr * 0.2}" fill="#fff"/>`).join('');
}
function cheeks(x1: number, x2: number, y: number): string {
  return `<ellipse cx="${x1}" cy="${y}" rx="2.4" ry="1.4" fill="#f6a8b8" opacity=".6"/><ellipse cx="${x2}" cy="${y}" rx="2.4" ry="1.4" fill="#f6a8b8" opacity=".6"/>`;
}
const smile = (y: number) => `<path d="M-2.4,${y} Q0,${y + 2.2} 2.4,${y}" stroke="#3f4660" stroke-width="1" fill="none" stroke-linecap="round"/>`;

export function neighborArt(id: string, x: number, y: number, s = 1, extraClass = ''): string {
  let g = '';
  switch (id) {
    case 'bangul': // 물방울 아이 + 잎 모자
      g = `<path d="M0,-30 C8,-20 13,-14 13,-9 C13,-2 7,2 0,2 C-7,2 -13,-2 -13,-9 C-13,-14 -8,-20 0,-30 Z" fill="url(#drop)" stroke="#8cc8ea" stroke-width=".8"/>` +
        `<ellipse cx="-5" cy="-14" rx="2.4" ry="4" fill="#fff" opacity=".7"/><path d="M0,-30 C-6,-34 -10,-32 -12,-28 C-7,-27 -3,-28 0,-30 Z" fill="#8fd18a"/><path d="M0,-30 l1,-4" stroke="#6fae6b" stroke-width="1.2"/>` +
        eyes(-4.2, 4.2, -9, 2.3) + cheeks(-7.5, 7.5, -5.5) + smile(-5);
      break;
    case 'jagal': // 조약돌 할배: 이끼 눈썹·이끼 모자
      g = `<ellipse cx="0" cy="-10" rx="16" ry="11" fill="#b9b4ad"/><ellipse cx="-5" cy="-15" rx="6" ry="3" fill="#d6d2cc" opacity=".8"/>` +
        `<path d="M-9,-21 Q0,-29 9,-21 Q0,-24 -9,-21 Z" fill="#86b97a"/><circle cx="-3" cy="-24" r="1.4" fill="#a6d79a"/>` +
        `<path d="M-9,-13 q3,-3 6,0 M3,-13 q3,-3 6,0" stroke="#6a9d62" stroke-width="2.2" fill="none" stroke-linecap="round"/>` +
        `<path d="M-7.5,-9.5 h3 M4.5,-9.5 h3" stroke="#3f4660" stroke-width="1.3" stroke-linecap="round"/>` + cheeks(-10, 10, -6) + smile(-6);
      break;
    case 'kkomul': // 무 뿌리 생물
      g = `<path d="M-4,-1 q-2,4 -5,5 M0,0 q0,4 1,6 M4,-1 q2,4 5,4" stroke="#e9dccb" stroke-width="1.4" fill="none" stroke-linecap="round" class="wiggle"/>` +
        `<path d="M0,-24 C10,-24 11,-12 9,-6 C7,-1 3,1 0,1 C-3,1 -7,-1 -9,-6 C-11,-12 -10,-24 0,-24 Z" fill="#fbf8f2" stroke="#e5ddd0" stroke-width=".8"/>` +
        `<path d="M0,-24 C-4,-32 -9,-32 -10,-29 C-6,-27 -3,-26 0,-24 Z M0,-24 C1,-33 5,-35 8,-33 C5,-30 3,-27 0,-24 Z M0,-24 C0,-31 0,-34 1,-36" fill="#b8e08e" stroke="#8cc68a" stroke-width=".8"/>` +
        eyes(-3.5, 3.5, -12, 1.9) + cheeks(-6.5, 6.5, -8.5) + `<path d="M-1.5,-8 Q0,-7 1.5,-8" stroke="#3f4660" stroke-width=".9" fill="none"/>`;
      break;
    case 'posil': // 안개 구름 생물
      g = `<g class="float"><g filter="url(#soft)" opacity=".55"><ellipse cx="0" cy="-12" rx="17" ry="10" fill="#eef4fb"/></g>` +
        `<circle cx="-8" cy="-10" r="7" fill="#fff"/><circle cx="0" cy="-16" r="9" fill="#fff"/><circle cx="8" cy="-10" r="7" fill="#fff"/><rect x="-14" y="-12" width="28" height="9" rx="4.5" fill="#fff"/>` +
        eyes(-4, 4, -11, 1.9) + cheeks(-7.5, 7.5, -7.5) + smile(-7.5) + `</g>`;
      break;
    case 'ttokttak': // 씨앗 시계
      g = `<path d="M0,-30 C9,-22 11,-10 9,-4 C7,1 -7,1 -9,-4 C-11,-10 -9,-22 0,-30 Z" fill="#e9d6a6" stroke="#b49a68" stroke-width=".8"/>` +
        `<path d="M0,-30 C3,-20 4,-10 3,0 M0,-30 C-3,-20 -4,-10 -3,0" stroke="#8a7350" stroke-width="1.1" fill="none" opacity=".7"/>` +
        `<circle cx="0" cy="-12" r="5.5" fill="#fffbef" stroke="#b49a68" stroke-width=".6"/><path d="M0,-12 L0,-16 M0,-12 L3,-11" stroke="#6b5a3e" stroke-width="1" stroke-linecap="round"/>` +
        eyes(-4.5, 4.5, -20, 1.7) + cheeks(-7, 7, -17);
      break;
    case 'banjjak': // 색유리 조각 결정 생물
      g = `<g class="glint"><polygon points="0,-32 11,-18 8,0 -8,0 -11,-18" fill="url(#prismG)" stroke="#fff" stroke-width="1.2"/>` +
        `<path d="M0,-32 L-3,-14 L0,0 M-11,-18 L-3,-14 L11,-18" stroke="#fff" stroke-width=".7" fill="none" opacity=".8"/>` +
        eyes(-4, 4, -13, 2) + cheeks(-7, 7, -9) + smile(-8.5) + star(10, -30, 2.6, '#fff') + `</g>`;
      break;
    case 'solsol': // 솔방울 비늘 옷
      g = `<ellipse cx="0" cy="-12" rx="12" ry="14" fill="#b98a5e"/>` +
        [-20, -14, -8, -2].map((yy, i) => [-1, 1].map((d) => `<path d="M${d * (i % 2 ? 2 : 6)},${yy} q${d * 4},3 ${d * 8},0" stroke="#8e6540" stroke-width="1.2" fill="none"/>`).join('')).join('') +
        `<ellipse cx="0" cy="-15" rx="7.5" ry="6" fill="#f2dcc0"/>` + eyes(-3, 3, -16, 1.8) + cheeks(-5.5, 5.5, -12.5) + smile(-12.5) +
        `<path d="M0,-26 l-1,-4 M0,-26 l2,-3" stroke="#6fae86" stroke-width="1.4" stroke-linecap="round"/>`;
      break;
    case 'bandikong': // 반딧불 콩 꼬투리
      g = `<circle cx="13" cy="-6" r="7" fill="url(#warm)" class="glowy"/><path d="M-12,-10 C-12,-20 4,-22 10,-14 C14,-9 13,-2 8,-1 C2,0 -12,2 -12,-10 Z" fill="#a8d878" stroke="#7fb05a" stroke-width=".9"/>` +
        `<circle cx="13" cy="-5" r="2.8" fill="#fff19a"/><path d="M-9,-19 q2,-5 6,-5" stroke="#7fb05a" stroke-width="1.4" fill="none"/>` +
        eyes(-5, 2, -12, 1.9) + cheeks(-8, 5, -8.5) + `<path d="M-3,-8.5 Q-1.5,-7 0,-8.5" stroke="#3f4660" stroke-width=".9" fill="none"/>`;
      break;
  }
  return `<g class="nb ${extraClass}" transform="translate(${r(x)} ${r(y)}) scale(${s})"><g class="nb-bob">${g}</g></g>`;
}

// ───────── 병 전체 ─────────
export interface BottleOpts {
  now: number;
  season: SeasonId;
  weather: WeatherId;
  night: boolean;
  selectedLayer?: LayerId;
  highlight?: { layer: LayerId; idx: number } | null;
  forPhoto?: boolean;
  /** 손님 그리기 */
  guestId?: string | null;
}

export function bottleSVG(state: SaveState, o: BottleOpts): string {
  const shape = state.shop.bottle;
  const now = effectiveNow(state, o.now);
  const parts: string[] = [];
  parts.push(defs(o.season, shape));
  if (o.forPhoto) parts.push(windowBackdrop(o, state));
  // 바닥 그림자·창턱
  parts.push(`<ellipse cx="150" cy="606" rx="150" ry="12" fill="#8a6f5a" opacity=".18" filter="url(#soft)"/>`);
  // 유리 몸통(뒤쪽)
  parts.push(`<path d="${bottlePath(shape)}" fill="url(#glass)" stroke="#ffffff" stroke-opacity=".9" stroke-width="3"/>`);
  parts.push(`<g clip-path="url(#bodyClip)">`);
  // 층 배경
  for (const layer of LAYER_IDS) {
    const b = LAYER_BOX[layer];
    const fill = layer === 'soil' ? 'url(#soilG)' : layer === 'moss' ? 'url(#mossG)' : 'url(#skyG)';
    const open = state.layers[layer].open;
    const sel = o.selectedLayer === layer && !o.forPhoto;
    parts.push(`<g class="layer ${sel ? 'sel' : ''}" data-layer-bg="${layer}">`);
    if (layer === 'sky') {
      parts.push(`<rect x="0" y="${b.y0 - 60}" width="300" height="${b.y1 - b.y0 + 60}" fill="${fill}" opacity="${open ? 0.85 : 0.35}"/>`);
      if (open) parts.push(`<g opacity=".7">${star(60, 190, 3, '#fff6b0')}${star(238, 176, 2.6, '#fff6b0')}${star(150, 168, 2, '#fff6b0')}</g>`);
    } else {
      // 언덕 모양 윗면
      const hill = layer === 'moss'
        ? `M0,${b.y0 + 16} C60,${b.y0 - 6} 120,${b.y0 + 12} 170,${b.y0 + 2} C220,${b.y0 - 8} 260,${b.y0 + 8} 300,${b.y0 + 2} L300,${b.y1} L0,${b.y1} Z`
        : `M0,${b.y0 + 8} C70,${b.y0 - 4} 140,${b.y0 + 10} 210,${b.y0} C250,${b.y0 - 4} 280,${b.y0 + 6} 300,${b.y0 + 4} L300,${b.y1 + 10} L0,${b.y1 + 10} Z`;
      parts.push(`<path d="${hill}" fill="${fill}" filter="url(#wc)" opacity="${open ? 1 : 0.45}"/>`);
      if (layer === 'soil') parts.push(`<g opacity=".35">${[[50, 560], [120, 580], [200, 565], [250, 585], [90, 520]].map(([px, py]) => `<ellipse cx="${px}" cy="${py}" rx="5" ry="3" fill="#8a6a4e"/>`).join('')}</g>`);
      if (layer === 'moss' && open) parts.push(`<g opacity=".5">${[[40, 330], [270, 324], [150, 318]].map(([px, py]) => `<circle cx="${px}" cy="${py}" r="6" fill="#b6dca4"/>`).join('')}</g>`);
    }
    parts.push(`</g>`);
  }
  // 칸과 내용물
  for (const layer of LAYER_IDS) {
    const L = state.layers[layer];
    parts.push(`<g class="cells ${L.open ? '' : 'locked'} ${o.selectedLayer === layer ? 'cur' : ''}" data-layer="${layer}">`);
    L.cells.forEach((cell, idx) => {
      const c = cellCenter(layer, idx);
      const hl = o.highlight && o.highlight.layer === layer && o.highlight.idx === idx;
      const label = cellLabel(state, layer, idx, now);
      parts.push(`<g class="cell${hl ? ' hl' : ''}" data-cell="${layer}:${idx}" ${o.forPhoto || !L.open ? '' : `tabindex="0" role="button" aria-label="${label}"`}>`);
      if (!o.forPhoto) parts.push(`<rect class="cell-hit" x="${r(c.x - c.w / 2 + 0.75)}" y="${r(c.y - c.h + 0.75)}" width="${r(c.w - 1.5)}" height="${r(c.h - 1.5)}" rx="8"/>`);
      if (L.open && !cell.item && !cell.plant) parts.push(`<ellipse cx="${r(c.x)}" cy="${r(c.y - 4)}" rx="12" ry="3.2" fill="#000" opacity=".06"/>`);
      if (cell.item) {
        const def = ITEM_BY_ID[cell.item.id];
        if (def) parts.push(itemArt(def, cell.item.rot, c.x, c.y - 3, 1.15));
      }
      if (cell.plant) {
        const def = PLANT_BY_ID[cell.plant.id];
        if (def) {
          const st = growthStage(cell.plant, now);
          parts.push(`<g class="plant st${st}">${plantArt(def, st, c.x, c.y - 3, 1.2)}</g>`);
          if (cell.plant.watered && st < 3) parts.push(`<circle cx="${r(c.x + 13)}" cy="${r(c.y - 30)}" r="3" fill="url(#drop)"/>`);
        }
      }
      parts.push(`</g>`);
    });
    parts.push(`</g>`);
  }
  // 이웃
  for (const layer of LAYER_IDS) {
    const residents = Object.entries(state.neighbors).filter(([, n]) => n.status === 'resident').map(([id]) => id)
      .filter((id) => homeLayer(id) === layer);
    residents.forEach((id, i) => {
      const b = LAYER_BOX[layer];
      // 층 윗면(칸 격자 위)에 서 있게 해서 칸 탭을 가리지 않는다
      const x = 56 + i * 70 + (id.length * 7) % 20;
      const y = b.y0 + 21;
      parts.push(`<g data-neighbor="${id}" ${o.forPhoto ? '' : `tabindex="0" role="button" aria-label="${NEIGHBOR_BY_ID[id].name[state.lang]}"`}>${neighborArt(id, x, y, 0.72, 'resident')}</g>`);
    });
  }
  // 잠긴 층 안개
  for (const layer of LAYER_IDS) {
    if (state.layers[layer].open) continue;
    const b = LAYER_BOX[layer];
    parts.push(`<g class="lockfog" data-locked="${layer}"><rect x="0" y="${b.y0}" width="300" height="${b.y1 - b.y0}" fill="#ffffff" opacity=".5" filter="url(#soft)"/><text x="150" y="${(b.y0 + b.y1) / 2 + 6}" text-anchor="middle" font-size="20" opacity=".7">🔒</text></g>`);
  }
  // 작은 조명 팩: 층마다 반딧불 전구줄
  if (state.shop.owned.includes('light_pack')) {
    for (const layer of LAYER_IDS) {
      if (!state.layers[layer].open) continue;
      const b = LAYER_BOX[layer];
      parts.push(`<path d="M30,${b.y0 + 12} Q150,${b.y0 + 30} 270,${b.y0 + 12}" stroke="#c39a6b" stroke-width=".8" fill="none" opacity=".7"/>` +
        [60, 105, 150, 195, 240].map((x) => `<circle cx="${x}" cy="${b.y0 + 12 + 18 * (1 - ((x - 150) / 120) ** 2)}" r="5" fill="url(#warm)" class="glowy"/>`).join(''));
    }
  }
  // 날씨(병 속 날씨표)
  parts.push(weatherArt(o.weather, o.night));
  parts.push(`</g>`);
  // 유리 반사광
  parts.push(`<path d="M44,200 C36,300 36,420 46,540" stroke="#fff" stroke-width="9" stroke-linecap="round" opacity=".45" fill="none" class="shine"/>`);
  parts.push(`<path d="M62,210 C58,260 58,300 60,330" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".5" fill="none" class="shine"/>`);
  parts.push(`<path d="M258,230 C266,320 264,430 256,520" stroke="#fff" stroke-width="4" stroke-linecap="round" opacity=".25" fill="none" class="shine2"/>`);
  parts.push(`<path d="${bottlePath(shape)}" fill="none" stroke="#c9dfe8" stroke-opacity=".9" stroke-width="1.4"/>`);
  if (shape === 'lamp' && o.night) parts.push(`<path d="${bottlePath(shape)}" fill="#fff6b0" opacity=".12"/>`);
  // 입구 테두리·코르크 마개
  parts.push(`<rect x="98" y="48" width="104" height="10" rx="5" fill="#ffffff" opacity=".7" stroke="#c9dfe8"/>`);
  parts.push(`<g filter="url(#wc)"><path d="M112,16 Q112,8 120,8 L180,8 Q188,8 188,16 L186,54 L114,54 Z" fill="url(#cork)"/>` +
    [[128, 22], [150, 32], [170, 20], [136, 44], [176, 42]].map(([cx, cy]) => `<circle cx="${cx}" cy="${cy}" r="1.8" fill="#a07650" opacity=".6"/>`).join('') + `</g>`);
  if (state.shop.owned.includes('cork_set')) parts.push(`<path d="M114,50 Q150,60 186,50" stroke="#f3a6bf" stroke-width="4" fill="none"/><path d="M150,54 l-10,10 M150,54 l10,10" stroke="#f3a6bf" stroke-width="3"/>`);
  if (o.guestId) parts.push(`<g data-guest="${o.guestId}" class="guest" ${o.forPhoto ? '' : `tabindex="0" role="button" aria-label="${NEIGHBOR_BY_ID[o.guestId]?.name[state.lang] ?? ''}"`}>${neighborArt(o.guestId, 210, 52, 1, 'guest-art')}</g>`);
  return parts.join('');
}

export function homeLayer(id: string): LayerId {
  return NEIGHBOR_BY_ID[id]?.taste.layer ?? 'soil';
}

function cellLabel(state: SaveState, layer: LayerId, idx: number, now: number): string {
  const c = state.layers[layer].cells[idx];
  const lang = state.lang;
  const row = Math.floor(idx / GRID_COLS) + 1, col = (idx % GRID_COLS) + 1;
  const ln = LAYER_BY_ID[layer].name[lang];
  const base = lang === 'ko' ? `${ln} ${row}줄 ${col}번째 칸,` : `${ln}, row ${row} spot ${col},`;
  if (c.plant) {
    const d = PLANT_BY_ID[c.plant.id];
    const st = growthStage(c.plant, now);
    const state2 = st === 3 ? (lang === 'ko' ? '다 자랐어요. 눌러서 거둬요' : 'ready, press to pick')
      : (lang === 'ko' ? `자라는 중, ${formatDuration(remainingMs(c.plant, now), lang)} 남음` : `growing, ${formatDuration(remainingMs(c.plant, now), lang)} left`) + (c.plant.watered ? (lang === 'ko' ? ', 물 줬음' : ', watered') : '');
    return `${base} ${d?.name[lang] ?? ''}, ${state2}`;
  }
  if (c.item) return `${base} ${ITEM_BY_ID[c.item.id]?.name[lang] ?? ''}`;
  return `${base} ${lang === 'ko' ? '빈 칸' : 'empty'}`;
}

export function weatherArt(w: WeatherId, night: boolean): string {
  let g = '';
  if (w === 'rain') g = Array.from({ length: 18 }, (_, i) => `<path class="rain" style="animation-delay:${(i % 6) * 0.25}s" d="M${20 + i * 15},${150 + (i * 37) % 80} l-3,10" stroke="#9cc9e6" stroke-width="1.4" stroke-linecap="round" opacity=".55"/>`).join('');
  if (w === 'snow') g = Array.from({ length: 16 }, (_, i) => `<circle class="snow" style="animation-delay:${(i % 5) * 0.6}s" cx="${20 + i * 17}" cy="${160 + (i * 53) % 90}" r="2" fill="#fff" opacity=".85"/>`).join('');
  if (w === 'fog') g = `<g opacity=".45" filter="url(#soft)"><ellipse class="drift" cx="90" cy="360" rx="80" ry="16" fill="#fff"/><ellipse class="drift2" cx="210" cy="480" rx="90" ry="14" fill="#fff"/></g>`;
  if (w === 'rainbow') g = `<g opacity=".35" fill="none" stroke-width="5"><path d="M30,300 Q150,150 270,300" stroke="#f6b8c8"/><path d="M38,304 Q150,162 262,304" stroke="#ffe49a"/><path d="M46,308 Q150,174 254,308" stroke="#b8e6c4"/><path d="M54,312 Q150,186 246,312" stroke="#bcd6f6"/></g>`;
  if (w === 'clear' && !night) g = `<g opacity=".35"><path d="M240,150 L120,600" stroke="#fff6c8" stroke-width="30" filter="url(#soft)"/></g>`;
  if (night) g += `<rect x="0" y="0" width="300" height="640" fill="#3a4a8a" opacity=".1"/>` + [[70, 380], [210, 340], [140, 520], [240, 470], [90, 250]].map(([fx, fy], i) => `<circle class="firefly" style="animation-delay:${i * 0.7}s" cx="${fx}" cy="${fy}" r="2.2" fill="#fff6a0"/><circle cx="${fx}" cy="${fy}" r="6" fill="url(#warm)" class="firefly" style="animation-delay:${i * 0.7}s"/>`).join('');
  return `<g class="weather" pointer-events="none">${g}</g>`;
}

export function windowBackdrop(o: BottleOpts, state: SaveState): string {
  const t = SEASON_TINT[o.season];
  const bg = state.shop.windowBg;
  const sky = o.night ? '#56608f' : bg === 'rainy' ? '#c9d6e3' : bg === 'snowy' ? '#e8eef7' : t.sky;
  const sky2 = o.night ? '#8d8fb8' : bg === 'rainy' ? '#e3e9f0' : bg === 'snowy' ? '#ffffff' : t.sky2;
  return `<linearGradient id="winG" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${sky}"/><stop offset="1" stop-color="${sky2}"/></linearGradient>
  <rect x="-40" y="-80" width="380" height="800" fill="url(#winG)"/>
  <rect x="-30" y="-70" width="360" height="680" fill="none" stroke="#f3e6d6" stroke-width="16"/>
  <path d="M150,-70 L150,610" stroke="#f3e6d6" stroke-width="8"/>
  <rect x="-40" y="600" width="380" height="60" fill="#e8d2b8"/><rect x="-40" y="600" width="380" height="6" fill="#f5e6d3"/>`;
}

/** 단독 SVG 문서(사진·아이콘용) */
export function standaloneSVG(state: SaveState, o: BottleOpts, w: number, h: number): string {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="-40 -80 380 760" preserveAspectRatio="xMidYMid slice">${bottleSVG(state, { ...o, forPhoto: true })}</svg>`;
}
