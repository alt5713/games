// Phase 9 셀프 리뷰에서 찾은 버그 재발 방지 테스트
import { describe, expect, it } from 'vitest';
import { accrueOffline, accrueOnline, claim, newIdleState } from '../../src/core/idle';
import { World, MAX_GEMS } from '../../src/core/world';

const H = 3600_000;
const T0 = Date.UTC(2026, 9, 1);

describe('리뷰 수정', () => {
  it('켜 둔 채 시계를 되돌렸다가 바로잡아도 같은 시간을 두 번 받지 않는다', () => {
    const s = newIdleState(T0);
    s.level = 10;
    let paid = 0;
    // 시계를 2시간 되돌린 상태로 4시간 켜 둠 (5초 틱)
    for (let i = 0; i < (4 * H) / 5000; i++) paid += accrueOnline(s, 5000, T0 - 2 * H + (i + 1) * 5000, 0);
    paid = claim(s);
    expect(paid).toBeGreaterThan(0);
    // 앱 종료 후 시계를 바로잡고 실제 4시간 시점에 다시 열기 → 추가 지급 없음
    const r = accrueOffline(s, T0 + 4 * H, 0);
    expect(r.gained).toBeLessThan(1);
  });

  it('같은 스텝에 떨어진 혜성 여러 개가 모두 피해를 준다', () => {
    const w = new World({ seed: 1, startWeapon: 'comet' });
    w.spawningEnabled = false;
    w.god = true;
    const boss = w.spawnEnemy('crown', 100, 0)!;
    boss.speed = 0;
    for (let i = 0; i < 4; i++) w.addWeapon('comet'); // Lv5: 4개
    w.weapons[0].cd = 99;
    const hp0 = boss.hp;
    const n = 4;
    for (let i = 0; i < n; i++) {
      const pr = w.projectiles.acquire()!;
      Object.assign(pr, { kind: 'comet', weapon: w.weapons[0].slot, x: boss.x, y: boss.y, a: 0.1, life: 0.2, age: 0, radius: 60, damage: 50, knock: 0, hitN: 0, pierce: 1 });
    }
    for (let i = 0; i < 10; i++) w.step(1 / 60);
    expect(hp0 - boss.hp).toBeCloseTo(50 * n);
  });

  it('보석 풀이 가득 차도 보물 상자는 사라지지 않는다', () => {
    const w = new World({ seed: 2 });
    w.spawningEnabled = false;
    w.dropGem('chest', 5000, 5000, 1);
    for (let i = 0; i < MAX_GEMS - 1; i++) w.dropGem('xp', 5000 + i, 5000, 1);
    expect(w.gems.count).toBe(MAX_GEMS);
    for (let i = 0; i < 50; i++) w.dropGem('heal', 6000, 6000, 25);
    const kinds = w.gems.items.slice(0, w.gems.count).map((g) => g.kind);
    expect(kinds).toContain('chest');
  });

  it('리본 부메랑은 붐비는 곳에서도 같은 적을 매 프레임 때리지 않는다', () => {
    const w = new World({ seed: 3, startWeapon: 'ribbon' });
    w.spawningEnabled = false;
    w.god = true;
    const es = [];
    for (let i = 0; i < 40; i++) {
      const e = w.spawnEnemy('hulk', 40 + (i % 8) * 6, (Math.floor(i / 8) - 2) * 6)!;
      e.hp = e.maxHp = 1e6;
      e.speed = 0;
      es.push(e);
    }
    let hits = 0;
    for (let i = 0; i < 60; i++) {
      w.step(1 / 60);
      hits += w.drainEvents().filter((e) => e.type === 'hit').length;
    }
    // 1초 동안 리본 1개 → 적마다 최대 왕복 2~3회 수준
    expect(hits).toBeLessThan(40 * 4);
  });
});
