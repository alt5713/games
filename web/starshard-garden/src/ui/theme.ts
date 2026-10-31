/**
 * Design tokens: every colour the game draws comes from here (canvas, CSS variables,
 * share card, Momo). Star-shard colours are the same in every theme for readability
 * and were picked so all five stay apart with protan/deutan/tritan colour vision
 * (checked in tests/palette.test.ts); each colour also has its own glyph shape.
 */
import { mix, rgba } from './color';

/** Shared base palette (night garden). */
export const PALETTE = {
  night900: '#0d0b2b',
  night800: '#14123a',
  night700: '#2a1f5c',
  night600: '#3a2a78',
  /** Deep violet used for outlines, glyph ink and shading. */
  ink900: '#2a1846',
  ink: '#f4f1ff',
  inkDim: '#c9c2ef',
  starlight: '#fffbe6',
  spark: '#fff6c8',
  glowGold: '#fff3b0',
  gold: '#ffd98a',
  goldDeep: '#ffc36e',
  goldInk: '#3b2a10',
  blush: '#ffd1e3',
  pink: '#ff9fbf',
  pinkDeep: '#ff8fb4',
  pinkInk: '#4a1430',
  moon: '#fff8d6',
  white: '#ffffff',
} as const;

/** The five star-shard colours (index 0 unused = empty). 1 장미 · 2 호박 · 3 민트 · 4 하늘 · 5 라벤더. */
export const GEM: readonly string[] = ['', '#f07487', '#f8b03f', '#86f5c8', '#9cc6f2', '#b47af0'];
/** Shaded edge of each shard (derived, so the pair always matches). */
export const GEM_DARK: readonly string[] = GEM.map((c) => (c ? mix(c, PALETTE.ink900, 0.38) : ''));
/** Highlight of each shard. */
export const GEM_LIGHT: readonly string[] = GEM.map((c) => (c ? mix(c, PALETTE.white, 0.55) : ''));
/** Glyph ink drawn on top of a shard (colour-blind aid). */
export const GLYPH_INK = rgba(PALETTE.ink900, 0.62);

/** Momo's colours (original character). */
export const MOMO = {
  shadow: 'rgba(0,0,0,0.22)',
  feet: '#8a5a44',
  bodyLight: '#fffaf0',
  bodyDark: '#f2dcc0',
  apron: '#7f6fd6',
  apronStar: '#ffe28a',
  can: '#9cc6f2',
  cap: '#5fbf8a',
  capStem: '#3f9a6b',
  leaf: '#7fd9a6',
  cheek: '#ffb3c7',
  face: '#3a2a48',
  eyeShine: '#ffffff',
  wowEye: '#ffd24d',
  tear: '#9cc6f2',
  zzz: '#e8e2ff',
  bubble: 'rgba(255,253,245,0.95)',
} as const;

/** Effect colours (floating text, particles). */
export const FX = {
  scoreText: PALETTE.glowGold,
  smallScoreText: PALETTE.white,
  labelText: PALETTE.blush,
  textOutline: rgba(PALETTE.night900, 0.85),
  spark: PALETTE.spark,
  sparkAlt: PALETTE.blush,
  flowerCenter: PALETTE.spark,
  constellationLine: PALETTE.glowGold,
  rescue: PALETTE.glowGold,
  finger: PALETTE.white,
} as const;

export type ThemeId = 'night' | 'dawn' | 'aurora';

export interface Theme {
  id: ThemeId;
  skyTop: string;
  skyBottom: string;
  cellEmpty: string;
  cellRim: string;
  ground: string;
  glow: string;
  ui: string;
  /** Panel (overlay screen) background. */
  panel: string;
  panelEdge: string;
}

export const THEMES: Record<ThemeId, Theme> = {
  night: {
    id: 'night', skyTop: PALETTE.night900, skyBottom: PALETTE.night700,
    cellEmpty: 'rgba(255,255,255,0.07)', cellRim: 'rgba(200,190,255,0.22)', ground: 'rgba(10,8,30,0.35)',
    glow: PALETTE.glowGold, ui: PALETTE.ink, panel: 'rgba(28,22,70,0.92)', panelEdge: 'rgba(200,186,255,0.35)',
  },
  dawn: {
    id: 'dawn', skyTop: '#2b1b45', skyBottom: '#c4708a',
    cellEmpty: 'rgba(255,240,245,0.07)', cellRim: 'rgba(255,220,230,0.30)', ground: 'rgba(36,12,44,0.62)',
    glow: '#fff1c9', ui: '#fff6f8', panel: 'rgba(52,26,66,0.92)', panelEdge: 'rgba(255,200,220,0.38)',
  },
  aurora: {
    id: 'aurora', skyTop: '#06202a', skyBottom: '#1f4f5a',
    cellEmpty: 'rgba(220,255,250,0.08)', cellRim: 'rgba(160,255,230,0.25)', ground: 'rgba(2,16,22,0.35)',
    glow: '#d9fff4', ui: '#effffb', panel: 'rgba(10,42,52,0.92)', panelEdge: 'rgba(160,255,230,0.35)',
  },
};

/** CSS custom properties for the overlay UI of a theme (applied on <html>). */
export function cssVars(id: ThemeId): Record<string, string> {
  const th = THEMES[id];
  return {
    '--ink': th.ui,
    '--ink-dim': PALETTE.inkDim,
    '--panel': th.panel,
    '--panel-edge': th.panelEdge,
    '--accent': PALETTE.gold,
    '--accent-deep': PALETTE.goldDeep,
    '--accent-ink': PALETTE.goldInk,
    '--pink': PALETTE.pink,
    '--pink-deep': PALETTE.pinkDeep,
    '--pink-ink': PALETTE.pinkInk,
    '--bg': th.skyTop,
  };
}

/** Two-stop swatch for the theme picker. */
export function themeSwatch(id: ThemeId): string {
  return `${THEMES[id].skyTop}, ${THEMES[id].skyBottom}`;
}
