/** 캐릭터 + 메타 업그레이드 → 런 시작 능력치 */
import { baseStats, type PlayerStats } from './stats';
import { getCharacter, type CharacterId } from '../data/characters';
import { META, type MetaId } from '../data/meta';

export function buildStats(character: CharacterId, meta: Partial<Record<MetaId, number>>): PlayerStats {
  const s = baseStats();
  getCharacter(character).mods(s);
  for (const m of META) {
    const lv = Math.max(0, Math.min(m.costs.length, Math.floor(meta[m.id] ?? 0)));
    if (lv) m.apply(s, lv);
  }
  return s;
}
