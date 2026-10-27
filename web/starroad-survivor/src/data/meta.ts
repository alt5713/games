/**
 * 메타 업그레이드: 런에서 번 별조각으로만 산다 (유료 상품으로는 살 수 없음 → 페이투윈 없음).
 */
import type { StringKey } from '../core/i18n';
import type { PlayerStats } from '../core/stats';

export type MetaId = 'hp' | 'power' | 'speed' | 'magnet' | 'greed' | 'reroll' | 'choice' | 'armor';

export interface MetaDef {
  id: MetaId;
  nameKey: StringKey;
  descKey: StringKey;
  /** 레벨 n → n+1 비용. 길이 = 최대 레벨 */
  costs: number[];
  apply: (s: PlayerStats, level: number) => void;
}

export const META: MetaDef[] = [
  { id: 'hp', nameKey: 'meta.hp.name', descKey: 'meta.hp.desc', costs: [60, 120, 200, 320, 480], apply: (s, l) => void (s.maxHp += 10 * l) },
  { id: 'power', nameKey: 'meta.power.name', descKey: 'meta.power.desc', costs: [80, 160, 260, 400, 600], apply: (s, l) => void (s.might *= 1 + 0.05 * l) },
  { id: 'speed', nameKey: 'meta.speed.name', descKey: 'meta.speed.desc', costs: [60, 120, 200, 300, 450], apply: (s, l) => void (s.speed *= 1 + 0.04 * l) },
  { id: 'magnet', nameKey: 'meta.magnet.name', descKey: 'meta.magnet.desc', costs: [50, 110, 200], apply: (s, l) => void (s.magnet *= 1 + 0.12 * l) },
  { id: 'greed', nameKey: 'meta.greed.name', descKey: 'meta.greed.desc', costs: [100, 200, 320, 480, 700], apply: (s, l) => void (s.goldMult += 0.1 * l) },
  { id: 'armor', nameKey: 'meta.armor.name', descKey: 'meta.armor.desc', costs: [200, 450, 800], apply: (s, l) => void (s.armor += l) },
  { id: 'reroll', nameKey: 'meta.reroll.name', descKey: 'meta.reroll.desc', costs: [150, 400], apply: (s, l) => void (s.rerolls += l) },
  { id: 'choice', nameKey: 'meta.choice.name', descKey: 'meta.choice.desc', costs: [900], apply: (s, l) => void (s.choices += l) },
];

export const META_IDS = META.map((m) => m.id);

export function metaDef(id: MetaId): MetaDef {
  return META.find((m) => m.id === id)!;
}

export function metaMax(id: MetaId): number {
  return metaDef(id).costs.length;
}

/** 다음 레벨 비용. 최대면 null */
export function metaCost(id: MetaId, level: number): number | null {
  const c = metaDef(id).costs;
  return level >= c.length ? null : c[level];
}
