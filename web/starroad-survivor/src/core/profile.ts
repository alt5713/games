/** 저장 데이터에 대한 게임 규칙 (구매·영입·런 결과 반영). 모두 순수 로직이라 테스트한다. */
import type { SaveData } from './save';
import type { RunReward, RunSummary } from './rewards';
import { metaCost, type MetaId } from '../data/meta';
import { getCharacter, type CharacterId } from '../data/characters';
import { stageUnlocked, type StageId } from '../data/stages';

export function buyMeta(s: SaveData, id: MetaId): boolean {
  const cost = metaCost(id, s.meta[id]);
  if (cost === null || s.shards < cost) return false;
  s.shards -= cost;
  s.meta[id]++;
  return true;
}

export function unlockCharacter(s: SaveData, id: CharacterId): boolean {
  if (s.unlocked.includes(id)) return false;
  const cost = getCharacter(id).unlockCost;
  if (s.shards < cost) return false;
  s.shards -= cost;
  s.unlocked.push(id);
  return true;
}

export function selectCharacter(s: SaveData, id: CharacterId): boolean {
  if (!s.unlocked.includes(id)) return false;
  s.selected = id;
  return true;
}

/** 스테이지 선택 (열린 스테이지만) */
export function selectStage(s: SaveData, id: StageId): boolean {
  if (!stageUnlocked(id, s.stage.cleared)) return false;
  s.stage.selected = id;
  return true;
}

export const COSTUME_PACK_ID = 'starroad.survivor.costume_pack';
export const REMOVE_ADS_ID = 'starroad.survivor.remove_ads';

export function ownsCostumes(s: SaveData): boolean {
  return s.purchases.includes(COSTUME_PACK_ID);
}

/** 코스튬 선택 (0 = 기본은 항상 가능, 1..3 은 코스튬 팩 필요) */
export function setCostume(s: SaveData, id: CharacterId, costume: number): boolean {
  if (costume < 0 || costume > 3) return false;
  if (costume > 0 && !ownsCostumes(s)) return false;
  s.costume[id] = costume;
  return true;
}

export interface ApplyResult {
  newBest: boolean;
}

export function applyRunResult(s: SaveData, sum: RunSummary, reward: RunReward): ApplyResult {
  s.shards += reward.total;
  s.stats.runs++;
  if (sum.won) s.stats.wins++;
  s.stats.totalKills += sum.kills;
  s.stats.totalShards += reward.total;
  const newBest = sum.time > s.best.time || (sum.time === s.best.time && sum.kills > s.best.kills);
  if (sum.time > s.best.time) s.best.time = sum.time;
  if (sum.kills > s.best.kills) s.best.kills = sum.kills;
  if (sum.level > s.best.level) s.best.level = sum.level;
  if (sum.won && !s.stage.cleared.includes(sum.stage)) s.stage.cleared.push(sum.stage);
  return { newBest };
}
