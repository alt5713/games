/** 픽셀아트 → 레벨 그리드 변환 연산 (패딩, 색 바꾸기, 반전, 배경, 테두리, 2배 확대). */
import { EMPTY_CHAR } from './palette';

export type BgPattern = 'stripes' | 'checker' | 'rings' | 'diagonal';

export type ArtOp =
  | { op: 'pad'; w: number; h: number }
  | { op: 'recolor'; map: Record<string, string> }
  | { op: 'mirror' }
  | { op: 'background'; pattern: BgPattern; colors: [string, string] }
  | { op: 'frame'; colors: [string, string] }
  | { op: 'scale2' };

export function pad(rows: string[], w: number, h: number): string[] {
  const ah = rows.length;
  const aw = rows[0].length;
  if (aw > w || ah > h) throw new Error(`art ${aw}x${ah} larger than ${w}x${h}`);
  const left = Math.floor((w - aw) / 2);
  const top = Math.floor((h - ah) / 2);
  const out: string[] = [];
  for (let y = 0; y < h; y++) {
    const src = rows[y - top];
    out.push(src === undefined ? EMPTY_CHAR.repeat(w) : EMPTY_CHAR.repeat(left) + src + EMPTY_CHAR.repeat(w - aw - left));
  }
  return out;
}

export function recolor(rows: string[], map: Record<string, string>): string[] {
  return rows.map((r) => [...r].map((ch) => map[ch] ?? ch).join(''));
}

export function mirror(rows: string[]): string[] {
  return rows.map((r) => [...r].reverse().join(''));
}

export function background(rows: string[], pattern: BgPattern, [a, b]: [string, string]): string[] {
  const h = rows.length;
  const w = rows[0].length;
  return rows.map((r, y) =>
    [...r]
      .map((ch, x) => {
        if (ch !== EMPTY_CHAR) return ch;
        let alt: boolean;
        switch (pattern) {
          case 'stripes':
            alt = Math.floor(y / 2) % 2 === 1;
            break;
          case 'checker':
            alt = (Math.floor(x / 2) + Math.floor(y / 2)) % 2 === 1;
            break;
          case 'rings':
            alt = Math.min(x, y, w - 1 - x, h - 1 - y) % 4 >= 2;
            break;
          case 'diagonal':
            alt = Math.floor((x + y) / 3) % 2 === 1;
            break;
        }
        return alt ? b : a;
      })
      .join(''),
  );
}

/** 바깥 한 칸 테두리(두 색 번갈아)를 더한다: 크기 +2. */
export function frame(rows: string[], [a, b]: [string, string]): string[] {
  const w = rows[0].length + 2;
  const edge = (y: number) => Array.from({ length: w }, (_, x) => ((x + y) % 2 ? b : a)).join('');
  return [edge(0), ...rows.map((r, i) => ((i + 1) % 2 ? b : a) + r + ((i + w) % 2 ? b : a)), edge(rows.length + 1)];
}

export function scale2(rows: string[]): string[] {
  return rows.flatMap((r) => {
    const s = [...r].map((ch) => ch + ch).join('');
    return [s, s];
  });
}

export function applyOps(rows: string[], ops: ArtOp[]): string[] {
  let r = rows;
  for (const o of ops) {
    switch (o.op) {
      case 'pad':
        r = pad(r, o.w, o.h);
        break;
      case 'recolor':
        r = recolor(r, o.map);
        break;
      case 'mirror':
        r = mirror(r);
        break;
      case 'background':
        r = background(r, o.pattern, o.colors);
        break;
      case 'frame':
        r = frame(r, o.colors);
        break;
      case 'scale2':
        r = scale2(r);
        break;
    }
  }
  return r;
}
