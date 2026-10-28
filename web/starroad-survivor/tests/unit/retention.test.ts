import { describe, expect, it } from 'vitest';
import {
  ACHIEVEMENTS, DAILY_COUNT, MISSIONS, TUTORIAL_MOVE_PX, TUTORIAL_STEPS, advanceTutorial, claimAchievement, claimMission, claimableCount,
  dayKey, missionDef, newDaily, pickDaily, recordDaily, recordLifetime, refreshDaily, rolloverDaily, skipTutorial,
} from '../../src/core/retention';
import { defaultSave, sanitize, loadSave, writeSave, MemoryStorage } from '../../src/core/save';
import type { RunSummary } from '../../src/core/rewards';
import { World } from '../../src/core/world';
import { TABLES } from '../../src/core/i18n';

const DAY = new Date(2026, 9, 28, 12).getTime();
const run = (p: Partial<RunSummary> = {}): RunSummary => ({ won: false, time: 100, level: 5, kills: 100, bossesDefeated: 0, bonusShards: 0, stage: 'street', evolutions: 0, ...p });

describe('튜토리얼 3단계', () => {
  it('이동 → 보석 → 레벨업 카드 순서로만 진행되고 끝나면 done', () => {
    const t = { step: 0, done: false };
    expect(advanceTutorial(t, { distance: 10, gemsCollected: 5, choicesMade: 1 })).toBe(false); // 이동 전에는 다음 단계로 안 감
    expect(advanceTutorial(t, { distance: TUTORIAL_MOVE_PX, gemsCollected: 0, choicesMade: 0 })).toBe(true);
    expect(t.step).toBe(1);
    advanceTutorial(t, { distance: 999, gemsCollected: 1, choicesMade: 0 });
    expect(t.step).toBe(2);
    advanceTutorial(t, { distance: 999, gemsCollected: 1, choicesMade: 1 });
    expect(t).toEqual({ step: TUTORIAL_STEPS, done: true });
    expect(advanceTutorial(t, { distance: 9999, gemsCollected: 9, choicesMade: 9 })).toBe(false);
  });
  it('World 가 이동 거리·보석·카드 선택 수를 센다', () => {
    const w = new World({ seed: 1, startWeapon: 'bolt' });
    w.spawningEnabled = false;
    w.input = { x: 1, y: 0 };
    for (let i = 0; i < 60; i++) w.step(1 / 60);
    expect(w.distance).toBeCloseTo(w.stats.speed, 0);
    w.dropGem('xp', w.player.x, w.player.y, w.xpNext);
    w.step(1 / 60);
    expect(w.gemsCollected).toBe(1);
    expect(w.state).toBe('levelup');
    w.choose(0);
    expect(w.choicesMade).toBe(1);
  });
  it('건너뛰기, 예전 저장(플레이 기록 있음)은 튜토리얼 완료로', () => {
    const t = { step: 1, done: false };
    skipTutorial(t);
    expect(t.done).toBe(true);
    expect(sanitize({ stats: { runs: 2 } }, DAY).tutorial.done).toBe(true);
    expect(sanitize({}, DAY).tutorial).toEqual({ step: 0, done: false });
  });
});

describe('일일 미션 3개', () => {
  it('날짜로 정해지고(같은 날 같은 미션), 종류가 겹치지 않는다', () => {
    const a = pickDaily('2026-10-28');
    expect(a).toHaveLength(DAILY_COUNT);
    expect(pickDaily('2026-10-28')).toEqual(a);
    expect(new Set(a.map((id) => missionDef(id)!.kind)).size).toBe(3);
    const many = new Set(Array.from({ length: 30 }, (_, i) => pickDaily(`2026-11-${String(i + 1).padStart(2, '0')}`).join()));
    expect(many.size).toBeGreaterThan(10);
  });
  it('런 결과로 진행: 처치·판 수는 누적, 생존·레벨은 최고값. 달성한 것만 돌려준다', () => {
    const d = { day: '2026-10-28', ids: ['kills300', 'survive180', 'runs2'], progress: {}, claimed: [] };
    expect(recordDaily(d, run({ kills: 200, time: 120 }))).toEqual([]);
    expect(recordDaily(d, run({ kills: 150, time: 90 }))).toEqual(['kills300', 'runs2']);
    expect(d.progress).toEqual({ kills300: 300, survive180: 120, runs2: 2 });
    expect(recordDaily(d, run({ time: 200 }))).toEqual(['survive180']);
  });
  it('보상 받기는 달성 후 한 번만, 미션 수 통계', () => {
    const s = defaultSave(DAY);
    s.daily = { day: dayKey(DAY), ids: ['kills300', 'bosses1', 'runs2'], progress: { kills300: 300 }, claimed: [] };
    expect(claimMission(s, 'bosses1')).toBe(0);
    expect(claimableCount(s)).toBe(1);
    expect(claimMission(s, 'kills300')).toBe(40);
    expect(claimMission(s, 'kills300')).toBe(0);
    expect(claimMission(s, 'nope')).toBe(0);
    expect(s.shards).toBe(40);
    expect(s.stats.missionsDone).toBe(1);
  });
  it('날짜가 바뀌면 새 미션, 시계를 되돌리면 그대로', () => {
    const d = newDaily(dayKey(DAY));
    d.progress[d.ids[0]] = 1;
    expect(refreshDaily(d, DAY + 3600_000)).toBe(false);
    expect(refreshDaily(d, DAY - 86400_000 * 3)).toBe(false);
    expect(d.progress[d.ids[0]]).toBe(1);
    expect(refreshDaily(d, DAY + 86400_000)).toBe(true);
    expect(d.day).toBe(dayKey(DAY + 86400_000));
    expect(d.progress).toEqual({});
  });
  it('저장된 날짜가 7일 넘게 미래면 오늘 미션으로 되돌린다 (셀프 리뷰 #3)', () => {
    const d = newDaily('2027-10-28');
    expect(refreshDaily(d, DAY)).toBe(true);
    expect(d.day).toBe(dayKey(DAY));
    const soon = newDaily(dayKey(DAY + 3 * 86_400_000)); // 며칠 정도는 시계 되돌림으로 보고 유지
    expect(refreshDaily(soon, DAY)).toBe(false);
  });
  it('자정을 넘기면 달성했지만 받지 않은 보상은 자동 지급 (셀프 리뷰 #5)', () => {
    const s = defaultSave(DAY);
    s.daily = { day: dayKey(DAY), ids: ['wins1', 'kills300', 'runs2'], progress: { wins1: 1, kills300: 300 }, claimed: ['kills300'] };
    expect(rolloverDaily(s, DAY + 3600_000)).toBe(0); // 같은 날
    expect(rolloverDaily(s, DAY + 86_400_000)).toBe(100);
    expect(s.shards).toBe(100);
    expect(s.daily.claimed).toEqual([]);
    expect(s.daily.day).toBe(dayKey(DAY + 86_400_000));
  });
  it('저장 검증: 모르는 미션·범위 밖 진행값·이상한 날짜를 고친다', () => {
    const v = sanitize({ daily: { day: '2026-10-28', ids: ['kills300', 'ghost'], progress: { kills300: 1e9 }, claimed: ['ghost', 'kills300'] } }, DAY).daily;
    expect(v).toEqual({ day: '2026-10-28', ids: ['kills300'], progress: { kills300: 300 }, claimed: ['kills300'] });
    expect(sanitize({ daily: { day: 'yesterday' } }, DAY).daily.ids).toHaveLength(3);
    const st = new MemoryStorage();
    const s = defaultSave(DAY);
    writeSave(st, s);
    expect(loadSave(st, DAY).data.daily).toEqual(s.daily);
  });
  it('모든 미션 문구가 있다', () => {
    for (const m of MISSIONS) expect(TABLES.en[m.textKey]).toBeTruthy();
  });
});

describe('업적 10개', () => {
  it('10개, ID 중복 없음, 문구 있음', () => {
    expect(ACHIEVEMENTS).toHaveLength(10);
    expect(new Set(ACHIEVEMENTS.map((a) => a.id)).size).toBe(10);
    for (const a of ACHIEVEMENTS) expect(TABLES.ko[a.nameKey] && TABLES.en[a.descKey]).toBeTruthy();
  });
  it('조건 달성 → 한 번만 받기, 누적 통계(보스·진화) 반영', () => {
    const s = defaultSave(DAY);
    expect(claimAchievement(s, 'first_run')).toBe(0);
    s.stats.runs = 1;
    recordLifetime(s, run({ bossesDefeated: 2, evolutions: 1 }));
    expect(s.stats.bosses).toBe(2);
    expect(claimableCount(s)).toBe(3); // 첫 무대·첫 보스·진화
    expect(claimAchievement(s, 'first_run')).toBe(20);
    expect(claimAchievement(s, 'first_run')).toBe(0);
    expect(claimAchievement(s, 'boss_1')).toBe(60);
    expect(claimAchievement(s, 'evolve')).toBe(80);
    expect(s.achievements).toEqual(['first_run', 'boss_1', 'evolve']);
    s.unlocked = ['lumi', 'harang', 'bibi'];
    s.stage.cleared = ['street', 'rooftop'];
    expect(claimAchievement(s, 'all_chars')).toBe(100);
    expect(claimAchievement(s, 'rooftop')).toBe(200);
  });
  it('저장 검증: 업적 목록은 문자열·중복 제거', () => {
    expect(sanitize({ achievements: ['a', 'a', 3, null] }, DAY).achievements).toEqual(['a']);
  });
});
