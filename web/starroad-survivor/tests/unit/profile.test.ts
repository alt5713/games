import { describe, expect, it } from 'vitest';
import { defaultSave } from '../../src/core/save';
import { applyRunResult, buyMeta, selectCharacter, setCostume, unlockCharacter, COSTUME_PACK_ID } from '../../src/core/profile';
import { computeReward } from '../../src/core/rewards';

describe('프로필 규칙', () => {
  it('메타 구매: 비용 차감·레벨 증가·최대에서 멈춤·돈 부족 거절', () => {
    const s = defaultSave(0);
    expect(buyMeta(s, 'choice')).toBe(false);
    s.shards = 2000;
    expect(buyMeta(s, 'choice')).toBe(true);
    expect(s.shards).toBe(1100);
    expect(buyMeta(s, 'choice')).toBe(false);
    expect(s.meta.choice).toBe(1);
  });
  it('캐릭터 영입·선택', () => {
    const s = defaultSave(0);
    expect(selectCharacter(s, 'harang')).toBe(false);
    expect(unlockCharacter(s, 'harang')).toBe(false);
    s.shards = 300;
    expect(unlockCharacter(s, 'harang')).toBe(true);
    expect(s.shards).toBe(0);
    expect(unlockCharacter(s, 'harang')).toBe(false);
    expect(selectCharacter(s, 'harang')).toBe(true);
    expect(s.selected).toBe('harang');
  });
  it('코스튬은 팩이 있어야 (외형만)', () => {
    const s = defaultSave(0);
    expect(setCostume(s, 'lumi', 2)).toBe(false);
    expect(setCostume(s, 'lumi', 0)).toBe(true);
    s.purchases.push(COSTUME_PACK_ID);
    expect(setCostume(s, 'lumi', 2)).toBe(true);
    expect(setCostume(s, 'lumi', 4)).toBe(false);
  });
  it('런 결과 반영: 별조각·통계·최고 기록', () => {
    const s = defaultSave(0);
    const sum = { won: false, time: 120, level: 9, kills: 400, bossesDefeated: 0, bonusShards: 0, stage: 'street' as const, evolutions: 0 };
    const r = computeReward(sum, 1);
    expect(applyRunResult(s, sum, r).newBest).toBe(true);
    expect(s.shards).toBe(r.total);
    expect(s.best).toEqual({ time: 120, kills: 400, level: 9 });
    const sum2 = { ...sum, time: 100, kills: 500, won: false };
    expect(applyRunResult(s, sum2, computeReward(sum2, 1)).newBest).toBe(false);
    expect(s.best.kills).toBe(500);
    expect(s.stats.runs).toBe(2);
  });
});
