import { describe, expect, it } from 'vitest';
import { World } from '../../src/core/world';
import { Rng } from '../../src/core/rng';
import { evolvable, rollChoices } from '../../src/core/levelup';
import { levelStats } from '../../src/core/weapons';
import { computeReward, summarize } from '../../src/core/rewards';
import { applyRunResult, selectStage } from '../../src/core/profile';
import { defaultSave, sanitize } from '../../src/core/save';
import { baseStats } from '../../src/core/stats';
import { ENEMIES, PIPER } from '../../src/data/enemies';
import { STAGES, STAGE_IDS, stageUnlocked } from '../../src/data/stages';
import { WEAPONS, WEAPON_IDS } from '../../src/data/weapons';
import { PASSIVES } from '../../src/data/passives';
import { RUN_DURATION } from '../../src/data/waves';

/** 폴리싱 P5: 스테이지 2·보스·무기 3·패시브 3·진화 2·적 2 */
function quiet(opts: ConstructorParameters<typeof World>[0] = {}) {
  const w = new World({ seed: 5, ...opts });
  w.spawningEnabled = false;
  w.god = true;
  return w;
}
const step = (w: World, sec: number) => {
  for (let i = 0; i < sec * 60; i++) w.step(1 / 60);
};

describe('스테이지', () => {
  it('2개, 스테이지 2 는 스테이지 1 완주 후 열린다, 보스는 1명', () => {
    expect(STAGE_IDS).toEqual(['street', 'rooftop']);
    expect(stageUnlocked('street', [])).toBe(true);
    expect(stageUnlocked('rooftop', [])).toBe(false);
    expect(stageUnlocked('rooftop', ['street'])).toBe(true);
    expect(STAGES.rooftop.bosses).toHaveLength(1);
    expect(ENEMIES[STAGES.rooftop.bosses[0].kind].boss).toBe(true);
    const ws = STAGES.rooftop.waves;
    expect(ws[0].from).toBe(0);
    expect(ws[ws.length - 1].to).toBe(RUN_DURATION);
    for (let i = 1; i < ws.length; i++) expect(ws[i].from).toBe(ws[i - 1].to);
    for (const s of STAGES.rooftop.swarms) expect(s.at).toBeLessThan(RUN_DURATION);
  });

  it('스테이지 2 런: 원거리·분열 적이 나오고 4:00 에 폭주 메트로놈', () => {
    const w = new World({ seed: 9, stage: 'rooftop', startWeapon: 'bolt' });
    w.god = true;
    const kinds = new Set<string>();
    let boss = false;
    for (let i = 0; i < 60 * 245; i++) {
      w.step(1 / 60);
      if (w.state === 'levelup') w.choose(0);
      for (let j = 0; j < w.enemies.count; j++) {
        kinds.add(w.enemies.items[j].kind);
        if (w.enemies.items[j].kind === 'metronome') boss = true;
      }
    }
    expect(kinds.has('piper')).toBe(true);
    expect(kinds.has('split')).toBe(true);
    expect(boss).toBe(true);
    expect(w.bossesSpawned).toBe(1);
  }, 60_000);

  it('저장: 스테이지 선택은 열린 곳만, 완주하면 기록, 보상 ×1.3', () => {
    const s = defaultSave(0);
    expect(selectStage(s, 'rooftop')).toBe(false);
    const w = quiet({ stage: 'street' });
    w.state = 'won';
    w.time = RUN_DURATION;
    const sum = summarize(w);
    applyRunResult(s, sum, computeReward(sum, 1));
    expect(s.stage.cleared).toEqual(['street']);
    expect(selectStage(s, 'rooftop')).toBe(true);
    const w2 = quiet({ stage: 'rooftop' });
    w2.kills = 800;
    w2.state = 'won';
    w2.time = RUN_DURATION;
    const r1 = computeReward({ ...summarize(w2), stage: 'street' }, 1);
    const r2 = computeReward(summarize(w2), 1);
    expect(r2.total).toBe(Math.round(r1.total * 1.3));
  });

  it('저장 검증: 이상한 스테이지 값은 고치고, 잠긴 스테이지 선택은 1 로, 예전 완주 기록은 스테이지 1 완주로', () => {
    expect(sanitize({ stage: { selected: 'moon', cleared: ['moon', 'street', 'street'] } }, 0).stage).toEqual({ selected: 'street', cleared: ['street'] });
    expect(sanitize({ stage: { selected: 'rooftop', cleared: [] } }, 0).stage.selected).toBe('street');
    expect(sanitize({ stats: { runs: 3, wins: 1 } }, 0).stage.cleared).toEqual(['street']);
  });
});

describe('새 적', () => {
  it('삑사리 피리: 가까우면 물러서고 멀면 다가오며, 주기적으로 탄을 쏜다', () => {
    const w = quiet();
    const e = w.spawnEnemy('piper', 100, 0)!;
    step(w, 1);
    expect(Math.hypot(e.x, e.y)).toBeGreaterThan(100); // 물러남
    const far = w.spawnEnemy('piper', 600, 0)!;
    const d0 = Math.hypot(far.x, far.y);
    step(w, 1);
    expect(Math.hypot(far.x, far.y)).toBeLessThan(d0);
    step(w, PIPER.shotEvery * 2);
    expect(w.shots.count).toBeGreaterThan(0);
  });

  it('갈라진 화음: 쓰러지면 엇박 날개 둘로 갈라진다', () => {
    const w = quiet();
    const e = w.spawnEnemy('split', 300, 300)!;
    w.damageEnemy(e, 9999);
    // 같은 스텝에서는 쓰러진 객체를 재사용하지 않는다 (셀프 리뷰 #4)
    expect(w.enemies.count).toBe(0);
    expect(e.kind).toBe('split');
    w.step(1 / 60);
    const kinds = w.enemies.items.slice(0, w.enemies.count).map((x) => x.kind);
    expect(kinds).toEqual(['wing', 'wing']);
  });

  it('폭주 메트로놈: 평소엔 부채꼴 5발, 분노하면 나선 탄막 + 갈라진 화음 4마리', () => {
    const w = quiet({ stage: 'rooftop' });
    const b = w.spawnEnemy('metronome', 300, 0)!;
    b.aiTimer = 0;
    w.step(1 / 60);
    expect(w.shots.count).toBe(5);
    w.shots.clear();
    b.hp = b.maxHp * 0.4;
    b.aiTimer = 0;
    w.step(1 / 60);
    expect(w.enemies.items.slice(0, w.enemies.count).filter((x) => x.kind === 'split')).toHaveLength(4);
    step(w, 2.5);
    expect(w.shots.count).toBeGreaterThanOrEqual(12);
  });
});

describe('새 무기·패시브', () => {
  it.each(['mine', 'slash', 'homing'] as const)('%s 는 근처 적을 처치한다', (id) => {
    const w = quiet({ startWeapon: id });
    for (const [x, y] of [[40, 0], [-40, 0], [0, 60], [90, 10]]) w.spawnEnemy('drop', x, y)!.speed = 0;
    step(w, 6);
    expect(w.kills, id).toBeGreaterThan(0);
  });

  it('쉼표 지뢰는 무장(0.4초) 전에는 터지지 않고, 감지 반경에 적이 오면 터진다', () => {
    const w = quiet({ startWeapon: 'mine' });
    step(w, 0.32); // 첫 발사(0.3초) 직후
    const mine = w.projectiles.items.slice(0, w.projectiles.count).find((p) => p.kind === 'mine')!;
    expect(mine).toBeTruthy();
    const e = w.spawnEnemy('hulk', mine.x + 5, mine.y)!;
    e.speed = 0;
    const hp = e.hp;
    w.step(1 / 60);
    expect(e.hp).toBe(hp);
    step(w, 0.5);
    expect(e.hp).toBeLessThan(hp);
  });

  it('박자 가르기 Lv1 은 좌우를 번갈아 벤다', () => {
    const w = quiet({ startWeapon: 'slash' });
    w.player.faceX = 1;
    w.player.faceY = 0;
    const up = w.spawnEnemy('hulk', 0, -60)!;
    const down = w.spawnEnemy('hulk', 0, 60)!;
    up.speed = down.speed = 0;
    up.hp = down.hp = 1e6;
    step(w, 0.4);
    const hit1 = [up.hp < 1e6, down.hp < 1e6];
    expect(hit1.filter(Boolean)).toHaveLength(1);
    step(w, 1.2);
    expect(up.hp < 1e6 && down.hp < 1e6).toBe(true);
  });

  it('패시브 성장·굳은 심지·행운', () => {
    const w = quiet();
    w.addPassive('growth');
    w.addPassive('guard');
    w.addPassive('luck');
    expect(w.stats.xpMult).toBeCloseTo(1.08);
    expect(w.stats.armor).toBe(1);
    expect(w.stats.luck).toBeCloseTo(1.25);
    w.addPassive('guard');
    w.addPassive('guard');
    expect(w.stats.armor).toBe(2); // Lv3
    expect(Object.keys(PASSIVES)).toHaveLength(11);
    expect(baseStats().luck).toBe(1);
  });

  it('행운이 높으면 회복·자석 아이템이 더 자주 떨어진다', () => {
    const count = (luck: number) => {
      const w = quiet();
      w.stats.luck = luck;
      for (let i = 0; i < 2000; i++) {
        const e = w.spawnEnemy('drop', 2000, 2000)!;
        w.damageEnemy(e, 999);
        if (w.gems.count > 350) w.gems.clear();
      }
      let n = 0;
      for (let i = 0; i < w.gems.count; i++) if (w.gems.items[i].kind !== 'xp') n++;
      return n;
    };
    expect(count(3)).toBeGreaterThan(count(1));
  });
});

describe('무기 진화', () => {
  it('진화 2종: 별빛 탄+빠른 템포, 궤도 별+넓은 무대', () => {
    const evos = WEAPON_IDS.filter((id) => WEAPONS[id].evolution).map((id) => [id, WEAPONS[id].evolution!.with]);
    expect(evos).toEqual([
      ['bolt', 'tempo'],
      ['orbit', 'reach'],
    ]);
  });

  it('Lv5 + 짝 패시브가 있어야만 진화 카드가 (맨 앞에) 나오고, 진화 후엔 다시 안 나온다', () => {
    expect(evolvable({ weapons: { bolt: 4 }, passives: { tempo: 1 } })).toEqual([]);
    expect(evolvable({ weapons: { bolt: 5 }, passives: {} })).toEqual([]);
    expect(evolvable({ weapons: { bolt: 5 }, passives: { tempo: 1 } })).toEqual(['bolt']);
    expect(evolvable({ weapons: { bolt: 5 }, passives: { tempo: 1 }, evolved: ['bolt'] })).toEqual([]);
    const c = rollChoices(new Rng(1), { weapons: { bolt: 5, orbit: 5 }, passives: { tempo: 2, reach: 1 } }, 3);
    expect(c.slice(0, 2)).toEqual([
      { type: 'evolve', id: 'bolt' },
      { type: 'evolve', id: 'orbit' },
    ]);
  });

  it('진화하면 진화 표의 수치를 쓰고(별빛 탄 5발·관통 3), 궤도 별은 7개로 늘어난다', () => {
    const w = quiet({ startWeapon: 'bolt' });
    for (let i = 0; i < 4; i++) w.addWeapon('bolt');
    w.addWeapon('orbit');
    for (let i = 0; i < 4; i++) w.addWeapon('orbit');
    w.addPassive('tempo');
    w.addPassive('reach');
    expect(w.evolveWeapon('bolt')).toBe(true);
    expect(w.evolveWeapon('bolt')).toBe(false);
    expect(w.evolveWeapon('orbit')).toBe(true);
    const bolt = w.weapons.find((x) => x.id === 'bolt')!;
    expect(levelStats(bolt)).toEqual(WEAPONS.bolt.evolution!.level);
    const orbits = w.projectiles.items.slice(0, w.projectiles.count).filter((p) => p.kind === 'orbit');
    expect(orbits).toHaveLength(7);
    expect(w.evolutions).toBe(2);
    expect(w.loadout.evolved).toEqual(['bolt', 'orbit']);
  });

  it('레벨업에서 진화 카드를 고르면 진화', () => {
    const w = quiet({ startWeapon: 'bolt' });
    for (let i = 0; i < 4; i++) w.addWeapon('bolt');
    w.addPassive('tempo');
    w.addXp(w.xpNext);
    w.step(1 / 60);
    expect(w.state).toBe('levelup');
    expect(w.choices![0]).toEqual({ type: 'evolve', id: 'bolt' });
    w.choose(0);
    expect(w.weapons[0].evolved).toBe(true);
  });
});
