/**
 * 레벨업 선택지 뽑기 (순수 함수). 가챠가 아니라 '이번 레벨업에 고를 수 있는 강화 후보'를
 * 시드 RNG 로 섞어 보여 주는 것이며, 유료 재화와 무관하다.
 */
import type { Rng } from './rng';
import { WEAPONS, WEAPON_IDS, WEAPON_MAX_LEVEL, MAX_WEAPON_SLOTS, type WeaponId } from '../data/weapons';
import { PASSIVE_IDS, PASSIVE_MAX_LEVEL, MAX_PASSIVE_SLOTS, type PassiveId } from '../data/passives';

export type Choice =
  | { type: 'weapon'; id: WeaponId; level: number }
  | { type: 'passive'; id: PassiveId; level: number }
  | { type: 'evolve'; id: WeaponId }
  | { type: 'heal' }
  | { type: 'shards' };

export interface Loadout {
  weapons: Partial<Record<WeaponId, number>>;
  passives: Partial<Record<PassiveId, number>>;
  /** 이미 진화한 무기 */
  evolved?: WeaponId[];
}

export const choiceKey = (c: Choice) => (c.type === 'weapon' || c.type === 'passive' || c.type === 'evolve' ? `${c.type}:${c.id}` : c.type);

/** 지금 진화할 수 있는 무기 (Lv5 + 짝 패시브 보유 + 아직 진화 전) */
export function evolvable(lo: Loadout): WeaponId[] {
  return WEAPON_IDS.filter((id) => {
    const evo = WEAPONS[id].evolution;
    return !!evo && (lo.weapons[id] ?? 0) >= WEAPON_MAX_LEVEL && !!lo.passives[evo.with] && !(lo.evolved ?? []).includes(id);
  });
}

/** 지금 고를 수 있는 모든 후보 (다음 레벨 기준) */
export function candidates(lo: Loadout): Choice[] {
  const out: Choice[] = [];
  const wCount = Object.keys(lo.weapons).length;
  const pCount = Object.keys(lo.passives).length;
  for (const id of WEAPON_IDS) {
    const lv = lo.weapons[id] ?? 0;
    if (lv >= WEAPON_MAX_LEVEL) continue;
    if (lv === 0 && wCount >= MAX_WEAPON_SLOTS) continue;
    out.push({ type: 'weapon', id, level: lv + 1 });
  }
  for (const id of PASSIVE_IDS) {
    const lv = lo.passives[id] ?? 0;
    if (lv >= PASSIVE_MAX_LEVEL) continue;
    if (lv === 0 && pCount >= MAX_PASSIVE_SLOTS) continue;
    out.push({ type: 'passive', id, level: lv + 1 });
  }
  return out;
}

/**
 * n 개의 서로 다른 선택지를 뽑는다.
 * - 진화할 수 있는 무기가 있으면 진화 카드가 맨 앞에 반드시 들어간다 (플레이어가 놓치지 않게).
 * - 이미 가진 것의 강화는 가중치 1.4, 새 항목은 1.
 * - 무기가 1개뿐이면 새 무기 하나는 반드시 포함 (초반 재미 보장).
 * - 후보가 모자라면 회복/별조각으로 채운다.
 */
export function rollChoices(rng: Rng, lo: Loadout, n: number): Choice[] {
  const pool = candidates(lo);
  const picked: Choice[] = evolvable(lo).slice(0, n).map((id) => ({ type: 'evolve', id }) as Choice);
  const take = (i: number) => {
    picked.push(pool[i]);
    pool.splice(i, 1);
  };
  if (Object.keys(lo.weapons).length < 2) {
    const newW = pool.map((c, i) => (c.type === 'weapon' && c.level === 1 ? i : -1)).filter((i) => i >= 0);
    if (newW.length) take(newW[Math.floor(rng.next() * newW.length)]);
  }
  while (picked.length < n && pool.length) {
    const w = pool.map((c) => ((c.type === 'weapon' || c.type === 'passive') && c.level > 1 ? 1.4 : 1));
    take(rng.weighted(w));
  }
  const fillers: Choice[] = [{ type: 'heal' }, { type: 'shards' }];
  for (const f of fillers) if (picked.length < n) picked.push(f);
  return picked;
}
