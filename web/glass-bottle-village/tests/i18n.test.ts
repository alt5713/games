import { describe, it, expect } from 'vitest';
import { STR } from '../src/i18n';
import { NEIGHBORS } from '../src/data/neighbors';
import { PLANTS } from '../src/data/plants';
import { ITEMS } from '../src/data/items';

const vars = (s: string) => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort();

describe('문구 표', () => {
  it('모든 문구에 한국어·영어가 있고, 채울 자리({n} 등)가 두 언어에서 같다', () => {
    for (const [k, v] of Object.entries(STR) as [string, { ko: string; en: string }][]) {
      expect(v.ko.trim(), k).not.toBe('');
      expect(v.en.trim(), k).not.toBe('');
      expect(vars(v.ko), k).toEqual(vars(v.en));
    }
  });
  it('한국어 문구에 영어 단어가 섞이지 않는다(Mock·iPhone 등 고유 표기 제외)', () => {
    const allow = /Mock|iPhone|Safari|Android|Chrome|StarRoad|PNG|Enter/g;
    for (const [k, v] of Object.entries(STR) as [string, { ko: string }][]) {
      expect(v.ko.replace(allow, '').replace(/\{\w+\}/g, ''), k).not.toMatch(/[A-Za-z]{3,}/);
    }
  });
  it('이웃 8명 모두 첫 인사 대사가 있고 짧다', () => {
    expect(NEIGHBORS).toHaveLength(8);
    for (const n of NEIGHBORS) {
      expect(n.hello.ko.length, n.id).toBeLessThanOrEqual(20);
      expect(n.hello.en.length, n.id).toBeGreaterThan(0);
    }
  });
  it('식물·가구 이름도 두 언어 모두 있다', () => {
    for (const x of [...PLANTS, ...ITEMS]) { expect(x.name.ko).not.toBe(''); expect(x.name.en).not.toBe(''); }
  });
});

describe('Phase 6~8 저장 필드·밸런스 값', async () => {
  const { migrate } = await import('../src/core/save');
  const { createInitialState } = await import('../src/core/state');
  const { GUEST_GAP } = await import('../src/core/guests');
  const { HOUR } = await import('../src/core/time');
  const { LAYERS } = await import('../src/data/layers');
  it('옛 저장에 bigText·calm이 없으면 false로 채운다', () => {
    const raw = createInitialState(0) as unknown as Record<string, unknown>;
    delete raw.bigText; delete raw.calm;
    const s = migrate(raw, 0);
    expect(s.bigText).toBe(false);
    expect(s.calm).toBe(false);
  });
  it('밸런스 예시 값(시뮬레이션으로 조정): 손님 간격 36시간, 층 열기 조건', () => {
    expect(GUEST_GAP).toBe(36 * HOUR);
    expect(LAYERS.map((l) => [l.needResidents, l.needHarvests])).toEqual([[0, 0], [1, 3], [4, 15]]);
  });
});
