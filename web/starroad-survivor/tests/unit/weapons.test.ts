import { describe, expect, it } from 'vitest';
import { World } from '../../src/core/world';
import { Rng } from '../../src/core/rng';
import { candidates, choiceKey, rollChoices } from '../../src/core/levelup';
import { WEAPONS, WEAPON_IDS, MAX_WEAPON_SLOTS, type WeaponId } from '../../src/data/weapons';
import { PASSIVE_IDS, MAX_PASSIVE_SLOTS } from '../../src/data/passives';
import { baseStats } from '../../src/core/stats';
import { runBot } from './bot';

function quietWorld(seed = 1, startWeapon?: WeaponId) {
  const w = new World({ seed, startWeapon });
  w.spawningEnabled = false;
  w.god = true;
  return w;
}

describe('무기 데이터', () => {
  it('11종(폴리싱 P5 +3), 모두 Lv5 표, 레벨이 오를수록 피해가 줄지 않는다', () => {
    expect(WEAPON_IDS).toHaveLength(11);
    for (const id of WEAPON_IDS) {
      const ls = WEAPONS[id].levels;
      expect(ls).toHaveLength(5);
      for (let i = 1; i < ls.length; i++) {
        expect(ls[i].damage).toBeGreaterThanOrEqual(ls[i - 1].damage);
        expect(ls[i].cooldown).toBeLessThanOrEqual(ls[i - 1].cooldown);
      }
    }
    expect(PASSIVE_IDS).toHaveLength(11);
  });

  it.each(WEAPON_IDS)('%s 는 근처 적을 실제로 처치한다', (id) => {
    const w = quietWorld(3, id);
    // 무기 특성상 거리가 다르므로 근처 여러 곳에 배치
    const targets = [w.spawnEnemy('drop', 60, 0)!, w.spawnEnemy('drop', -40, 50)!, w.spawnEnemy('drop', 0, -90)!];
    // 쉼표 지뢰는 적이 밟아야 터지므로 다가오게 둔다
    if (id !== 'mine') for (const t of targets) t.speed = 0;
    w.player.faceX = 1;
    w.player.faceY = 0;
    for (let i = 0; i < 60 * 8 && w.kills === 0; i++) w.step(1 / 60);
    expect(w.kills, id).toBeGreaterThan(0);
  });

  it('궤도 별 개수 = 레벨 표 + 앙코르(추가 투사체)', () => {
    const w = quietWorld(1, 'orbit');
    w.step(1 / 60);
    const orbitCount = () => w.projectiles.items.slice(0, w.projectiles.count).filter((p) => p.kind === 'orbit').length;
    expect(orbitCount()).toBe(2);
    w.addWeapon('orbit');
    expect(orbitCount()).toBe(3);
    w.addPassive('encore');
    expect(orbitCount()).toBe(4);
  });

  it('패시브: 체력 최대치·현재치가 함께 늘고, 속도/쿨다운/피해가 반영된다', () => {
    const w = quietWorld();
    const hp0 = w.player.hp;
    w.addPassive('vitality');
    expect(w.stats.maxHp).toBe(baseStats().maxHp + 20);
    expect(w.player.hp).toBe(hp0 + 20);
    w.addPassive('swift');
    w.addPassive('tempo');
    w.addPassive('power');
    expect(w.stats.speed).toBeCloseTo(baseStats().speed * 1.08);
    expect(w.stats.haste).toBeCloseTo(0.93);
    expect(w.stats.might).toBeCloseTo(1.1);
    for (let i = 0; i < 9; i++) w.addPassive('vitality');
    expect(w.passives.vitality).toBe(5);
  });
});

describe('레벨업 선택', () => {
  it('후보는 최대 레벨/슬롯 제한을 지킨다', () => {
    const weapons = Object.fromEntries(WEAPON_IDS.slice(0, MAX_WEAPON_SLOTS).map((id) => [id, 5]));
    const passives = Object.fromEntries(PASSIVE_IDS.slice(0, MAX_PASSIVE_SLOTS).map((id) => [id, 2]));
    const c = candidates({ weapons, passives });
    expect(c.every((x) => x.type === 'passive')).toBe(true);
    expect(c).toHaveLength(MAX_PASSIVE_SLOTS);
    expect(c.every((x) => x.type === 'passive' && x.level === 3)).toBe(true);
  });

  it('n 개의 서로 다른 선택지, 같은 시드면 같은 결과', () => {
    const lo = { weapons: { bolt: 1, orbit: 2 }, passives: {} };
    const a = rollChoices(new Rng(5), lo, 3).map(choiceKey);
    const b = rollChoices(new Rng(5), lo, 3).map(choiceKey);
    expect(a).toEqual(b);
    expect(new Set(a).size).toBe(3);
  });

  it('무기가 하나뿐이면 새 무기 하나는 반드시 나온다', () => {
    for (let s = 1; s < 50; s++) {
      const c = rollChoices(new Rng(s), { weapons: { bolt: 1 }, passives: {} }, 3);
      expect(c.some((x) => x.type === 'weapon' && x.level === 1)).toBe(true);
    }
  });

  it('모두 최대면 회복/별조각으로 채운다', () => {
    const weapons = Object.fromEntries(WEAPON_IDS.slice(0, 6).map((id) => [id, 5]));
    const passives = Object.fromEntries(PASSIVE_IDS.slice(0, 6).map((id) => [id, 5]));
    const c = rollChoices(new Rng(1), { weapons, passives, evolved: ['bolt', 'orbit'] }, 3);
    expect(c.map(choiceKey)).toEqual(['heal', 'shards']);
  });

  it('경험치 → levelup 상태 → 선택하면 재개, 연속 레벨업은 차례로', () => {
    const w = quietWorld(2, 'bolt');
    w.addXp(w.xpNext + 1000); // 여러 레벨
    const levels = w.level;
    expect(levels).toBeGreaterThan(3);
    w.step(1 / 60);
    expect(w.state).toBe('levelup');
    expect(w.choices).toHaveLength(3);
    let picks = 0;
    while (w.state === 'levelup') {
      expect(w.choose(0)).toBe(true);
      picks++;
    }
    expect(picks).toBe(levels - 1);
    expect(w.state).toBe('playing');
    expect(w.choose(0)).toBe(false);
  });

  it('보물 상자는 chest 선택을 주고, 다시 뽑기는 횟수를 쓴다', () => {
    const stats = { ...baseStats(), rerolls: 1 };
    const w = new World({ seed: 4, startWeapon: 'bolt', stats });
    w.spawningEnabled = false;
    w.dropGem('chest', 0, 0, 1);
    w.step(1 / 60);
    expect(w.state).toBe('levelup');
    expect(w.choiceSource).toBe('chest');
    expect(w.reroll()).toBe(true);
    expect(w.reroll()).toBe(false);
    w.choose(0);
    expect(w.chestsOpened).toBe(1);
  });

  it('별조각 주머니/회복 선택', () => {
    const w = quietWorld(1, 'bolt');
    w.player.hp = 10;
    w.levelQueue.push('level');
    w.step(1 / 60);
    w.choices = [{ type: 'heal' }, { type: 'shards' }];
    w.choose(0);
    expect(w.player.hp).toBeGreaterThan(30);
    w.levelQueue.push('level');
    w.step(1 / 60);
    w.choices = [{ type: 'heal' }, { type: 'shards' }];
    w.choose(1);
    expect(w.bonusShards).toBe(15);
  });
});

describe('봇 플레이 5분 런', () => {
  it('보석을 줍는 봇(무적)으로 런이 끝까지 오류 없이 돌고 충분히 성장한다', () => {
    const w = new World({ seed: 77, startWeapon: 'bolt' });
    w.god = true; // 로직 안정성만 본다
    runBot(w, 320, 0);
    expect(w.state).toBe('won');
    expect(w.level).toBeGreaterThanOrEqual(15);
    expect(w.kills).toBeGreaterThan(300);
    expect(w.weapons.length).toBeGreaterThanOrEqual(3);
  });
});
