import { describe, expect, it } from 'vitest';
import { defaultSave, loadSave, migrate, migrateV1, sanitize, writeSave, MemoryStorage, SAVE_KEY, SAVE_VERSION, type SaveV1 } from '../../src/core/save';
import { buildStats } from '../../src/core/build';
import { baseStats } from '../../src/core/stats';
import { META, metaCost, metaMax } from '../../src/data/meta';
import { CHARACTERS } from '../../src/data/characters';

const NOW = Date.UTC(2026, 9, 27);

describe('저장', () => {
  it('없으면 새로 만들고, 쓰고 읽으면 같다', () => {
    const st = new MemoryStorage();
    const a = loadSave(st, NOW, 'en');
    expect(a.status).toBe('new');
    expect(a.data.settings.lang).toBe('en');
    a.data.shards = 123;
    a.data.meta.hp = 2;
    a.data.unlocked.push('bibi');
    expect(writeSave(st, a.data)).toBe(true);
    const b = loadSave(st, NOW);
    expect(b.status).toBe('loaded');
    expect(b.data).toEqual(a.data);
    expect(JSON.parse(st.getItem(SAVE_KEY)!).version).toBe(SAVE_VERSION);
  });

  it('손상된 JSON 은 백업하고 새로 시작', () => {
    const st = new MemoryStorage();
    st.setItem(SAVE_KEY, '{oops');
    const r = loadSave(st, NOW);
    expect(r.status).toBe('corrupt');
    expect(st.getItem(`${SAVE_KEY}.corrupt`)).toBe('{oops');
    expect(r.data.shards).toBe(0);
  });

  it('알 수 없는 미래 버전도 손상으로 처리', () => {
    const st = new MemoryStorage();
    st.setItem(SAVE_KEY, JSON.stringify({ version: 99, shards: 5 }));
    expect(loadSave(st, NOW).status).toBe('corrupt');
  });

  it('저장소 접근이 막혀도 죽지 않는다', () => {
    const bad = { getItem: () => { throw new Error('denied'); }, setItem: () => { throw new Error('full'); }, removeItem: () => {} };
    expect(loadSave(bad, NOW).status).toBe('new');
    expect(writeSave(bad, defaultSave(NOW))).toBe(false);
    expect(loadSave(null, NOW).status).toBe('new');
  });

  it('sanitize: 범위 밖·잘못된 타입을 고친다', () => {
    const s = sanitize({
      version: 2, shards: -50, meta: { hp: 99, power: 'x', choice: 1 }, unlocked: ['bibi', 'ghost'], selected: 'ghost',
      costume: { lumi: 3 }, idle: { level: 77, stored: -1, lastTickAt: NOW + 1e9, lastSeenAt: NOW }, best: { time: 9999 },
      settings: { lang: 'fr', sound: 'yes' }, purchases: ['a', 'a', 3],
    }, NOW);
    expect(s.shards).toBe(0);
    expect(s.meta.hp).toBe(metaMax('hp'));
    expect(s.meta.power).toBe(0);
    expect(s.meta.choice).toBe(1);
    expect(s.unlocked).toEqual(['lumi', 'bibi']);
    expect(s.selected).toBe('lumi');
    expect(s.costume.lumi).toBe(0); // 코스튬 팩이 없으면 기본 의상
    expect(s.idle.level).toBe(10);
    expect(s.idle.stored).toBe(0);
    expect(s.idle.lastTickAt).toBe(NOW);
    expect(s.best.time).toBe(300);
    expect(s.settings.lang).toBe('ko');
    expect(s.settings.sound).toBe(true);
    expect(s.purchases).toEqual(['a']);
  });
});

describe('마이그레이션 v1 → v2', () => {
  const v1: SaveV1 = {
    version: 1, coins: 420, upgrades: { health: 2, damage: 1, move: 9, unknown: 3 }, unlocked: ['lumi', 'harang', 'nobody'],
    bestTime: 187, lastOnline: NOW - 2 * 3600_000, lang: 'en', noAds: true,
  };
  it('필드 이름을 바꿔 옮긴다', () => {
    const m = migrateV1(v1 as unknown as Record<string, unknown>, NOW);
    expect(m.version).toBe(2);
    expect(m.shards).toBe(420);
    expect(m.meta).toEqual({ hp: 2, power: 1, speed: 9 });
  });
  it('저장소에서 읽으면 migrated + 값 보정 + 오프라인 기준 시각 유지', () => {
    const st = new MemoryStorage();
    st.setItem(SAVE_KEY, JSON.stringify(v1));
    const r = loadSave(st, NOW);
    expect(r.status).toBe('migrated');
    const d = r.data;
    expect(d.version).toBe(2);
    expect(d.shards).toBe(420);
    expect(d.meta.speed).toBe(metaMax('speed'));
    expect(d.unlocked).toEqual(['lumi', 'harang']);
    expect(d.best.time).toBe(187);
    expect(d.ads.removed).toBe(true);
    expect(d.settings.lang).toBe('en');
    expect(d.idle.lastTickAt).toBe(NOW - 2 * 3600_000);
  });
  it('v2 는 그대로 통과, 버전 없음은 실패', () => {
    expect(migrate({ version: 2 }, NOW)).toEqual({ version: 2 });
    expect(migrate({ shards: 1 }, NOW)).toBeNull();
  });
});

describe('메타·캐릭터 능력치', () => {
  it('메타 비용은 단조 증가, 최대에서 null', () => {
    for (const m of META) {
      for (let i = 1; i < m.costs.length; i++) expect(m.costs[i]).toBeGreaterThan(m.costs[i - 1]);
      expect(metaCost(m.id, m.costs.length)).toBeNull();
    }
  });
  it('캐릭터 보정 + 메타가 반영된다', () => {
    const b = baseStats();
    expect(buildStats('lumi', {})).toEqual(b);
    const h = buildStats('harang', { hp: 2, power: 1, choice: 1, reroll: 5 });
    expect(h.maxHp).toBe(b.maxHp + 40 + 20);
    expect(h.speed).toBeCloseTo(b.speed * 0.92);
    expect(h.might).toBeCloseTo(1.05);
    expect(h.choices).toBe(4);
    expect(h.rerolls).toBe(2); // 최대치로 잘림
    const bi = buildStats('bibi', { greed: 3 });
    expect(bi.maxHp).toBe(80);
    expect(bi.goldMult).toBeCloseTo(1.3);
  });
  it('캐릭터 3종, 시작 무기가 서로 다르고 코스튬 4벌(기본+3)', () => {
    expect(CHARACTERS).toHaveLength(3);
    expect(new Set(CHARACTERS.map((c) => c.startWeapon)).size).toBe(3);
    for (const c of CHARACTERS) expect(c.palettes).toHaveLength(4);
    expect(CHARACTERS[0].unlockCost).toBe(0);
  });
});
