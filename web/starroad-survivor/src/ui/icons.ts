/** 무기·패시브 아이콘 (이모지 대신 간단한 SVG — 플랫폼마다 모양이 달라지지 않게) */
import type { WeaponId } from '../data/weapons';
import type { PassiveId } from '../data/passives';

const star = (cx: number, cy: number, o: number, i: number, n = 5) => {
  const pts: string[] = [];
  for (let k = 0; k < n * 2; k++) {
    const r = k % 2 === 0 ? o : i;
    const a = -Math.PI / 2 + (k * Math.PI) / n;
    pts.push(`${(cx + Math.cos(a) * r).toFixed(1)},${(cy + Math.sin(a) * r).toFixed(1)}`);
  }
  return `<polygon points="${pts.join(' ')}"/>`;
};

const svg = (body: string, color: string) =>
  `<svg viewBox="0 0 32 32" width="32" height="32" fill="${color}" stroke="none" aria-hidden="true">${body}</svg>`;

export const WEAPON_ICONS: Record<WeaponId, string> = {
  bolt: svg(star(16, 16, 13, 6), '#fff59d'),
  orbit: svg(`<circle cx="16" cy="16" r="5"/><circle cx="16" cy="16" r="12" fill="none" stroke="#80d8ff" stroke-width="2"/><circle cx="27" cy="12" r="3.5"/>`, '#e1f5fe'),
  ring: svg(`<circle cx="16" cy="16" r="12" fill="none" stroke="#84ffff" stroke-width="3"/><circle cx="16" cy="16" r="6" fill="none" stroke="#84ffff" stroke-width="2"/>`, '#84ffff'),
  comet: svg(`<path d="M4 4 L18 14 L14 18 Z" fill="#ff704388"/><circle cx="20" cy="20" r="8"/>`, '#ffab40'),
  beam: svg(`<rect x="2" y="13" width="28" height="6" rx="3"/><rect x="5" y="15" width="22" height="2" fill="#fff"/>`, '#ea80fc'),
  ribbon: svg(`<path d="M16 16 L4 6 L6 26 Z M16 16 L28 6 L26 26 Z"/><circle cx="16" cy="16" r="3.5" fill="#fff"/>`, '#ff80ab'),
  aura: svg(`<circle cx="16" cy="16" r="13" fill="#fff59d44"/>${star(16, 16, 7, 3)}`, '#fff59d'),
  spark: svg(`<path d="M18 2 L8 18 L15 18 L12 30 L24 12 L17 12 Z"/>`, '#b9f6ff'),
  // 쉼표 모양 지뢰
  mine: svg(`<circle cx="14" cy="13" r="7"/><path d="M19 15 C20 21 16 26 11 28 C14 24 15 21 14 18 Z"/><circle cx="14" cy="13" r="12" fill="none" stroke="#ffcc80" stroke-width="1.5" stroke-dasharray="3 3"/>`, '#ffb74d'),
  // 좌우 베기 호
  slash: svg(`<path d="M4 20 A13 13 0 0 1 16 6 L16 10 A9 9 0 0 0 8 20 Z"/><path d="M28 20 A13 13 0 0 0 16 6 L16 10 A9 9 0 0 1 24 20 Z" fill="#e0f7fa88"/>`, '#e0f7fa'),
  // 꼬리 달린 음표
  homing: svg(`<circle cx="11" cy="23" r="5"/><rect x="15" y="6" width="3" height="17"/><path d="M18 6 C24 8 26 12 24 16 C23 12 21 11 18 11 Z"/>`, '#a5d6a7'),
};

export const PASSIVE_ICONS: Record<PassiveId, string> = {
  vitality: svg(`<path d="M16 28 C4 19 3 10 9 7 C13 5 16 9 16 9 C16 9 19 5 23 7 C29 10 28 19 16 28 Z"/>`, '#ff6f91'),
  swift: svg(`<path d="M6 22 L20 22 L26 16 L14 16 L18 8 L10 8 Z"/>`, '#69f0ae'),
  power: svg(`<path d="M12 6 L24 4 L24 20 A4 4 0 1 1 22 17 L22 9 L14 10 L14 24 A4 4 0 1 1 12 21 Z"/>`, '#ffd54f'),
  tempo: svg(`<circle cx="16" cy="17" r="11" fill="none" stroke="#80d8ff" stroke-width="3"/><path d="M16 17 L16 10 M16 17 L21 20" stroke="#80d8ff" stroke-width="3"/>`, '#80d8ff'),
  reach: svg(`<rect x="4" y="20" width="24" height="6" rx="2"/><path d="M8 20 L16 8 L24 20 Z" fill="#b388ff88"/>`, '#b388ff'),
  encore: svg(`${star(10, 16, 7, 3)}${star(22, 16, 7, 3)}`, '#ffe082'),
  magnet: svg(`<path d="M6 6 L12 6 L12 16 A4 4 0 0 0 20 16 L20 6 L26 6 L26 16 A10 10 0 0 1 6 16 Z"/>`, '#ff5252'),
  breath: svg(`<path d="M16 4 C22 12 26 16 26 21 A10 10 0 0 1 6 21 C6 16 10 12 16 4 Z"/>`, '#64ffda'),
  // 새싹
  growth: svg(`<rect x="15" y="14" width="2.5" height="14"/><path d="M16 16 C8 16 5 10 6 6 C12 6 16 10 16 16 Z"/><path d="M17 13 C22 13 26 9 26 5 C20 5 17 8 17 13 Z"/>`, '#aed581'),
  // 방패
  guard: svg(`<path d="M16 3 L27 7 L27 15 C27 22 22 27 16 29 C10 27 5 22 5 15 L5 7 Z"/><path d="M16 8 L16 24" stroke="#1d1840" stroke-width="2"/>`, '#90caf9'),
  // 네잎 모양 별
  luck: svg(`${star(16, 16, 13, 7, 4)}<circle cx="16" cy="16" r="3" fill="#fff"/>`, '#81c784'),
};
