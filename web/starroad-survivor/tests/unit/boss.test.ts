import { describe, expect, it } from 'vitest';
import { World } from '../../src/core/world';
import { BOSS_EVENTS } from '../../src/data/waves';
import { computeReward, summarize, REWARD } from '../../src/core/rewards';

function quiet(seed = 1) {
  const w = new World({ seed });
  w.spawningEnabled = false;
  return w;
}

describe('보스', () => {
  it('정해진 시각에 2종이 등장 (스폰을 꺼도)', () => {
    const w = quiet();
    w.god = true;
    const seen: string[] = [];
    for (let i = 0; i < 60 * 290; i++) {
      w.step(1 / 60);
      for (const e of w.drainEvents()) if (e.type === 'bossSpawn') seen.push(w.enemies.items.find((x) => x.boss && x.kindIndex === e.v)!.kind);
    }
    expect(seen).toEqual(BOSS_EVENTS.map((b) => b.kind));
    expect(w.bossesSpawned).toBe(2);
  });

  it('잡음 왕관: 추적 → 예고(정지) → 돌진 순환', () => {
    const w = quiet();
    w.god = true;
    const b = w.spawnEnemy('crown', 400, 0)!;
    const states = new Set<number>();
    let stoppedDuringTelegraph = true;
    for (let i = 0; i < 60 * 6; i++) {
      const x0 = b.x;
      const st = b.aiState;
      w.step(1 / 60);
      states.add(b.aiState);
      if (st === 1 && b.aiState === 1 && Math.abs(b.x - x0) > 3) stoppedDuringTelegraph = false;
    }
    expect([...states].sort()).toEqual([0, 1, 2]);
    expect(stoppedDuringTelegraph).toBe(true);
  });

  it('잡음 왕관 분노: 체력 절반 이하에서 돌진 후 탄막', () => {
    const w = quiet();
    w.god = true;
    const b = w.spawnEnemy('crown', 400, 0)!;
    b.hp = b.maxHp * 0.4;
    for (let i = 0; i < 60 * 5 && w.shots.count === 0; i++) w.step(1 / 60);
    expect(w.shots.count).toBe(8);
  });

  it('침묵 지휘자: 원형 탄막과 소환', () => {
    const w = quiet();
    w.god = true;
    w.spawnEnemy('conductor', 300, 0);
    for (let i = 0; i < 60 * 3.1; i++) w.step(1 / 60);
    expect(w.shots.count).toBe(12);
    for (let i = 0; i < 60 * 6.1; i++) w.step(1 / 60);
    expect(w.enemies.items.slice(0, w.enemies.count).filter((e) => e.kind === 'wing').length).toBe(6);
  });

  it('적 탄에 맞으면 피해', () => {
    const w = quiet();
    w.fireShot(30, 0, -200, 0, 10);
    const hp = w.player.hp;
    for (let i = 0; i < 20; i++) w.step(1 / 60);
    expect(w.player.hp).toBe(hp - 10);
    expect(w.shots.count).toBe(0);
  });

  it('보스 처치 시 보물 상자와 큰 경험치를 떨어뜨린다', () => {
    const w = quiet();
    w.god = true;
    const b = w.spawnEnemy('crown', 300, 0)!;
    w.damageEnemy(b, 1e9);
    expect(w.bossesDefeated).toBe(1);
    const kinds = w.gems.items.slice(0, w.gems.count).map((g) => g.kind);
    expect(kinds).toContain('chest');
    expect(kinds.filter((k) => k === 'xp').length).toBe(12);
  });
});

describe('부활·포기', () => {
  it('죽으면 1회 부활: 체력 50%, 무적, 주변 잡몹 제거', () => {
    const w = quiet();
    for (let i = 0; i < 10; i++) w.spawnEnemy('drop', 50 + i, 0);
    w.spawnEnemy('drop', 900, 0);
    w.player.hp = 0;
    w.step(1 / 60);
    expect(w.state).toBe('dead');
    expect(w.revive()).toBe(true);
    expect(w.state).toBe('playing');
    expect(w.player.hp).toBe(w.stats.maxHp / 2);
    expect(w.player.invuln).toBeGreaterThan(2);
    expect(w.enemies.count).toBe(1);
    w.player.hp = 0;
    w.player.invuln = 0;
    w.step(1 / 60);
    expect(w.revive()).toBe(false);
  });
  it('포기하면 dead', () => {
    const w = quiet();
    w.giveUp();
    expect(w.state).toBe('dead');
    expect(w.revive()).toBe(true); // 포기 후에도 부활 버튼은 쓸 수 있다 (UI 에서 막음)
  });
});

describe('보상', () => {
  it('처치·시간·보스·완주·보너스 합계와 배율', () => {
    const r = computeReward({ won: true, time: 300, level: 20, kills: 800, bossesDefeated: 2, bonusShards: 15, stage: 'street' as const, evolutions: 0 }, 1.2);
    expect(r.kills).toBe(800 / REWARD.killsPerShard);
    expect(r.time).toBe(30);
    expect(r.bosses).toBe(80);
    expect(r.clear).toBe(60);
    expect(r.subtotal).toBe(100 + 30 + 80 + 60 + 15);
    expect(r.total).toBe(Math.round(285 * 1.2));
  });
  it('음수/비정상 입력은 0 으로, 배율은 1 미만으로 내려가지 않는다', () => {
    const r = computeReward({ won: false, time: -5, level: 1, kills: -3, bossesDefeated: -1, bonusShards: -9, stage: 'street' as const, evolutions: 0 }, 0.5);
    expect(r.total).toBe(0);
    expect(computeReward({ won: false, time: 9999, level: 1, kills: 0, bossesDefeated: 0, bonusShards: 0, stage: 'street' as const, evolutions: 0 }, 1).time).toBe(30);
  });
  it('World → 요약', () => {
    const w = quiet();
    w.kills = 17;
    w.bonusShards = 15;
    w.time = 123.7;
    const s = summarize(w);
    expect(s).toMatchObject({ won: false, time: 123, kills: 17, bonusShards: 15, stage: 'street' as const, evolutions: 0 });
  });
});
