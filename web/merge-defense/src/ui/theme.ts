export const W = 540;
export const H = 960;
export const CELL = 72;
export const BOARD_X = (W - 7 * CELL) / 2;
export const BOARD_Y = 128;

export const FONT = 'system-ui, -apple-system, "Apple SD Gothic Neo", "Noto Sans KR", "Malgun Gothic", sans-serif';

export const COLORS = {
  bg: 0x120f2e,
  bgDeep: 0x0b0920,
  panel: 0x1e1a4a,
  panelLight: 0x2d2870,
  accent: 0xffd166,
  accent2: 0xff5fa2,
  text: '#f4f1ff',
  textDim: '#a9a3d9',
  good: 0x4fe3c1,
  bad: 0xff4d6d,
  road: 0x2b2563,
  roadGlow: 0x8f7bff,
};

export const RARITY_COLOR: Record<string, number> = { common: 0x8fa3c7, rare: 0x6fa8ff, epic: 0xd17dff };
export const TIER_COLOR = [0, 0xffffff, 0x7dff9b, 0x6fc3ff, 0xc47dff, 0xffa64d, 0xff5a5a, 0xffe066];

export function textStyle(size: number, color: string = COLORS.text, bold = false): Phaser.Types.GameObjects.Text.TextStyle {
  return { fontFamily: FONT, fontSize: `${size}px`, color, fontStyle: bold ? 'bold' : 'normal', resolution: 2 };
}
