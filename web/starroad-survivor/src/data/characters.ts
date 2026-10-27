/**
 * 오리지널 캐릭터 3종. 이름·외형 모두 이 게임을 위해 새로 만든 것이며 실존 인물과 무관하다.
 * 코스튬은 외형(색상)만 바꾸며 능력치에 영향을 주지 않는다.
 */
import type { StringKey } from '../core/i18n';
import type { PlayerStats } from '../core/stats';
import type { WeaponId } from './weapons';

export type CharacterId = 'lumi' | 'harang' | 'bibi';

export interface Palette {
  body: number;
  accent: number;
  hair: number;
  skin: number;
}

export interface CharacterDef {
  id: CharacterId;
  nameKey: StringKey;
  descKey: StringKey;
  startWeapon: WeaponId;
  /** 영입 비용 (별조각). 0 이면 처음부터 사용 가능 */
  unlockCost: number;
  /** 기본 능력치에 더하거나 곱하는 보정 */
  mods: (s: PlayerStats) => void;
  /** 0 = 기본 의상, 1..3 = 코스튬 팩 */
  palettes: Palette[];
  /** 머리 장식 모양 */
  ornament: 'star' | 'band' | 'bow';
}

export const CHARACTERS: CharacterDef[] = [
  {
    id: 'lumi',
    nameKey: 'char.lumi.name',
    descKey: 'char.lumi.desc',
    startWeapon: 'bolt',
    unlockCost: 0,
    mods: () => {},
    ornament: 'star',
    palettes: [
      { body: 0xffc94d, accent: 0xff6fa5, hair: 0x6b4a2b, skin: 0xffe0c7 },
      { body: 0x8fd3ff, accent: 0xffffff, hair: 0x3b2f5c, skin: 0xffe0c7 },
      { body: 0xff8a65, accent: 0xffe082, hair: 0x2d2a2a, skin: 0xf3c9a8 },
      { body: 0xb388ff, accent: 0x69f0ae, hair: 0xf5f5f5, skin: 0xffe0c7 },
    ],
  },
  {
    id: 'harang',
    nameKey: 'char.harang.name',
    descKey: 'char.harang.desc',
    startWeapon: 'orbit',
    unlockCost: 300,
    mods: (s) => {
      s.maxHp += 40;
      s.speed *= 0.92;
    },
    ornament: 'band',
    palettes: [
      { body: 0x4a7bd1, accent: 0xffd166, hair: 0x1f1f2e, skin: 0xf1c7a3 },
      { body: 0x2e7d32, accent: 0xffffff, hair: 0x4e342e, skin: 0xf1c7a3 },
      { body: 0xd84315, accent: 0x212121, hair: 0x1f1f2e, skin: 0xe0b08a },
      { body: 0x37474f, accent: 0x18ffff, hair: 0xeceff1, skin: 0xf1c7a3 },
    ],
  },
  {
    id: 'bibi',
    nameKey: 'char.bibi.name',
    descKey: 'char.bibi.desc',
    startWeapon: 'ribbon',
    unlockCost: 600,
    mods: (s) => {
      s.maxHp -= 20;
      s.speed *= 1.15;
      s.area *= 1.1;
    },
    ornament: 'bow',
    palettes: [
      { body: 0x5ee6c8, accent: 0x9b5de5, hair: 0xff9ecb, skin: 0xffe3d0 },
      { body: 0xff5c8a, accent: 0xfff176, hair: 0x263238, skin: 0xffe3d0 },
      { body: 0xfafafa, accent: 0x40c4ff, hair: 0x5d4037, skin: 0xf5c6a5 },
      { body: 0x212121, accent: 0xff4081, hair: 0xb2ebf2, skin: 0xffe3d0 },
    ],
  },
];

export function getCharacter(id: CharacterId): CharacterDef {
  return CHARACTERS.find((c) => c.id === id) ?? CHARACTERS[0];
}
