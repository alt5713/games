import { THEME } from '../content/theme.ts';
import { lanternArt } from './icons.ts';

function clouds(): string {
  const c = THEME.cloud;
  const puffs: [number, number, number, number, string][] = [
    [180, 150, 260, 60, c.cool],
    [420, 110, 200, 46, c.warm],
    [1180, 120, 300, 70, c.warm],
    [1420, 210, 220, 52, c.cool],
    [820, 60, 240, 40, c.cool],
    [260, 520, 300, 60, c.warm],
    [1300, 560, 280, 56, c.cool],
    [700, 760, 380, 60, c.warm],
  ];
  const groups = puffs
    .map(([x, y, w, h, col]) => {
      const parts = [
        `<ellipse cx="${x}" cy="${y}" rx="${w / 2}" ry="${h / 2}"/>`,
        `<ellipse cx="${x - w * 0.22}" cy="${y - h * 0.35}" rx="${w * 0.24}" ry="${h * 0.48}"/>`,
        `<ellipse cx="${x + w * 0.12}" cy="${y - h * 0.5}" rx="${w * 0.28}" ry="${h * 0.6}"/>`,
      ].join('');
      return `<g fill="${col}" opacity="${c.alpha}">${parts}</g>`;
    })
    .join('');
  return `<svg class="clouds" viewBox="0 0 1600 900" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><filter id="soft" x="-20%" y="-50%" width="140%" height="200%"><feGaussianBlur stdDeviation="9"/></filter></defs><g filter="url(#soft)">${groups}</g></svg>`;
}

function village(): string {
  const l = THEME.land;
  const houses: [number, number, number][] = [
    [250, 150, 1],
    [292, 140, 0.8],
    [330, 156, 1.1],
    [380, 132, 0.9],
    [430, 146, 1],
  ];
  const hs = houses
    .map(([x, y, k]) => {
      const w = 26 * k;
      const h = 20 * k;
      return `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${l.house}"/><polygon points="${x - 3},${y} ${x + w / 2},${y - 14 * k} ${x + w + 3},${y}" fill="${l.roof}"/><rect x="${x + w * 0.3}" y="${y + h * 0.3}" width="${w * 0.3}" height="${h * 0.35}" rx="1.5" fill="${l.window}"/>`;
    })
    .join('');
  return `<svg class="village" viewBox="0 0 520 240" preserveAspectRatio="xMaxYMax meet" aria-hidden="true">
  <defs><radialGradient id="town-glow"><stop offset="0" stop-color="${l.window}" stop-opacity=".28"/><stop offset="1" stop-color="${l.window}" stop-opacity="0"/></radialGradient></defs>
  <ellipse cx="350" cy="150" rx="170" ry="70" fill="url(#town-glow)"/>
  <path d="M0 240C80 170 180 150 300 168S470 150 520 130V240z" fill="${l.hillFar}"/>
  ${hs}
  <path d="M0 240C120 200 260 196 360 210S480 196 520 186V240z" fill="${l.hillNear}"/>
  <path d="M470 196l10-34 10 34z" fill="${l.house}"/><path d="M150 214l8-26 8 26z" fill="${l.house}"/>
</svg>`;
}

export function makeBackdrop(): HTMLElement {
  const sky = document.createElement('div');
  sky.className = 'sky';
  sky.setAttribute('aria-hidden', 'true');
  sky.innerHTML = `${clouds()}<div class="sky-lantern">${lanternArt('sky-lantern-svg')}</div><div class="sky-village">${village()}</div>`;
  let seed = 7;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 80; i++) {
    const s = document.createElement('i');
    s.style.left = `${(rnd() * 100).toFixed(2)}%`;
    s.style.top = `${(rnd() * 72).toFixed(2)}%`;
    s.style.setProperty('--d', `${(2 + rnd() * 5).toFixed(2)}s`);
    s.style.setProperty('--s', `${(1 + rnd() * 2.2).toFixed(1)}px`);
    sky.appendChild(s);
  }
  return sky;
}
