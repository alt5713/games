import type { StarKind } from '../core/types.ts';

export type StarShape = 'roundStar' | 'crescent' | 'meteor' | 'twin' | 'longStar';

export interface StarLook {
  shape: StarShape;
  color: string;
  edge: string;
  glow: string;
}

export const THEME = {
  id: 'storybook-night',
  sky: {
    topLeft: '#1d264a',
    topRight: '#6d5472',
    mid: '#243562',
    low: '#333c70',
    star: '#fff4d6',
  },
  cloud: { warm: '#8c7975', cool: '#9a8793', alpha: 0.32 },
  lantern: { glow: '#eba03f', paper: '#f2b45c', paperDeep: '#d9822f', frame: '#3a2618', string: '#c9a46a' },
  land: { hillFar: '#2b3466', hillNear: '#232a55', house: '#1c2147', roof: '#3a2f52', window: '#f7c66a' },
  wood: { light: '#c99160', base: '#a8744a', dark: '#7a5236', line: '#3a2618', screw: '#d9c29a' },
  cloth: { base: '#1b1f33', deep: '#171a38', weave: '#2c3358', grid: '#e8c67f', gridAlpha: 0.3, fog: '#9a8793' },
  paper: {
    light: '#f1d9a6',
    base: '#e8c67f',
    shade: '#dbbc89',
    edge: '#a87a45',
    ink: '#3b2412',
    inkSoft: '#5f3f22',
    lavender: '#cbbfe0',
    lavenderEdge: '#8f80b0',
  },
  button: { gold: '#cea25d', goldDeep: '#bb8734', glow: '#ffe3a3' },
  thread: { color: '#ffe08a', outline: '#0d1030', glow: '#ffeeb8' },
  face: '#3b2412',
  danger: '#9c3b2e',
  dewDrop: '#8fd3f0',
  white: '#ffffff',
  black: '#000000',
  shadow: 'rgba(10, 8, 20, 0.45)',
  overlay: 'rgba(17, 20, 46, 0.78)',
} as const;

export const STARS: Record<StarKind, StarLook> = {
  dew: { shape: 'roundStar', color: '#ffd66b', edge: '#8a5a12', glow: '#ffd66b' },
  crescent: { shape: 'crescent', color: '#f6e3a1', edge: '#7d6a2c', glow: '#f6e3a1' },
  meteor: { shape: 'meteor', color: '#f07a4a', edge: '#7a2a12', glow: '#f07a4a' },
  twin: { shape: 'twin', color: '#8fd9b6', edge: '#22604a', glow: '#8fd9b6' },
  polaris: { shape: 'longStar', color: '#f3f0ff', edge: '#5d548f', glow: '#c9bfff' },
};

export const PATTERN_LINE = {
  widthRatio: 0.085,
  outlineRatio: 0.034,
  dashRatio: 0.24,
  gapRatio: 0.08,
  popupSizeRatio: 0.32,
} as const;

export const MOTION = {
  popMs: 260,
  staggerMs: 28,
  patternFadeMs: 280,
  patternStaggerMs: 160,
  popupMs: 1100,
  bloomMs: 420,
} as const;

export function cssVars(): Record<string, string> {
  const t = THEME;
  return {
    '--sky-tl': t.sky.topLeft,
    '--sky-tr': t.sky.topRight,
    '--sky-mid': t.sky.mid,
    '--sky-low': t.sky.low,
    '--sky-star': t.sky.star,
    '--paper-light': t.paper.light,
    '--paper': t.paper.base,
    '--paper-shade': t.paper.shade,
    '--paper-edge': t.paper.edge,
    '--ink': t.paper.ink,
    '--ink-soft': t.paper.inkSoft,
    '--lavender': t.paper.lavender,
    '--lavender-edge': t.paper.lavenderEdge,
    '--gold': t.button.gold,
    '--gold-deep': t.button.goldDeep,
    '--gold-glow': t.button.glow,
    '--thread': t.thread.color,
    '--thread-outline': t.thread.outline,
    '--wood': t.wood.base,
    '--wood-dark': t.wood.dark,
    '--wood-line': t.wood.line,
    '--lantern': t.lantern.glow,
    '--cloth': t.cloth.base,
    '--danger': t.danger,
    '--dew': t.dewDrop,
    '--white': t.white,
    '--shadow': t.shadow,
    '--overlay': t.overlay,
    '--star-dew': STARS.dew.color,
    '--star-meteor': STARS.meteor.color,
    '--star-twin': STARS.twin.color,
  };
}
