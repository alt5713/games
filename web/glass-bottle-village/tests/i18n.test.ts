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

describe('한국어 조사 자동 고르기', async () => {
  const { josa, t, setLang, STR: S } = await import('../src/i18n');
  it('받침에 따라 이/가, 을/를, 으로/로를 고른다', () => {
    expect(josa('방울이(가) 왔어요')).toBe('방울이 왔어요');
    expect(josa('자갈 할배이(가) 왔어요')).toBe('자갈 할배가 왔어요');
    expect(josa('클로버 새싹을(를) 심었어요')).toBe('클로버 새싹을 심었어요');
    expect(josa('조약돌 의자을(를) 만들었어요')).toBe('조약돌 의자를 만들었어요');
    expect(josa('하늘정원이(가) 열렸어요')).toBe('하늘정원이 열렸어요');
    expect(josa('이끼 언덕이(가) 열렸어요')).toBe('이끼 언덕이 열렸어요');
    expect(josa('물으로(로)')).toBe('물로');
    expect(josa('숲으로(로)')).toBe('숲으로');
  });
  it('화면에 나가는 문구에는 "이(가)", "을(를)" 같은 자리표시가 남지 않는다', () => {
    setLang('ko');
    for (const k of Object.keys(S) as (keyof typeof S)[]) {
      for (const name of ['방울', '자갈 할배', '포실', '이슬방울꽃']) {
        const out = t(k, { name, plant: name, n: 2, t: '1시간', r: 1, h: 3, max: 5, s: '봄', w: '맑음', clock: '9:00', price: '1,000', f: '기본' });
        expect(out, k).not.toMatch(/\((이|가|을|를|은|는|과|와)\)/);
      }
    }
  });
});
