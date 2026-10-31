import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { chatWith, feedResident, giveToGuest, judgeTaste, maybeArriveGuest, pickNextGuest, tryMoveIn, GUEST_GAP } from '../src/core/guests';
import { harvestPlant, plantSeed } from '../src/core/garden';
import { craftItem, placeItem } from '../src/core/craft';
import { NEIGHBOR_BY_ID } from '../src/data/neighbors';
import { HOUR } from '../src/core/time';
import type { SaveState } from '../src/core/types';

const T0 = new Date('2026-10-31T09:00:00').getTime();

function withBangulGuest(): SaveState {
  const s = createInitialState(T0);
  s.tutorial = 6;
  s.neighbors.bangul.status = 'met';
  s.guest = { id: 'bangul', arrivedAt: T0, gifted: false };
  return s;
}

describe('손님 취향 판정', () => {
  it('층·식물 태그·장식 태그를 따로 판정한다', () => {
    const s = createInitialState(T0);
    const taste = NEIGHBOR_BY_ID.bangul.taste; // soil + herb + stone
    expect(judgeTaste(s, taste)).toEqual({ layer: true, plant: true, decor: false }); // 시작 클로버(herb)
    craftItem(s, 'pebble_stool');
    placeItem(s, 'pebble_stool', 'soil', 0);
    expect(judgeTaste(s, taste)).toEqual({ layer: true, plant: true, decor: true });
    expect(judgeTaste(s, NEIGHBOR_BY_ID.jagal.taste).layer).toBe(false); // 이끼 언덕 닫힘
  });
  it('자라는 중인 식물도 취향에 들어간다', () => {
    const s = createInitialState(T0);
    harvestPlant(s, 'soil', 5, T0);
    expect(judgeTaste(s, NEIGHBOR_BY_ID.bangul.taste).plant).toBe(false);
    plantSeed(s, 'soil', 1, 'clover', T0);
    expect(judgeTaste(s, NEIGHBOR_BY_ID.bangul.taste).plant).toBe(true);
  });
});

describe('건네기·이사·힌트', () => {
  it('원하는 식물이 없으면 건넬 수 없다', () => {
    const s = withBangulGuest();
    expect(giveToGuest(s)).toEqual({ ok: false, reason: 'noProduce' });
    expect(tryMoveIn(s, T0)).toEqual({ ok: false, reason: 'notGifted' });
  });
  it('건네고 칸이 안 맞으면 힌트(하나씩, 순서대로)', () => {
    const s = withBangulGuest();
    harvestPlant(s, 'soil', 5, T0); // 클로버 → 작물
    expect(giveToGuest(s).ok).toBe(true);
    const r = tryMoveIn(s, T0);
    expect(r).toEqual({ ok: true, movedIn: false, id: 'bangul', hint: 'plant', seedGift: null });
    expect(s.neighbors.bangul.hints).toEqual(['plant']);
    plantSeed(s, 'soil', 1, 'clover', T0);
    const r2 = tryMoveIn(s, T0);
    expect(r2.ok && !r2.movedIn && r2.hint).toBe('decor');
    expect(s.guest).not.toBeNull(); // 실패해도 손님은 그대로 기다림(벌 없음)
  });
  it('맞으면 이사 확정·도감 등록·다음 손님 예약', () => {
    const s = withBangulGuest();
    harvestPlant(s, 'soil', 5, T0);
    giveToGuest(s);
    plantSeed(s, 'soil', 1, 'clover', T0);
    craftItem(s, 'pebble_stool');
    placeItem(s, 'pebble_stool', 'soil', 2);
    const r = tryMoveIn(s, T0);
    expect(r).toEqual({ ok: true, movedIn: true, id: 'bangul' });
    expect(s.neighbors.bangul.status).toBe('resident');
    expect(s.neighbors.bangul.hints).toEqual(['layer', 'plant', 'decor']);
    expect(s.guest).toBeNull();
    expect(s.nextGuestAt).toBe(T0 + GUEST_GAP);
    expect(s.stats.moveIns).toBe(1);
  });
  it('닫힌 층을 좋아하는 이웃은 층 힌트부터', () => {
    const s = createInitialState(T0);
    s.guest = { id: 'jagal', arrivedAt: T0, gifted: true };
    const r = tryMoveIn(s, T0);
    expect(r.ok && !r.movedIn && r.hint).toBe('layer');
  });
});

describe('손님 도착', () => {
  it('살 층이 열린 이웃만 오고, 구할 길이 없으면 씨앗을 준다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    s.neighbors.bangul.status = 'resident';
    s.nextGuestAt = T0 + HOUR;
    expect(maybeArriveGuest(s, T0, 'clear')).toBeNull();
    const a = maybeArriveGuest(s, T0 + HOUR, 'clear');
    expect(a?.id).toBe('ttokttak'); // 흙층 + 맑은 날 좋아함
    expect(a?.seedGift).toBeNull(); // 이슬방울꽃 씨앗 보유
    expect(s.neighbors.ttokttak.status).toBe('met');
    expect(maybeArriveGuest(s, T0 + 2 * HOUR, 'clear')).toBeNull(); // 한 번에 한 손님
  });
  it('흐린 날엔 꼬물이 먼저, 원하는 꼬마딸기를 구할 길이 없으면 씨앗 선물', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    s.neighbors.bangul.status = 'resident';
    expect(pickNextGuest(s, 'cloudy')).toBe('kkomul');
    const a = maybeArriveGuest(s, T0, 'cloudy');
    expect(a?.seedGift).toBe('tinyberry');
    expect(s.seeds.tinyberry).toBe(1);
  });
  it('모든 이웃이 이사 오면 더 오지 않는다', () => {
    const s = createInitialState(T0);
    s.tutorial = 6;
    for (const k of Object.keys(s.neighbors)) s.neighbors[k].status = 'resident';
    expect(maybeArriveGuest(s, T0, 'clear')).toBeNull();
  });
});

describe('친밀도', () => {
  it('하루 한 번 대화로 +1, 좋아하는 식물로 +2, 3에서 씨앗 선물', () => {
    const s = createInitialState(T0);
    s.neighbors.bangul.status = 'resident';
    s.neighbors.bangul.intimacy = 1;
    expect(chatWith(s, 'bangul', T0)?.gained).toBe(true);
    expect(chatWith(s, 'bangul', T0 + HOUR)?.gained).toBe(false);
    expect(s.neighbors.bangul.intimacy).toBe(2);
    s.produce.clover = 1;
    const seeds = s.seeds.clover ?? 0;
    const r = feedResident(s, 'bangul');
    expect(r.ok && r.gift).toBe('clover');
    expect(s.neighbors.bangul.intimacy).toBe(4);
    expect(s.seeds.clover).toBe(seeds + 2);
    expect(chatWith(s, 'bangul', T0 + 24 * HOUR)?.gained).toBe(true);
  });
  it('이웃이 아니면 대화·선물 불가', () => {
    const s = createInitialState(T0);
    expect(chatWith(s, 'posil', T0)).toBeNull();
    expect(feedResident(s, 'posil').ok).toBe(false);
  });
});
