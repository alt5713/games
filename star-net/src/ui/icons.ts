import type { StarKind, ThreadId } from '../core/types.ts';
import { THEME } from '../content/theme.ts';
import { THREAD_LOOKS, type ThreadIconKey } from '../content/threadLooks.ts';
import { drawCloth, drawHoop, drawStar, starPoints } from '../render/art.ts';
import { boardLayout, cellCenter } from '../render/layout.ts';
import { SvgPen } from '../render/flatPens.ts';

function pts(list: number[]): string {
  const out: string[] = [];
  for (let i = 0; i < list.length; i += 2) out.push(`${(list[i] as number).toFixed(2)},${(list[i + 1] as number).toFixed(2)}`);
  return out.join(' ');
}

export function starIcon(kind: StarKind, cls = 'star-icon'): string {
  const pen = new SvgPen();
  drawStar(pen, kind, 9, 0, 0, false);
  return `<svg class="${cls}" viewBox="-12 -12 24 24" aria-hidden="true" data-star="${kind}">${pen}</svg>`;
}

function emblem(key: ThreadIconKey, c: string): string {
  const ink = THEME.paper.ink;
  const o = `stroke="${ink}" stroke-width="1.4" stroke-linejoin="round" stroke-linecap="round"`;
  switch (key) {
    case 'pin':
      return `<path d="M12 22l5-5" ${o}/><polygon points="${pts(starPoints(4, 7, 1.8, -Math.PI / 2, 19, 13))}" fill="${c}" ${o}/>`;
    case 'yarn':
      return `<circle cx="15" cy="16" r="7" fill="${c}" ${o}/><path d="M9.5 13.5c4 1 8 4 10.5 8M11 20c2-4 6-8 10-9M13 9.5c0 4 1 8 4 12" fill="none" stroke="${ink}" stroke-width="1"/><path d="M21 21c2 2 3 2 4 1" fill="none" ${o}/>`;
    case 'jar':
      return `<rect x="12" y="7" width="8" height="3" rx="1" fill="${THEME.wood.light}" ${o}/><path d="M11 11h10l1 3v8a2 2 0 0 1-2 2h-8a2 2 0 0 1-2-2v-8z" fill="${c}" ${o}/><circle cx="14" cy="18" r="1" fill="${THEME.white}"/>`;
    case 'needle':
      return `<path d="M8 24L23 9" ${o} stroke-width="2"/><ellipse cx="21.5" cy="10.5" rx="1.6" ry="1" transform="rotate(-45 21.5 10.5)" fill="none" ${o}/><path d="M8 24c-2 2 0 4 3 2s5-2 6 0" fill="none" stroke="${c}" stroke-width="1.6" stroke-linecap="round"/>`;
    case 'eraser':
      return `<rect x="8" y="12" width="16" height="9" rx="2" fill="${c}" ${o}/><rect x="8" y="12" width="6" height="9" rx="2" fill="${THEME.paper.lavenderEdge}" ${o}/>`;
    case 'mirror':
      return `<ellipse cx="16" cy="14" rx="6" ry="7" fill="${c}" ${o}/><path d="M16 21v5M13 26h6" ${o}/><path d="M13 11l2-2" stroke="${THEME.white}" stroke-width="1.4" stroke-linecap="round"/>`;
    case 'scythe':
      return `<path d="M20 7a8.5 8.5 0 1 0 4 14 6.5 6.5 0 0 1-4-14z" fill="${c}" ${o}/>`;
    case 'sketch':
      return `<path d="M9 23l2-5 9-9 3 3-9 9z" fill="${c}" ${o}/><path d="M11 18l3 3" ${o}/>`;
    case 'lantern':
      return `<path d="M16 5v3" ${o}/><rect x="12" y="8" width="8" height="2.5" rx="1" fill="${THEME.wood.dark}" ${o}/><rect x="11" y="10.5" width="10" height="11" rx="4" fill="${c}" ${o}/><circle cx="16" cy="16" r="2.4" fill="${THEME.lantern.glow}"/><rect x="12" y="21.5" width="8" height="2.5" rx="1" fill="${THEME.wood.dark}" ${o}/>`;
    case 'ribbon':
      return `<path d="M7 19c4-8 7 3 10-3s4-4 8-2" fill="none" stroke="${ink}" stroke-width="4.4" stroke-linecap="round"/><path d="M7 19c4-8 7 3 10-3s4-4 8-2" fill="none" stroke="${c}" stroke-width="2.4" stroke-linecap="round"/>`;
    case 'clock':
      return `<circle cx="16" cy="16" r="7.5" fill="${c}" ${o}/><path d="M16 11.5V16l3 2" fill="none" ${o}/>`;
    case 'pouch':
      return `<path d="M11 13h10l2 8a3 3 0 0 1-3 3h-8a3 3 0 0 1-3-3z" fill="${c}" ${o}/><path d="M12 13l4-3 4 3" fill="none" ${o}/><circle cx="15" cy="19" r="1" fill="${THEME.white}"/>`;
    case 'compass':
      return `<circle cx="16" cy="16" r="7.5" fill="${c}" ${o}/><path d="M16 10l2 6-2 6-2-6z" fill="${THEME.danger}" ${o} stroke-width="1"/>`;
    case 'scope':
      return `<path d="M8 19l12-7 2 4-12 7z" fill="${c}" ${o}/><path d="M14 21l-2 5M15 21l3 5" ${o}/>`;
    case 'promise':
      return `<polygon points="${pts(starPoints(5, 7, 3.2, -Math.PI / 2, 16, 16.5))}" fill="${c}" ${o}/><circle cx="16" cy="16" r="10.5" fill="none" stroke="${ink}" stroke-dasharray="1.5 2.2"/>`;
  }
}

export function threadIcon(id: ThreadId): string {
  const look = THREAD_LOOKS[id];
  return `<svg class="thread-icon" viewBox="0 0 32 32" aria-hidden="true" data-icon="${look.icon}"><rect x="2" y="2" width="28" height="28" rx="7" fill="${THEME.paper.light}" stroke="${THEME.paper.edge}" stroke-width="1.2"/>${emblem(look.icon, look.color)}</svg>`;
}

export function dewIcon(): string {
  return `<svg class="dew-icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2.5c3.5 5 6.5 8.5 6.5 12.2A6.5 6.5 0 0 1 5.5 14.7C5.5 11 8.5 7.5 12 2.5z" fill="${THEME.dewDrop}" stroke="${THEME.paper.ink}" stroke-width="1.4" stroke-linejoin="round"/><path d="M9 14.5a3 3 0 0 0 2 3" fill="none" stroke="${THEME.white}" stroke-width="1.6" stroke-linecap="round"/></svg>`;
}

export function jarIcon(fill: number, overflow: boolean): string {
  const f = Math.max(0, Math.min(1, fill));
  const top = 112 - 74 * f;
  const ink = THEME.paper.ink;
  const glass = 'M24 34h52c3 6 10 12 10 24v44a12 12 0 0 1-12 12H26a12 12 0 0 1-12-12V58c0-12 7-18 10-24z';
  const dust: [number, number, number][] = [[34, 104, 2.2], [58, 96, 1.8], [46, 84, 1.4], [66, 106, 1.6], [30, 88, 1.3], [52, 70, 2], [40, 58, 1.5], [62, 52, 1.8]];
  const dots = dust
    .map(([x, y, r]) => {
      const lit = y >= top;
      return `<polygon points="${pts(starPoints(4, r * 1.7, r * 0.45, -Math.PI / 2, x, y))}" fill="${lit ? THEME.white : THEME.thread.color}" opacity="${lit ? 1 : 0.55}"/>`;
    })
    .join('');
  return `<svg class="jar" viewBox="0 0 100 140" aria-hidden="true">
  <defs><clipPath id="jarclip"><path d="${glass}"/></clipPath>
  <linearGradient id="jarlight" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="${THEME.thread.glow}"/><stop offset="1" stop-color="${THEME.lantern.glow}"/></linearGradient>
  <radialGradient id="jarglow"><stop offset="0" stop-color="${THEME.thread.color}" stop-opacity=".55"/><stop offset="1" stop-color="${THEME.thread.color}" stop-opacity="0"/></radialGradient></defs>
  <ellipse cx="50" cy="80" rx="${(30 + 18 * f).toFixed(1)}" ry="${(36 + 18 * f).toFixed(1)}" fill="url(#jarglow)"/>
  <rect x="6" y="118" width="88" height="12" rx="5" fill="${THEME.wood.base}" stroke="${ink}" stroke-width="2"/>
  <rect x="14" y="129" width="8" height="8" rx="2" fill="${THEME.wood.dark}" stroke="${ink}" stroke-width="2"/><rect x="78" y="129" width="8" height="8" rx="2" fill="${THEME.wood.dark}" stroke="${ink}" stroke-width="2"/>
  <path d="${glass}" fill="${THEME.cloth.weave}" fill-opacity=".55"/>
  <g clip-path="url(#jarclip)"><rect class="jar-fill" x="0" y="${top.toFixed(1)}" width="100" height="${(140 - top).toFixed(1)}" fill="url(#jarlight)" opacity=".92"/></g>${dots}
  <path d="${glass}" fill="none" stroke="${ink}" stroke-width="2.4"/>
  <path d="M22 50c-3 10-3 36 0 52" stroke="${THEME.white}" stroke-opacity=".45" stroke-width="4" fill="none" stroke-linecap="round"/>
  <path d="M30 12h40l-3 22H33z" fill="${THEME.wood.light}" stroke="${ink}" stroke-width="2.2" stroke-linejoin="round"/>
  <path d="M36 18h28M37 25h26" stroke="${THEME.wood.dark}" stroke-width="1.6" stroke-linecap="round"/>
  <rect x="22" y="31" width="56" height="6" rx="3" fill="${THEME.paper.edge}" stroke="${ink}" stroke-width="2"/>
  ${overflow ? `<polygon points="${pts(starPoints(5, 11, 5, -Math.PI / 2, 50, 76))}" fill="${THEME.white}" stroke="${ink}" stroke-width="1.5" stroke-linejoin="round"/>` : ''}
</svg>`;
}

export function lanternArt(cls = 'lantern-art'): string {
  const ink = THEME.lantern.frame;
  const l = THEME.lantern;
  return `<svg class="${cls}" viewBox="0 0 120 220" aria-hidden="true">
  <defs><radialGradient id="${cls}-glow"><stop offset="0" stop-color="${l.glow}" stop-opacity=".55"/><stop offset=".55" stop-color="${l.glow}" stop-opacity=".16"/><stop offset="1" stop-color="${l.glow}" stop-opacity="0"/></radialGradient>
  <linearGradient id="${cls}-paper" x1="0" x2="1"><stop offset="0" stop-color="${l.paperDeep}"/><stop offset=".45" stop-color="${l.paper}"/><stop offset="1" stop-color="${l.paperDeep}"/></linearGradient></defs>
  <circle cx="60" cy="140" r="60" fill="url(#${cls}-glow)"/>
  <path d="M60 0v84" stroke="${l.string}" stroke-width="2"/>
  <rect x="44" y="84" width="32" height="10" rx="3" fill="${ink}"/>
  <path d="M40 94h40c12 12 14 58 0 76H40c-14-18-12-64 0-76z" fill="url(#${cls}-paper)" stroke="${ink}" stroke-width="2.5"/>
  <path d="M50 94c-6 20-6 56 0 76M70 94c6 20 6 56 0 76M60 94v76" stroke="${ink}" stroke-width="1.4" stroke-opacity=".55" fill="none"/>
  <rect x="44" y="170" width="32" height="9" rx="3" fill="${ink}"/>
  <path d="M60 179v14" stroke="${l.string}" stroke-width="2"/><circle cx="60" cy="196" r="3.5" fill="${l.paperDeep}" stroke="${ink}" stroke-width="1.5"/>
</svg>`;
}

export function hoopArt(): string {
  const layout = boardLayout(220, 230);
  const pen = new SvgPen();
  drawHoop(pen, layout);
  drawCloth(pen, layout);
  const kinds: [number, StarKind][] = [[1, 'crescent'], [4, 'twin'], [6, 'dew'], [9, 'polaris'], [11, 'meteor'], [14, 'dew']];
  for (const [i, k] of kinds) {
    const { x, y } = cellCenter(layout, i);
    drawStar(pen, k, layout.cell * 0.34, x, y);
  }
  return `<svg class="hoop-art" viewBox="0 0 220 230" aria-hidden="true">${pen}</svg>`;
}

export function cloudShape(): string {
  return `<svg class="cloud-shape" viewBox="0 0 160 86" preserveAspectRatio="none" aria-hidden="true"><path d="M30 80C12 80 4 68 8 56 2 44 12 30 28 33 30 16 48 6 66 14 76 2 102 2 112 18 130 12 150 24 146 42 158 50 156 74 136 80z" fill="${THEME.paper.light}" stroke="${THEME.paper.edge}" stroke-width="3" stroke-linejoin="round" vector-effect="non-scaling-stroke"/></svg>`;
}
