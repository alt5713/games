import { describe, expect, it } from 'vitest';
import { checksum, defaultSave, encodeSave, loadSave, migrate, migrateV1, sanitize, writeSave, MemoryStorage, LIMITS, SAVE_KEY, SAVE_VER_KEY, SAVE_VERSION, type SaveV1 } from '../../src/core/save';
import { capAmount } from '../../src/core/idle';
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
    expect(d.version).toBe(3);
    expect(d.shards).toBe(420);
    expect(d.meta.speed).toBe(metaMax('speed'));
    expect(d.unlocked).toEqual(['lumi', 'harang']);
    expect(d.best.time).toBe(187);
    expect(d.ads.removed).toBe(true);
    expect(d.settings.lang).toBe('en');
    expect(d.idle.lastTickAt).toBe(NOW - 2 * 3600_000);
  });
  it('v2 는 v3 로, 버전 없음은 실패', () => {
    expect(migrate({ version: 2 }, NOW)).toEqual({ version: 3 });
    expect(migrate({ version: 3 }, NOW)).toEqual({ version: 3 });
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

describe('저장 변조 방어 (v3 체크섬·범위 검사)', () => {
  const v2 = {
    version: 2, shards: 777, meta: { hp: 1 }, unlocked: ['lumi', 'bibi'], selected: 'bibi', costume: {},
    idle: { level: 2, stored: 5, lastTickAt: NOW, lastSeenAt: NOW }, best: { time: 200, kills: 90, level: 12 },
    stats: { runs: 4, wins: 0, totalKills: 300, totalShards: 900 }, ads: { removed: false, runsSinceInterstitial: 1 }, purchases: [],
    settings: { lang: 'en', sound: false, shake: true, lowFx: false },
  };

  it('쓰면 { version, sum, data } 봉투 + 체크섬 + 버전 표식', () => {
    const st = new MemoryStorage();
    const d = defaultSave(NOW);
    d.shards = 42;
    writeSave(st, d);
    const raw = JSON.parse(st.getItem(SAVE_KEY)!);
    expect(raw.version).toBe(SAVE_VERSION);
    expect(raw.sum).toBe(checksum(JSON.stringify(raw.data)));
    expect(raw.data.shards).toBe(42);
    expect(st.getItem(SAVE_VER_KEY)).toBe('3');
    expect(loadSave(st, NOW).status).toBe('loaded');
  });

  it('본문을 고치면(체크섬 불일치) 변조: 백업 후 새로 시작, 설정만 유지', () => {
    const st = new MemoryStorage();
    const d = defaultSave(NOW, 'en');
    d.shards = 10;
    d.settings.sound = false;
    writeSave(st, d);
    const text = st.getItem(SAVE_KEY)!;
    st.setItem(SAVE_KEY, text.replace('"shards":10', '"shards":999999'));
    const r = loadSave(st, NOW);
    expect(r.status).toBe('tampered');
    expect(r.data.shards).toBe(0);
    expect(r.data.settings).toMatchObject({ lang: 'en', sound: false });
    expect(st.getItem(`${SAVE_KEY}.tampered`)).toContain('999999');
  });

  it('체크섬은 내용에 민감하고 결정적이다', () => {
    expect(checksum('a')).toBe(checksum('a'));
    expect(checksum('{"shards":1}')).not.toBe(checksum('{"shards":2}'));
    expect(checksum('x')).toMatch(/^[0-9a-f]{14}$/);
  });

  it('v2(체크섬 없음) → v3 마이그레이션: 값 유지, 다음 저장부터 봉투', () => {
    const st = new MemoryStorage();
    st.setItem(SAVE_KEY, JSON.stringify(v2));
    const r = loadSave(st, NOW);
    expect(r.status).toBe('migrated');
    expect(r.data).toMatchObject({ version: 3, shards: 777, selected: 'bibi', best: { time: 200 }, settings: { lang: 'en' } });
    writeSave(st, r.data);
    const again = loadSave(st, NOW);
    expect(again.status).toBe('loaded');
    expect(again.data).toEqual(r.data);
  });

  it('v1 → v2 → v3 연쇄 마이그레이션', () => {
    const st = new MemoryStorage();
    st.setItem(SAVE_KEY, JSON.stringify({ version: 1, coins: 50, upgrades: { health: 1 }, unlocked: ['lumi'], bestTime: 30, lastOnline: NOW }));
    const r = loadSave(st, NOW);
    expect(r.status).toBe('migrated');
    expect(r.data).toMatchObject({ version: 3, shards: 50, meta: { hp: 1 }, best: { time: 30 } });
  });

  it('v3 를 쓴 뒤 옛 탭(v2 코드)이 체크섬 없이 덮어써도 진행을 잃지 않는다 (셀프 리뷰 #1)', () => {
    const st = new MemoryStorage();
    writeSave(st, defaultSave(NOW));
    st.setItem(SAVE_KEY, JSON.stringify({ ...v2, shards: 5000, stats: { ...v2.stats, runs: 40 } }));
    const r = loadSave(st, NOW);
    expect(r.status).toBe('migrated');
    expect(r.data.shards).toBe(5000);
    expect(r.data.stats.runs).toBe(40);
  });

  it('봉투를 떼어 낸 v3 본문·깨진 봉투는 변조 (셀프 리뷰 #2)', () => {
    const st = new MemoryStorage();
    st.setItem(SAVE_KEY, JSON.stringify({ ...defaultSave(NOW), shards: 9_999_999 }));
    expect(loadSave(st, NOW)).toMatchObject({ status: 'tampered', data: { shards: 0 } });
    st.setItem(SAVE_KEY, JSON.stringify({ version: 3, sum: 'abc', data: 'oops' }));
    expect(loadSave(st, NOW).status).toBe('tampered');
    expect(st.getItem(`${SAVE_KEY}.tampered`)).toContain('oops');
  });

  it('체크섬이 맞아도 범위 밖 값은 잘린다 (별조각 상한·완주 ≤ 판 수·연습실 한도)', () => {
    const st = new MemoryStorage();
    const d = defaultSave(NOW) as unknown as Record<string, unknown>;
    Object.assign(d, {
      shards: 1e15,
      stats: { runs: 3, wins: 50, totalKills: -4, totalShards: 1 },
      idle: { level: 1, stored: 1e9, lastTickAt: NOW, lastSeenAt: NOW },
      best: { time: 120, kills: 1e12, level: 5 },
    });
    st.setItem(SAVE_KEY, encodeSave(d as never));
    const r = loadSave(st, NOW);
    expect(r.status).toBe('loaded');
    expect(r.data.shards).toBe(LIMITS.shards);
    expect(r.data.stats.wins).toBe(3);
    expect(r.data.stats.totalKills).toBe(0);
    expect(r.data.idle.stored).toBe(capAmount(1, 120));
    expect(r.data.best.kills).toBe(LIMITS.kills);
  });

  it('봉투 안의 data 가 미래 버전이면 손상 처리', () => {
    const st = new MemoryStorage();
    const data = { version: 99 };
    st.setItem(SAVE_KEY, JSON.stringify({ version: 99, sum: checksum(JSON.stringify(data)), data }));
    expect(loadSave(st, NOW).status).toBe('corrupt');
  });
});
