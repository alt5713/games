import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { coachStep, type CoachView } from '../src/ui/coach';
import { TUT } from '../src/core/daily';
import { harvestPlant } from '../src/core/garden';
import { giveToGuest } from '../src/core/guests';
import { plantSeed } from '../src/core/garden';
import { craftItem } from '../src/core/craft';
import { t, setLang } from '../src/i18n';

const T0 = new Date('2026-10-31T10:00:00').getTime();
const view = (over: Partial<CoachView> = {}): CoachView => ({
  state: createInitialState(T0), now: T0, mode: 'view', layer: 'soil', selSeed: null, selItem: null, decorTab: 'inv', fog: false, modalActs: null, ...over,
});

describe('처음 안내(손가락)', () => {
  it('김 서림이면 문지르기 손가락', () => {
    expect(coachStep(view({ fog: true }))).toMatchObject({ sel: 'canvas.fog', rub: true, text: 'tutWipe' });
  });
  it('물 단계: [물] 버튼 → (흙층이 아니면 층 이동) → 흙 칸', () => {
    const v = view();
    v.state.tutorial = TUT.WATER;
    expect(coachStep(v).sel).toBe('[data-act=mode-water]');
    expect(coachStep({ ...v, mode: 'water', layer: 'sky' }).sel).toBe('[data-act=layer-down]');
    expect(coachStep({ ...v, mode: 'water' }).sel).toBe('[data-cell="soil:0"] .cell-hit');
  });
  it('창이 열려 있으면 그 안의 버튼(건네기 우선, 없으면 닫기)', () => {
    const v = view();
    v.state.tutorial = TUT.GIVE;
    expect(coachStep({ ...v, modalActs: ['close-modal', 'give'] }).sel).toContain('give');
    expect(coachStep({ ...v, modalActs: ['close-modal'] }).sel).toContain('close-modal');
  });
  it('집 꾸미기 단계: 심기 → 씨앗 고르기 → 칸, 그다음 꾸미기 → 만들기 → 가구 → 칸', () => {
    const s = createInitialState(T0);
    s.tutorial = TUT.HOME;
    s.guest = { id: 'bangul', arrivedAt: T0, gifted: false };
    harvestPlant(s, 'soil', 5, T0);
    expect(coachStep(view({ state: s })).sel).toBe('.bubble');
    giveToGuest(s);
    expect(coachStep(view({ state: s })).sel).toBe('[data-act=mode-plant]');
    expect(coachStep(view({ state: s, mode: 'plant' })).sel).toBe('[data-seed="clover"]');
    expect(coachStep(view({ state: s, mode: 'plant', selSeed: 'clover' })).sel).toMatch(/data-cell="soil:\d+"/);
    plantSeed(s, 'soil', 0, 'clover', T0);
    expect(coachStep(view({ state: s })).sel).toBe('[data-act=mode-decor]');
    expect(coachStep(view({ state: s, mode: 'decor' })).sel).toBe('[data-act=dtab-craft]');
    expect(coachStep(view({ state: s, mode: 'decor', decorTab: 'craft' })).sel).toBe('[data-act="craft:pebble_stool"]');
    craftItem(s, 'pebble_stool');
    expect(coachStep(view({ state: s, mode: 'decor', decorTab: 'inv' })).sel).toBe('[data-item="pebble_stool"]');
    expect(coachStep(view({ state: s, mode: 'decor', selItem: 'pebble_stool' })).sel).toMatch(/data-cell="soil:\d+"/);
  });
  it('안내가 끝나면 손가락 없음', () => {
    const v = view();
    v.state.tutorial = TUT.DONE;
    expect(coachStep(v).sel).toBeNull();
  });
  it('안내 글은 짧다(한국어 30자 이내)', () => {
    setLang('ko');
    for (const k of ['tutWipe', 'tutWater', 'tutWaterSoil', 'tutGreet', 'tutHarvest', 'tutGive', 'tutHomePlant', 'tutHomeCraft', 'tutHomeDecor'] as const) {
      expect(t(k).length, k).toBeLessThanOrEqual(30);
    }
  });
});
