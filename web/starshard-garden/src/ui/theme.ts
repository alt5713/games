/** Visual themes (cosmetic only). Star-shard colours stay the same in every theme for readability. */
export type ThemeId = 'night' | 'dawn' | 'aurora';

export interface Theme {
  id: ThemeId;
  skyTop: string;
  skyBottom: string;
  cellEmpty: string;
  cellRim: string;
  glow: string;
  ui: string;
}

export const THEMES: Record<ThemeId, Theme> = {
  night: { id: 'night', skyTop: '#0d0b2b', skyBottom: '#2a1f5c', cellEmpty: 'rgba(255,255,255,0.07)', cellRim: 'rgba(200,190,255,0.22)', glow: '#fff3b0', ui: '#f4f1ff' },
  dawn: { id: 'dawn', skyTop: '#2b1b45', skyBottom: '#c4708a', cellEmpty: 'rgba(255,240,245,0.10)', cellRim: 'rgba(255,220,230,0.30)', glow: '#fff1c9', ui: '#fff6f8' },
  aurora: { id: 'aurora', skyTop: '#06202a', skyBottom: '#1f4f5a', cellEmpty: 'rgba(220,255,250,0.08)', cellRim: 'rgba(160,255,230,0.25)', glow: '#d9fff4', ui: '#effffb' },
};

/** Pastel gem colours for shard colours 1..5 (index 0 unused). */
export const GEM = ['', '#ff9fbf', '#ffcf8a', '#93e6bd', '#93cdff', '#c6adff'];
export const GEM_DARK = ['', '#c9577f', '#c98a3c', '#3fa979', '#3e8ccc', '#7d5fd1'];
