import type { LocalizedText } from './level';

/** 월드 구성: 레벨 인덱스 범위. (레벨 플랜과 일치하는지 tests/unit/world2.test.ts 가 검사) */
export interface World {
  id: number;
  name: LocalizedText;
  first: number;
  count: number;
}

export const WORLDS: World[] = [
  { id: 1, name: { ko: '네온 스튜디오', en: 'Neon Studio' }, first: 0, count: 40 },
  { id: 2, name: { ko: '비트 공장', en: 'Beat Factory' }, first: 40, count: 10 },
];

export function worldOf(index: number): World {
  return WORLDS.find((w) => index >= w.first && index < w.first + w.count) ?? WORLDS[0];
}
