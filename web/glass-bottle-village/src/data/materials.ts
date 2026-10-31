import type { L10n, MaterialId } from '../core/types';

export const MATERIALS: Record<MaterialId, { name: L10n; color: string; icon: string }> = {
  petal: { name: { ko: '꽃잎', en: 'Petal' }, color: '#f6b8c8', icon: '🌸' },
  berry: { name: { ko: '열매', en: 'Berry' }, color: '#e98a8a', icon: '🍓' },
  leaf: { name: { ko: '잎', en: 'Leaf' }, color: '#9fd59a', icon: '🍃' },
  moss: { name: { ko: '이끼', en: 'Moss' }, color: '#86b97a', icon: '🌿' },
  dew: { name: { ko: '이슬', en: 'Dew' }, color: '#a9d8f0', icon: '💧' },
  pebble: { name: { ko: '조약돌', en: 'Pebble' }, color: '#b9b4ad', icon: '🪨' },
  fluff: { name: { ko: '솜털', en: 'Fluff' }, color: '#f3f1ec', icon: '☁️' },
  twig: { name: { ko: '나뭇가지', en: 'Twig' }, color: '#c39a6b', icon: '🪵' },
};

export const MATERIAL_IDS = Object.keys(MATERIALS) as MaterialId[];
export const MATERIAL_CAP = 50;
export const MATERIAL_CAP_EXPANDED = 99;
