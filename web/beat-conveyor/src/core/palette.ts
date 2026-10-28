/**
 * 전역 블록 팔레트. 레벨 grid 의 문자('0'~'b')가 이 배열의 인덱스다.
 * glyph 는 색 구분이 어려운 플레이어를 위한 보조 기호(설정 '색 기호 표시' → 로봇 숫자 앞 + 블록 위).
 * 색값은 Phase 8 에서 색약 시뮬레이션(적록·청황) 기준 최소 ΔE 가 5.6 → 9.9 가 되도록 밝기를 벌려 조정했다 (tests/unit/a11y.test.ts).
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
  c(0xf08a1c, '▲', '오렌지', 'Orange'),
  c(0xffd93d, '★', '옐로', 'Yellow'),
  c(0xa8e86a, '♣', '라임', 'Lime'),
  c(0x159a8c, '◆', '민트', 'Mint'),
  c(0x7fd6ff, '●', '스카이', 'Sky'),
  c(0x2c3fc0, '■', '블루', 'Blue'),
  c(0xb77af0, '♪', '퍼플', 'Purple'),
  c(0xff8fd6, '✿', '핑크', 'Pink'),
  c(0xf5f3ff, '○', '화이트', 'White'),
  c(0x7d5233, '▼', '브라운', 'Brown'),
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
