import { describe, expect, it } from 'vitest';
import { StickController, VirtualStick, keysToVector } from '../../src/core/joystick';
import { SpatialGrid } from '../../src/core/spatial';
import { World, MAX_ENEMIES, SPAWN_RADIUS } from '../../src/core/world';
import { RUN_DURATION, segmentAt, WAVES } from '../../src/data/waves';

describe('VirtualStick', () => {
  it('누르기 전/데드존 안은 0', () => {
    const s = new VirtualStick(100, 0.1);
    expect(s.vector()).toEqual({ x: 0, y: 0 });
    s.start(50, 50);
    s.move(55, 50);
    expect(s.vector()).toEqual({ x: 0, y: 0 });
  });
  it('반경 끝까지 끌면 길이 1, 방향 유지', () => {
    const s = new VirtualStick(100, 0.1);
    s.start(0, 0);
    s.move(100, 0);
    expect(s.vector().x).toBeCloseTo(1);
    s.move(0, -50);
    const v = s.vector();
    expect(v.x).toBeCloseTo(0);
    expect(v.y).toBeLessThan(0);
    expect(Math.hypot(v.x, v.y)).toBeLessThan(1);
  });
  it('반경 밖으로 끌면 중심이 따라온다', () => {
    const s = new VirtualStick(100, 0.1);
    s.start(0, 0);
    s.move(300, 0);
    expect(s.originX).toBeCloseTo(200);
    expect(s.knobX).toBe(300);
    // 반대 방향으로 조금만 움직여도 바로 방향 전환
    s.move(180, 0);
    expect(s.vector().x).toBeLessThan(0);
  });
  it('다른 포인터 이벤트는 무시하고 end 로 해제', () => {
    const s = new VirtualStick(100);
    s.start(0, 0, 1);
    s.move(100, 0, 2);
    expect(s.vector()).toEqual({ x: 0, y: 0 });
    s.end(2);
    expect(s.active).toBe(true);
    s.end(1);
    expect(s.active).toBe(false);
  });
  it('멀티터치: 두 번째 손가락은 조이스틱을 빼앗지 않고, 첫 손가락이 떨어지면 이어받는다', () => {
    const c = new StickController(new VirtualStick(100, 0.1));
    c.pointerDown(1, 0, 0, true);
    c.pointerMove(1, 100, 0);
    c.pointerDown(2, 300, 300, true);
    expect(c.stick.pointerId).toBe(1);
    c.pointerMove(2, 300, 200); // 두 번째 손가락 움직임은 무시
    expect(c.stick.vector().x).toBeCloseTo(1);
    c.pointerUp(1);
    // 두 번째 손가락이 그 자리에서 새 중심으로 이어받는다 (멈춘 상태에서 시작)
    expect(c.stick.active).toBe(true);
    expect(c.stick.pointerId).toBe(2);
    expect(c.stick.vector()).toEqual({ x: 0, y: 0 });
    c.pointerMove(2, 300, 100);
    expect(c.stick.vector().y).toBeLessThan(-0.9);
    c.pointerUp(2);
    expect(c.stick.active).toBe(false);
    expect(c.touching).toBe(0);
  });
  it('멀티터치: 조이스틱이 아닌 손가락을 떼도 조이스틱은 유지, 취소하면 모두 해제', () => {
    const c = new StickController(new VirtualStick(100, 0.1));
    c.pointerDown(1, 0, 0, true);
    c.pointerDown(2, 50, 50, true);
    c.pointerUp(2);
    expect(c.stick.pointerId).toBe(1);
    c.pointerDown(3, 10, 10, true);
    c.cancelAll();
    expect(c.stick.active).toBe(false);
    expect(c.touching).toBe(0);
    c.pointerMove(1, 90, 0); // 취소 뒤 늦게 온 move 는 무시
    expect(c.stick.vector()).toEqual({ x: 0, y: 0 });
  });
  it('멀티터치: 일시정지 중 누른 손가락은 기억했다가 재개 시 조이스틱이 된다', () => {
    const c = new StickController(new VirtualStick(100, 0.1));
    c.pointerDown(7, 20, 30, false);
    expect(c.stick.active).toBe(false);
    c.resume();
    expect(c.stick.pointerId).toBe(7);
    expect(c.stick.originX).toBe(20);
  });
  it('키보드 대각선도 길이 1', () => {
    const v = keysToVector(true, false, false, true);
    expect(Math.hypot(v.x, v.y)).toBeCloseTo(1);
    expect(keysToVector(true, true, true, true)).toEqual({ x: 0, y: 0 });
  });
});

describe('SpatialGrid', () => {
  it('반경 질의가 전수 검사와 같은 결과', () => {
    const pts = Array.from({ length: 500 }, (_, i) => ({ x: ((i * 7919) % 1000) - 500, y: ((i * 104729) % 1000) - 500 }));
    const g = new SpatialGrid(64, 500, 256); // 버킷을 작게 해서 해시 충돌도 검증
    g.rebuild(pts, pts.length);
    for (const [qx, qy, r] of [[0, 0, 100], [200, -300, 150], [-499, 499, 64]]) {
      const brute = pts.filter((p) => (p.x - qx) ** 2 + (p.y - qy) ** 2 <= r * r).length;
      let found = 0;
      g.query(qx, qy, r, (p) => {
        if ((p.x - qx) ** 2 + (p.y - qy) ** 2 <= r * r) found++;
      });
      expect(found).toBe(brute);
    }
  });
});

describe('World 이동·스폰', () => {
  it('입력 방향으로 속도만큼 이동하고 바라보는 방향을 기억', () => {
    const w = new World({ seed: 1 });
    w.spawningEnabled = false;
    w.input = { x: 1, y: 0 };
    for (let i = 0; i < 60; i++) w.step(1 / 60);
    expect(w.player.x).toBeCloseTo(w.stats.speed, 0);
    w.input = { x: 0, y: 0 };
    w.step(1 / 60);
    expect(w.player.faceX).toBe(1);
    // 입력 길이가 1을 넘어도 최대 속도로 제한
    w.input = { x: 5, y: 0 };
    const x0 = w.player.x;
    w.step(1);
    expect(w.player.x - x0).toBeCloseTo(w.stats.speed, 0);
  });

  it('웨이브 구간이 끊김 없이 0~5분을 덮는다', () => {
    expect(WAVES[0].from).toBe(0);
    expect(WAVES[WAVES.length - 1].to).toBe(RUN_DURATION);
    for (let i = 1; i < WAVES.length; i++) expect(WAVES[i].from).toBe(WAVES[i - 1].to);
    expect(segmentAt(299).maxAlive).toBeLessThanOrEqual(MAX_ENEMIES);
  });

  it('적은 화면 밖에서 생기고 플레이어에게 다가오며, 최대 동시 수를 지킨다', () => {
    const w = new World({ seed: 3 });
    w.god = true;
    w.step(1);
    expect(w.enemies.count).toBeGreaterThan(0);
    const e = w.enemies.items[0];
    const d0 = Math.hypot(e.x - w.player.x, e.y - w.player.y);
    expect(d0).toBeGreaterThan(SPAWN_RADIUS - 100);
    for (let i = 0; i < 60; i++) w.step(1 / 60);
    expect(Math.hypot(e.x - w.player.x, e.y - w.player.y)).toBeLessThan(d0);
    for (let s = 0; s < 40 * 60; s++) {
      w.step(1 / 60);
      expect(w.enemies.count).toBeLessThanOrEqual(segmentAt(w.time).maxAlive + 40); // 무리 이벤트 여유
    }
  });

  it('멀어진 적은 풀에서 새로 만들지 않고 재배치한다', () => {
    const w = new World({ seed: 5 });
    w.spawningEnabled = false;
    w.god = true;
    const e = w.spawnEnemy('drop', 2000, 0)!;
    const uid = e.uid;
    w.step(1 / 60);
    expect(w.enemies.count).toBe(1);
    expect(w.enemies.items[0].uid).toBe(uid);
    expect(Math.hypot(e.x, e.y)).toBeLessThan(800);
  });

  it('겹친 적은 서로 밀어낸다', () => {
    const w = new World({ seed: 9 });
    w.spawningEnabled = false;
    w.god = true;
    const a = w.spawnEnemy('drop', 300, 0)!;
    const b = w.spawnEnemy('drop', 301, 0)!;
    for (let i = 0; i < 30; i++) w.step(1 / 60);
    expect(Math.hypot(a.x - b.x, a.y - b.y)).toBeGreaterThan(10);
  });

  it('접촉하면 피해를 받고 잠시 무적, 체력 0 이면 dead', () => {
    const w = new World({ seed: 2 });
    w.spawningEnabled = false;
    const e = w.spawnEnemy('hulk', 0, 0)!;
    w.step(1 / 60);
    const hp1 = w.player.hp;
    expect(hp1).toBeLessThan(w.stats.maxHp);
    w.step(1 / 60);
    expect(w.player.hp).toBe(hp1); // 무적 시간
    e.damage = 9999;
    for (let i = 0; i < 60 && w.state === 'playing'; i++) w.step(1 / 60);
    expect(w.state).toBe('dead');
  });

  it('5분을 버티면 won', () => {
    const w = new World({ seed: 4 });
    w.god = true;
    w.spawningEnabled = false;
    for (let i = 0; i < RUN_DURATION * 10 + 5; i++) w.step(0.1);
    expect(w.state).toBe('won');
    expect(w.remaining).toBe(0);
  });
});
