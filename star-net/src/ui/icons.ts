import type { StarKind, ThreadId } from '../core/types.ts';
import { THREADS } from '../core/threads.ts';
import { STAR_CSS } from '../render/palette.ts';

function star(n: number, outer: number, inner: number, cx = 12, cy = 12, rot = -Math.PI / 2): string {
  const pts: string[] = [];
  for (let i = 0; i < n * 2; i++) {
    const r = i % 2 === 0 ? outer : inner;
    const a = rot + (i * Math.PI) / n;
    pts.push(`${(cx + Math.cos(a) * r).toFixed(2)},${(cy + Math.sin(a) * r).toFixed(2)}`);
  }
  return pts.join(' ');
}

export function starIcon(kind: StarKind): string {
  const c = STAR_CSS[kind];
  const body: Record<StarKind, string> = {
    dew: `<polygon points="${star(4, 9, 2.4)}" fill="${c}"/>`,
    crescent: `<path d="M15.5 3.5a9 9 0 1 0 5 15.5 7.4 7.4 0 0 1-5-15.5z" fill="${c}"/>`,
    meteor: `<path d="M3 3l8 7" stroke="${c}" stroke-width="2" stroke-linecap="round" opacity=".6"/><polygon points="${star(5, 7, 3, 14, 14)}" fill="${c}"/>`,
    twin: `<polygon points="${star(5, 5.5, 2.4, 8, 8)}" fill="${c}"/><polygon points="${star(5, 4.8, 2.1, 16.5, 16.5)}" fill="${c}"/>`,
    polaris: `<circle cx="12" cy="12" r="10" fill="none" stroke="${c}" stroke-opacity=".5"/><polygon points="${star(4, 10.5, 1.8)}" fill="${c}"/><polygon points="${star(4, 6, 1.6, 12, 12, -Math.PI / 4)}" fill="#ffe9a3"/>`,
  };
  return `<svg class="star-icon" viewBox="0 0 24 24" aria-hidden="true">${body[kind]}</svg>`;
}

const EMBLEM: Record<ThreadId, string> = {
  polaris_pin: `<polygon points="${star(4, 6, 1.3, 16, 16)}" fill="#fff6d6"/>`,
  yarn: `<path d="M10 22l12-12" stroke="#fff" stroke-width="1.6" stroke-dasharray="2 2"/>`,
  dew_jar: `<path d="M12 11h8v2l1 2v7a2 2 0 0 1-2 2h-6a2 2 0 0 1-2-2v-7l1-2z" fill="#dff4ff" opacity=".9"/>`,
  meteor_needle: `<path d="M9 23L22 10" stroke="#e7e9f3" stroke-width="1.6"/><circle cx="21" cy="11" r="1.6" fill="none" stroke="#e7e9f3"/>`,
  fog_eraser: `<rect x="10" y="13" width="12" height="7" rx="2" fill="#f3f4fb"/><rect x="10" y="13" width="5" height="7" rx="2" fill="#9aa3c8"/>`,
  twin_mirror: `<ellipse cx="16" cy="16" rx="5" ry="7" fill="#fde3ee" stroke="#fff"/><path d="M16 10v12" stroke="#f19bb8"/>`,
  crescent_scythe: `<path d="M19 9a7 7 0 1 0 3 12 5.6 5.6 0 0 1-3-12z" fill="#fff1b5"/>`,
  sketch: `<path d="M10 21l2-5 7-7 3 3-7 7z" fill="#efe9ff"/><circle cx="11" cy="11" r="1" fill="#fff"/><circle cx="15" cy="9" r="1" fill="#fff"/>`,
  firefly_lamp: `<rect x="12" y="11" width="8" height="10" rx="3" fill="#2b3a1f"/><circle cx="16" cy="16" r="2.6" fill="#f2ff9e"/>`,
  milky_ribbon: `<path d="M9 18c3-6 6 2 9-4s4 2 5 0" stroke="#e6eeff" stroke-width="2" fill="none" stroke-linecap="round"/>`,
  dawn_clock: `<circle cx="16" cy="16" r="6" fill="#fff4e8"/><path d="M16 12v4l3 2" stroke="#c4643a" stroke-width="1.4" fill="none"/>`,
  stardust_pouch: `<path d="M12 14h8l1 7a2 2 0 0 1-2 2h-6a2 2 0 0 1-2-2z" fill="#e8fff4"/><path d="M13 13l3-2 3 2" stroke="#e8fff4" fill="none"/>`,
  ring_compass: `<circle cx="16" cy="16" r="6" fill="none" stroke="#fff3e2" stroke-width="1.6"/><path d="M16 11l1.5 5-1.5 5-1.5-5z" fill="#fff3e2"/>`,
  quiet_scope: `<path d="M9 19l11-6 2 3-11 6z" fill="#eef3fb"/><path d="M15 19l-2 5M15 19l2 5" stroke="#eef3fb"/>`,
  promise_star: `<polygon points="${star(5, 6.5, 2.8, 16, 16)}" fill="#fff7d1"/><circle cx="16" cy="16" r="8.5" fill="none" stroke="#fff7d1" stroke-dasharray="1.5 2"/>`,
};

export function threadIcon(id: ThreadId): string {
  const c = THREADS[id].color;
  return `<svg class="thread-icon" viewBox="0 0 32 32" aria-hidden="true"><rect x="4" y="3" width="24" height="4" rx="1.5" fill="#8a5a33"/><rect x="4" y="25" width="24" height="4" rx="1.5" fill="#8a5a33"/><rect x="7" y="7" width="18" height="18" rx="3" fill="${c}"/><path d="M7 11h18M7 15h18M7 19h18M7 23h18" stroke="#000" stroke-opacity=".12"/><g transform="translate(0 0)">${EMBLEM[id]}</g></svg>`;
}

export function jarIcon(fill: number, overflow: boolean): string {
  const f = Math.max(0, Math.min(1, fill));
  const top = 96 - 70 * f;
  return `<svg class="jar" viewBox="0 0 80 104" aria-hidden="true">
  <defs><clipPath id="jarclip"><path d="M18 26h44c4 6 10 14 10 26v36a10 10 0 0 1-10 10H18A10 10 0 0 1 8 88V52c0-12 6-20 10-26z"/></clipPath>
  <linearGradient id="jarlight" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#fff6c8"/><stop offset="1" stop-color="#f2b955"/></linearGradient></defs>
  <rect x="20" y="8" width="40" height="10" rx="4" fill="#8a5a33"/><rect x="16" y="16" width="48" height="10" rx="4" fill="#c58a52"/>
  <path d="M18 26h44c4 6 10 14 10 26v36a10 10 0 0 1-10 10H18A10 10 0 0 1 8 88V52c0-12 6-20 10-26z" fill="#2a3466" fill-opacity=".55" stroke="#cfe4ff" stroke-opacity=".7" stroke-width="2"/>
  <g clip-path="url(#jarclip)"><rect class="jar-fill" x="0" y="${top.toFixed(1)}" width="80" height="${(104 - top).toFixed(1)}" fill="url(#jarlight)" opacity=".9"/>
  ${f > 0.05 ? `<circle cx="28" cy="${(top + 12).toFixed(1)}" r="2" fill="#fff"/><circle cx="50" cy="${(top + 22).toFixed(1)}" r="1.5" fill="#fff"/><circle cx="40" cy="${(top + 8).toFixed(1)}" r="1.2" fill="#fff"/>` : ''}</g>
  <path d="M16 40c-2 8-2 30 0 44" stroke="#fff" stroke-opacity=".35" stroke-width="3" fill="none" stroke-linecap="round"/>
  ${overflow ? `<polygon points="${star(5, 9, 4, 40, 60)}" fill="#fff" opacity=".9"/>` : ''}
</svg>`;
}

export function silIcon(): string {
  return `<svg class="sil" viewBox="0 0 120 150" aria-hidden="true">
  <ellipse cx="60" cy="142" rx="38" ry="6" fill="#000" opacity=".25"/>
  <path d="M30 140c0-30 12-52 30-52s30 22 30 52z" fill="#3c4f8f"/>
  <path d="M40 140c0-24 8-44 20-44s20 20 20 44z" fill="#e9c58f"/>
  <path d="M46 104h28v8H46z" fill="#c58a52"/>
  <circle cx="60" cy="58" r="28" fill="#f3d2b3"/>
  <path d="M32 58c0-20 12-32 28-32s28 12 28 32c-6-10-14-14-28-14s-22 4-28 14z" fill="#3a2a2f"/>
  <circle cx="60" cy="24" r="12" fill="#3a2a2f"/>
  <path d="M66 14l14-10" stroke="#d9dbe6" stroke-width="2.5" stroke-linecap="round"/><circle cx="81" cy="3.5" r="2" fill="none" stroke="#d9dbe6" stroke-width="1.5"/>
  <path d="M60 24c10-4 16 2 22 0" stroke="#ffd27a" stroke-width="2" fill="none"/>
  <ellipse cx="50" cy="62" rx="3" ry="3.6" fill="#2a2030"/><ellipse cx="70" cy="62" rx="3" ry="3.6" fill="#2a2030"/>
  <circle cx="51" cy="60.8" r="1" fill="#fff"/><circle cx="71" cy="60.8" r="1" fill="#fff"/>
  <ellipse cx="44" cy="70" rx="4" ry="2.4" fill="#f19bb8" opacity=".5"/><ellipse cx="76" cy="70" rx="4" ry="2.4" fill="#f19bb8" opacity=".5"/>
  <path d="M55 72q5 4 10 0" stroke="#7a4a3a" stroke-width="2" fill="none" stroke-linecap="round"/>
  <polygon points="${star(5, 6, 2.6, 92, 98)}" fill="#ffe08a"/>
  <path d="M86 108c-4 8-12 10-22 8" stroke="#ffe08a" stroke-width="1.5" stroke-dasharray="2 3" fill="none"/>
</svg>`;
}
