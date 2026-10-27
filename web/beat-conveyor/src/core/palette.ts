/**
 * 전역 블록 팔레트. 레벨 grid 의 문자('0'~'b')가 이 배열의 인덱스다.
 * glyph 는 색 구분이 어려운 플레이어를 위한 보조 기호(로봇 얼굴/슬롯에 표시).
 */
export interface PaletteColor {
  hex: number;
  css: string;
  glyph: string;
  name: { ko: string; en: string };
}

const c = (hex: number, glyph: string, ko: string, en: string): PaletteColor => ({
  hex,
  css: '#' + hex.toString(16).padStart(6, '0'),
  glyph,
  name: { ko, en },
});

export const PALETTE: readonly PaletteColor[] = [
  c(0xff5a6e, '♥', '코랄', 'Coral'),
  c(0xff9f43, '▲', '오렌지', 'Orange'),
  c(0xffd93d, '★', '옐로', 'Yellow'),
  c(0x8be04e, '♣', '라임', 'Lime'),
  c(0x2ec4b6, '◆', '민트', 'Mint'),
  c(0x4cc9f0, '●', '스카이', 'Sky'),
  c(0x4361ee, '■', '블루', 'Blue'),
  c(0x9d4edd, '♪', '퍼플', 'Purple'),
  c(0xff70c8, '✿', '핑크', 'Pink'),
  c(0xf5f3ff, '○', '화이트', 'White'),
  c(0xb07a4f, '▼', '브라운', 'Brown'),
  c(0x8d8aa8, '✚', '그레이', 'Gray'),
];

export const EMPTY_CHAR = '.';

export function charToColor(ch: string): number {
  if (ch === EMPTY_CHAR) return -1;
  const v = parseInt(ch, 36);
  return Number.isNaN(v) || v >= PALETTE.length ? -2 : v;
}

export function colorToChar(color: number): string {
  return color < 0 ? EMPTY_CHAR : color.toString(36);
}
