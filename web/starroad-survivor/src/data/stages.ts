/**
 * 스테이지(맵). 스테이지마다 웨이브·무리·보스·배경·보상 배율이 다르다.
 * 스테이지 2 는 스테이지 1 을 한 번 완주하면 열린다.
 */
import type { StringKey } from '../core/i18n';
import { BOSS_EVENTS, ROOFTOP_BOSSES, ROOFTOP_SWARMS, ROOFTOP_WAVES, SWARMS, WAVES, type BossEvent, type SwarmEvent, type WaveSegment } from './waves';

export type StageId = 'street' | 'rooftop';
export const STAGE_IDS: StageId[] = ['street', 'rooftop'];

export interface StageDef {
  id: StageId;
  nameKey: StringKey;
  descKey: StringKey;
  waves: WaveSegment[];
  swarms: SwarmEvent[];
  bosses: BossEvent[];
  /** 런 보상 배율 */
  rewardMult: number;
  /** 배경 텍스처 키 (먼 층) */
  bgFar: string;
  bgColor: number;
  /** 이 스테이지를 열려면 먼저 완주해야 하는 스테이지 */
  requires: StageId | null;
}

export const STAGES: Record<StageId, StageDef> = {
  street: {
    id: 'street', nameKey: 'stage.street.name', descKey: 'stage.street.desc',
    waves: WAVES, swarms: SWARMS, bosses: BOSS_EVENTS, rewardMult: 1, bgFar: 'stars_bg2', bgColor: 0x0f0c24, requires: null,
  },
  rooftop: {
    id: 'rooftop', nameKey: 'stage.rooftop.name', descKey: 'stage.rooftop.desc',
    waves: ROOFTOP_WAVES, swarms: ROOFTOP_SWARMS, bosses: ROOFTOP_BOSSES, rewardMult: 1.3, bgFar: 'aurora_bg2', bgColor: 0x07161f, requires: 'street',
  },
};

export function stageUnlocked(id: StageId, cleared: readonly StageId[]): boolean {
  const req = STAGES[id].requires;
  return req === null || cleared.includes(req);
}
