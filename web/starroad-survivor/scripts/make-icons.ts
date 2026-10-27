// PWA 아이콘 PNG 를 코드로 그린다 (외부 이미지 도구 없이 zlib 로 직접 인코딩).
// 그림: 밤하늘 배경 + 큰 별 + 별길(점선 궤적). 모두 오리지널 도형.
import { writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';

const crcTable = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
const crc32 = (buf: Buffer) => {
  let c = 0xffffffff;
  for (const b of buf) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
};
const chunk = (type: string, data: Buffer) => {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
};

/** 5각 별 꼭짓점 (정규화 좌표, 바깥 반경 1) */
const STAR: [number, number][] = Array.from({ length: 10 }, (_, i) => {
  const r = i % 2 === 0 ? 1 : 0.46;
  const a = -Math.PI / 2 + (i * Math.PI) / 5;
  return [Math.cos(a) * r, Math.sin(a) * r];
});

/** 점이 별 다각형 안에 있는가 (짝홀 규칙) */
function inStar(x: number, y: number): boolean {
  let inside = false;
  for (let i = 0, j = STAR.length - 1; i < STAR.length; j = i++) {
    const [xi, yi] = STAR[i];
    const [xj, yj] = STAR[j];
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

function png(size: number, maskable: boolean): Buffer {
  const raw = Buffer.alloc((size * 4 + 1) * size);
  const pad = maskable ? 0.2 : 0.08;
  for (let y = 0; y < size; y++) {
    raw[y * (size * 4 + 1)] = 0;
    for (let x = 0; x < size; x++) {
      const u = x / size;
      const v = y / size;
      // 세로 그라데이션 배경
      let rgb = [Math.round(0x2a * (1 - v) + 0x0f * v), Math.round(0x1f * (1 - v) + 0x0c * v), Math.round(0x66 * (1 - v) + 0x24 * v)];
      // 별길: 왼쪽 아래 → 오른쪽 위 곡선 점선
      const pathY = 0.85 - 0.6 * u - 0.15 * Math.sin(u * Math.PI);
      if (Math.abs(v - pathY) < 0.018 && Math.floor(u * 14) % 2 === 0 && u > pad && u < 1 - pad) rgb = [0x5e, 0xe6, 0xc8];
      // 큰 별
      const sx = (u - 0.5) / (0.5 - pad) / 0.72;
      const sy = (v - 0.53) / (0.5 - pad) / 0.72;
      if (inStar(sx, sy)) {
        const shade = 1 - Math.min(1, Math.hypot(sx + 0.2, sy + 0.25)) * 0.25;
        rgb = [Math.round(0xff * shade), Math.round(0xd5 * shade), Math.round(0x4f * shade)];
        // 눈 두 개 (귀여운 별)
        if (Math.hypot(sx + 0.16, sy - 0.08) < 0.08 || Math.hypot(sx - 0.16, sy - 0.08) < 0.08) rgb = [0x1a, 0x10, 0x30];
      }
      const o = y * (size * 4 + 1) + 1 + x * 4;
      raw[o] = rgb[0];
      raw[o + 1] = rgb[1];
      raw[o + 2] = rgb[2];
      raw[o + 3] = 255;
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

const dir = new URL('../public/icons/', import.meta.url);
mkdirSync(dir, { recursive: true });
writeFileSync(new URL('icon-192.png', dir), png(192, false));
writeFileSync(new URL('icon-512.png', dir), png(512, false));
writeFileSync(new URL('icon-maskable-512.png', dir), png(512, true));
console.log('icons written');
