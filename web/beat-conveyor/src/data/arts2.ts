/**
 * 월드 2 '비트 공장' 오리지널 픽셀아트 (StarRoad 직접 제작). 기하 도형으로 그려 코드로 생성한다.
 * 문자 규칙은 arts.ts 와 같다.
 */
import type { PixelArt } from './arts';

type Grid = string[][];

function blank(w = 16, h = 16): Grid {
  return Array.from({ length: h }, () => new Array(w).fill('.'));
}

const rows = (g: Grid) => g.map((r) => r.join(''));

/** 톱니바퀴: 8개의 톱니 + 몸통 + 하이라이트 링 + 가운데 구멍 */
function drawGear(): string[] {
  const g = blank();
  for (let y = 0; y < 16; y++) {
    for (let x = 0; x < 16; x++) {
      const dx = x + 0.5 - 8;
      const dy = y + 0.5 - 8;
      const r = Math.hypot(dx, dy);
      const tooth = Math.cos(8 * Math.atan2(dy, dx)) > 0.25;
      if (r <= 1.9) continue;
      if (r <= 3) g[y][x] = '9';
      else if (r <= 5.4) g[y][x] = 'b';
      else if (r <= 7.6 && tooth) g[y][x] = '5';
    }
  }
  return rows(g);
}

/** 메트로놈: 사다리꼴 몸통(브라운) + 주황 앞판 + 흰 추 막대 + 노란 추 + 회색 받침 */
function drawMetronome(): string[] {
  const g = blank();
  for (let y = 1; y <= 13; y++) {
    const half = 1.6 + (y - 1) * 0.42;
    for (let x = 0; x < 16; x++) {
      const d = Math.abs(x + 0.5 - 8);
      if (d <= half) g[y][x] = d <= half - 1.2 && y >= 3 && y <= 12 ? '1' : 'a';
    }
  }
  for (let x = 1; x < 15; x++) {
    g[14][x] = 'b';
    if (x > 1 && x < 14) g[15][x] = 'b';
  }
  // 추 막대 (아래 가운데 → 오른쪽 위)
  for (let k = 0; k <= 10; k++) {
    const x = Math.round(8 + k * 0.32);
    const y = 12 - k;
    g[y][x] = '9';
  }
  for (const [x, y] of [[9, 5], [10, 5], [9, 6], [10, 6]]) g[y][x] = '2';
  return rows(g);
}

/** 전구: 노란 유리 + 흰 하이라이트 + 주황 필라멘트 + 회색/흰 나사 받침 */
function drawBulb(): string[] {
  const g = blank();
  for (let y = 0; y < 12; y++) {
    for (let x = 0; x < 16; x++) {
      const r = Math.hypot(x + 0.5 - 8, (y + 0.5 - 6) * 1.05);
      if (r <= 6.2) g[y][x] = '2';
    }
  }
  for (let y = 9; y < 12; y++) for (let x = 5; x < 11; x++) g[y][x] = '2';
  for (const [x, y] of [[4, 3], [4, 4], [5, 2], [3, 5]]) g[y][x] = '9';
  for (const [x, y] of [[6, 7], [7, 6], [8, 7], [9, 6], [7, 8], [8, 8], [7, 9], [8, 9]]) g[y][x] = '1';
  for (let y = 12; y < 15; y++) for (let x = 5; x < 11; x++) g[y][x] = y % 2 ? '9' : 'b';
  for (let x = 6; x < 10; x++) g[15][x] = 'b';
  return rows(g);
}

/** 사운드 웨이브: 가운데를 기준으로 위아래로 뻗은 막대들 (민트→스카이→블루→퍼플) */
function drawWave(): string[] {
  const g = blank();
  const heights = [2, 4, 7, 5, 10, 13, 8, 15];
  const colors = ['4', '4', '5', '5', '6', '6', '7', '7'];
  for (let i = 0; i < 8; i++) {
    const h = heights[i];
    const top = Math.floor((16 - h) / 2);
    for (let y = top; y < top + h; y++) {
      g[y][i] = colors[i];
      g[y][15 - i] = colors[i];
    }
  }
  return rows(g);
}

/** 번개: 노란 지그재그 + 주황 그림자 */
function drawBolt(): string[] {
  const shape = [
    '..........2222..',
    '.........2222...',
    '........2222....',
    '.......2222.....',
    '......2222......',
    '.....2222.......',
    '....222222222...',
    '...222222222....',
    '.........222....',
    '........222.....',
    '.......222......',
    '......222.......',
    '.....222........',
    '....222.........',
    '...22...........',
    '..2.............',
  ];
  const g = shape.map((r) => [...r]);
  // 오른쪽 아래 그림자
  for (let y = 0; y < 16; y++) {
    for (let x = 15; x >= 0; x--) {
      if (g[y][x] === '2') {
        if (x + 1 < 16 && g[y][x + 1] === '.') g[y][x + 1] = '1';
        break;
      }
    }
  }
  return rows(g);
}

export const ARTS2: PixelArt[] = [
  { key: 'gear', name: { ko: '톱니바퀴', en: 'Gear' }, rows: drawGear() },
  { key: 'metronome', name: { ko: '메트로놈', en: 'Metronome' }, rows: drawMetronome() },
  { key: 'bulb', name: { ko: '전구', en: 'Light Bulb' }, rows: drawBulb() },
  { key: 'wave', name: { ko: '사운드 웨이브', en: 'Sound Wave' }, rows: drawWave() },
  { key: 'bolt', name: { ko: '번개', en: 'Lightning' }, rows: drawBolt() },
];
