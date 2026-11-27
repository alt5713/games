import type { StarKind } from '../core/types.ts';

export const STAR_COLORS: Record<StarKind, number> = {
  dew: 0xbfe9ff,
  crescent: 0xf6d36f,
  meteor: 0xf59a5b,
  twin: 0xf3a3c4,
  polaris: 0xfff6d6,
};

export const STAR_CSS: Record<StarKind, string> = {
  dew: '#bfe9ff',
  crescent: '#f6d36f',
  meteor: '#f59a5b',
  twin: '#f3a3c4',
  polaris: '#fff6d6',
};

export const FABRIC = 0x1b2246;
export const FABRIC_DEEP = 0x141a36;
export const WOOD = 0xb7773f;
export const WOOD_DARK = 0x7d4a22;
export const WOOD_LIGHT = 0xdca46b;
export const LOCK = 0xffd27a;
