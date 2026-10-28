import { describe, expect, it } from 'vitest';
import { World } from '../../src/core/world';
import { RUN_DURATION } from '../../src/data/waves';
import { computeReward, summarize } from '../../src/core/rewards';
import { applyRunResult } from '../../src/core/profile';
import { defaultSave } from '../../src/core/save';

/** Phase 3: 부활·결과·레벨업 엣지 케이스 */
function quiet(seed = 1) {
  const w = new World({ seed, startWeapon: 'bolt' });
  w.spawningEnabled = false;
  return w;
}

describe('부활 엣지 케이스', () => {
  it('5:00 직전에 죽고 부활하면 곧바로 완주(won)', () => {
    const w = quiet();
    w.time = RUN_DURATION - 0.01;
    w.player.hp = 0;
    w.step(1 / 60);
    expect(w.state).toBe('dead');
    expect(w.revive()).toBe(true);
    w.step(1 / 60);
    expect(w.state).toBe('won');
    expect(w.time).toBe(RUN_DURATION);
  });

  it('레벨업이 쌓인 채 죽어도 부활하면 레벨업 선택이 이어진다', () => {
    const w = quiet();
    w.addXp(w.xpNext * 3); // 여러 레벨이 대기열에
    w.player.hp = 0;
    w.step(1 / 60);
    expect(w.state).toBe('dead');
    const queued = w.levelQueue.length;
    expect(queued).toBeGreaterThan(0);
    expect(w.revive()).toBe(true);
    w.step(1 / 60);
    expect(w.state).toBe('levelup');
    expect(w.choices).not.toBeNull();
    expect(w.choose(0)).toBe(true);
    expect(w.levelQueue.length).toBe(queued - 1);
  });

  it('부활은 dead 에서만, 런당 1회. 완주·진행 중에는 무시', () => {
    const w = quiet();
    expect(w.revive()).toBe(false);
    w.state = 'won';
    expect(w.revive()).toBe(false);
    w.state = 'playing';
    w.player.hp = 0;
    w.step(1 / 60);
    expect(w.revive()).toBe(true);
    w.player.invuln = 0;
    w.player.hp = 0;
    w.step(1 / 60);
    expect(w.revive()).toBe(false);
    expect(w.state).toBe('dead');
  });

  it('부활 무적 시간 동안은 접촉·탄 피해를 받지 않는다', () => {
    const w = quiet();
    w.player.hp = 0;
    w.step(1 / 60);
    w.revive();
    const hp = w.player.hp;
    w.spawnEnemy('thick', 0, 0);
    w.fireShot(0, 0, 0, 0, 50);
    for (let i = 0; i < 60; i++) w.step(1 / 60);
    expect(w.player.hp).toBeGreaterThanOrEqual(hp);
  });

  it('레벨업 선택 중 포기해도 dead 로 끝나고 선택은 더 받지 않는다', () => {
    const w = quiet();
    w.addXp(w.xpNext);
    w.step(1 / 60);
    expect(w.state).toBe('levelup');
    w.giveUp();
    expect(w.state).toBe('dead');
    expect(w.choose(0)).toBe(false);
  });

  it('레벨업 대기 중에는 시간이 흐르지 않는다 (탭 전환·회전으로 모달이 오래 떠 있어도)', () => {
    const w = quiet();
    w.addXp(w.xpNext);
    w.step(1 / 60);
    const t = w.time;
    for (let i = 0; i < 600; i++) w.step(1 / 60);
    expect(w.time).toBe(t);
  });
});

describe('결과 엣지 케이스', () => {
  it('완주 직후 결과: 시간은 300초로 잘리고 보상은 한 번만 반영', () => {
    const w = quiet();
    w.time = RUN_DURATION + 5;
    w.state = 'won';
    const s = summarize(w);
    expect(s.time).toBe(RUN_DURATION);
    const r = computeReward(s, 1);
    expect(r.time).toBe(30); // 300초 / 10 상한
    const save = defaultSave(0);
    applyRunResult(save, s, r);
    expect(save.best.time).toBe(300);
    expect(save.stats.wins).toBe(1);
  });

  it('0초 사망(포기)도 보상 0 이상, 통계 반영', () => {
    const w = quiet();
    w.giveUp();
    const s = summarize(w);
    const r = computeReward(s, 1.5);
    expect(r.total).toBe(0);
    const save = defaultSave(0);
    applyRunResult(save, s, r);
    expect(save.stats.runs).toBe(1);
    expect(save.shards).toBe(0);
  });
});
