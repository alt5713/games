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
  /** Small footnotes (company line, locked stars); still >= 4.5:1 on bg. */
  textFaint: '#958fd0',
  good: 0x4fe3c1,
  bad: 0xff4d6d,
  road: 0x2b2563,
  roadGlow: 0x8f7bff,
};

/** Button fills. White bold labels on these keep >= 3:1 contrast (large-text rule; checked by tests). */
export const BTN = {
  primary: 0x6b4dff,
  pink: 0xc93f7c,
  teal: 0x1d7f6b,
  blue: 0x2a6fbf,
  menu: 0x3d3590,
  warm: 0xb0601a,
  ad: 0x22735c,
  danger: 0x7a2a4c,
};

export const RARITY_COLOR: Record<string, number> = { common: 0x8fa3c7, rare: 0x6fa8ff, epic: 0xd17dff };
export const TIER_COLOR = [0, 0xffffff, 0x7dff9b, 0x6fc3ff, 0xc47dff, 0xffa64d, 0xff5a5a, 0xffe066];

/**
 * Color-blind friendly alternatives (based on the Okabe-Ito palette). Tiers and
 * rarities are also always shown as text/numbers, so color is never the only cue.
 */
export const TIER_COLOR_CB = [0, 0xffffff, 0x56b4e9, 0xf0e442, 0xe69f00, 0x009e73, 0xd55e00, 0xcc79a7];
export const RARITY_COLOR_CB: Record<string, number> = { common: 0xbbbbbb, rare: 0x56b4e9, epic: 0xe69f00 };

let colorblind = false;

export function setColorblind(on: boolean): void {
  colorblind = on;
}

export const tierColor = (tier: number): number => (colorblind ? TIER_COLOR_CB : TIER_COLOR)[tier] ?? 0xffffff;
export const rarityColor = (r: string): number => (colorblind ? RARITY_COLOR_CB : RARITY_COLOR)[r] ?? 0xffffff;
/** Enemy HP bar fill: green/red normally, blue/orange in color-blind mode. */
export const hpColor = (boss: boolean): number => (colorblind ? (boss ? 0xe69f00 : 0x56b4e9) : boss ? 0xff4d6d : 0x7dff9b);
export const hexColor = (c: number): string => '#' + c.toString(16).padStart(6, '0');

/** Minimum touch target in game pixels: ~44 CSS px on a 360px-wide phone (scale 2/3). */
export const MIN_TOUCH = 66;

export function textStyle(size: number, color: string = COLORS.text, bold = false): Phaser.Types.GameObjects.Text.TextStyle {
  return { fontFamily: FONT, fontSize: `${size}px`, color, fontStyle: bold ? 'bold' : 'normal', resolution: 2 };
}
