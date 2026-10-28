import { describe, expect, it } from 'vitest';
import { TABLES, fmtTime, type StringKey } from '../../src/core/i18n';
import { xpToNext } from '../../src/core/stats';
import { ENEMIES, ENEMY_KINDS } from '../../src/data/enemies';
import { BOSS_EVENTS, RUN_DURATION, SWARMS, WAVES, hpScale } from '../../src/data/waves';
import { WEAPONS, WEAPON_IDS } from '../../src/data/weapons';
import { PASSIVES, PASSIVE_IDS } from '../../src/data/passives';
import { CHARACTERS } from '../../src/data/characters';
import { META } from '../../src/data/meta';
import { PASSIVE_ICONS, WEAPON_ICONS } from '../../src/ui/icons';

/** Phase 1 보강: 데이터 표끼리의 참조·형식이 어긋나지 않는지 */
describe('데이터 무결성', () => {
  const keys = new Set(Object.keys(TABLES.ko));
  const has = (k: StringKey) => keys.has(k);

  it('모든 이름/설명 키가 문자열 테이블에 있다', () => {
    for (const id of ENEMY_KINDS) expect(has(ENEMIES[id].nameKey), id).toBe(true);
    for (const id of WEAPON_IDS) expect(has(WEAPONS[id].nameKey) && has(WEAPONS[id].descKey), id).toBe(true);
    for (const id of PASSIVE_IDS) expect(has(PASSIVES[id].nameKey) && has(PASSIVES[id].descKey), id).toBe(true);
    for (const c of CHARACTERS) expect(has(c.nameKey) && has(c.descKey), c.id).toBe(true);
    for (const m of META) expect(has(m.nameKey) && has(m.descKey), m.id).toBe(true);
  });

  it('무기·패시브마다 아이콘이 있다', () => {
    for (const id of WEAPON_IDS) expect(WEAPON_ICONS[id], id).toMatch(/^<svg/);
    for (const id of PASSIVE_IDS) expect(PASSIVE_ICONS[id], id).toMatch(/^<svg/);
  });

  it('ko/en 자리표시자({x})가 같다', () => {
    const ph = (s: string) => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort();
    for (const k of keys) expect(ph(TABLES.en[k as StringKey]), k).toEqual(ph(TABLES.ko[k as StringKey]));
  });

  it('웨이브·무리·보스 이벤트는 존재하는 적과 런 시간 안을 가리킨다', () => {
    for (const w of WAVES) {
      for (const k of Object.keys(w.weights)) expect(ENEMY_KINDS, k).toContain(k);
      expect(w.rate).toBeGreaterThan(0);
      expect(w.maxAlive).toBeLessThanOrEqual(300);
    }
    for (const s of SWARMS) {
      expect(ENEMY_KINDS).toContain(s.kind);
      expect(s.at).toBeLessThan(RUN_DURATION);
    }
    for (const b of BOSS_EVENTS) {
      expect(ENEMIES[b.kind].boss).toBe(true);
      expect(b.at).toBeLessThan(RUN_DURATION);
    }
  });

  it('캐릭터 시작 무기는 존재하는 무기', () => {
    for (const c of CHARACTERS) expect(WEAPON_IDS).toContain(c.startWeapon);
  });

  it('경험치 요구량·체력 배율은 단조 증가', () => {
    for (let l = 1; l < 60; l++) expect(xpToNext(l + 1)).toBeGreaterThan(xpToNext(l));
    for (let t = 0; t < RUN_DURATION; t += 10) expect(hpScale(t + 10)).toBeGreaterThan(hpScale(t));
    expect(hpScale(0)).toBe(1);
  });

  it('fmtTime', () => {
    expect(fmtTime(0)).toBe('0:00');
    expect(fmtTime(65.9)).toBe('1:05');
    expect(fmtTime(-3)).toBe('0:00');
    expect(fmtTime(300)).toBe('5:00');
  });
});
