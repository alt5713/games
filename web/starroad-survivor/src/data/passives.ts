/** 패시브 11종 (폴리싱 P5 에서 3종 추가). 레벨 당 효과가 쌓이며 최대 Lv5. */
import type { StringKey } from '../core/i18n';
import type { PlayerStats } from '../core/stats';

export type PassiveId = 'vitality' | 'swift' | 'power' | 'tempo' | 'reach' | 'encore' | 'magnet' | 'breath' | 'growth' | 'guard' | 'luck';
export const PASSIVE_IDS: PassiveId[] = ['vitality', 'swift', 'power', 'tempo', 'reach', 'encore', 'magnet', 'breath', 'growth', 'guard', 'luck'];

export interface PassiveDef {
  id: PassiveId;
  nameKey: StringKey;
  descKey: StringKey;
  apply: (s: PlayerStats, level: number) => void;
}

export const PASSIVES: Record<PassiveId, PassiveDef> = {
  vitality: { id: 'vitality', nameKey: 'passive.vitality.name', descKey: 'passive.vitality.desc', apply: (s, l) => void (s.maxHp += 20 * l) },
  swift: { id: 'swift', nameKey: 'passive.swift.name', descKey: 'passive.swift.desc', apply: (s, l) => void (s.speed *= 1 + 0.08 * l) },
  power: { id: 'power', nameKey: 'passive.power.name', descKey: 'passive.power.desc', apply: (s, l) => void (s.might *= 1 + 0.1 * l) },
  tempo: { id: 'tempo', nameKey: 'passive.tempo.name', descKey: 'passive.tempo.desc', apply: (s, l) => void (s.haste *= 1 - 0.07 * l) },
  reach: { id: 'reach', nameKey: 'passive.reach.name', descKey: 'passive.reach.desc', apply: (s, l) => void (s.area *= 1 + 0.1 * l) },
  encore: { id: 'encore', nameKey: 'passive.encore.name', descKey: 'passive.encore.desc', apply: (s, l) => void (s.amount += Math.ceil(l / 2)) },
  magnet: { id: 'magnet', nameKey: 'passive.magnet.name', descKey: 'passive.magnet.desc', apply: (s, l) => void (s.magnet *= 1 + 0.3 * l) },
  breath: { id: 'breath', nameKey: 'passive.breath.name', descKey: 'passive.breath.desc', apply: (s, l) => void (s.regen += 0.3 * l) },
  growth: { id: 'growth', nameKey: 'passive.growth.name', descKey: 'passive.growth.desc', apply: (s, l) => void (s.xpMult *= 1 + 0.08 * l) },
  guard: { id: 'guard', nameKey: 'passive.guard.name', descKey: 'passive.guard.desc', apply: (s, l) => void (s.armor += Math.ceil(l / 2)) },
  luck: { id: 'luck', nameKey: 'passive.luck.name', descKey: 'passive.luck.desc', apply: (s, l) => void (s.luck *= 1 + 0.25 * l) },
};

export const PASSIVE_MAX_LEVEL = 5;
export const MAX_PASSIVE_SLOTS = 6;
