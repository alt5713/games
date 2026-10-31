import type { Product } from './types';

/** 상점 목록 — 예시 데이터. 가챠·뽑기, 능력 차이 아이템, 성장 시간 단축 판매, 구독 없음. */
export const CATALOG: Product[] = [
  { id: 'remove_ads', priceKrw: 5900, kind: 'remove_ads', name: { ko: '광고 제거(영구)', en: 'Remove ads (forever)' }, desc: { ko: '보상형 광고 자리 외의 광고를 모두 숨겨요.', en: 'Hides all ads except optional rewarded ones.' } },
  { id: 'bottle_gourd', priceKrw: 2500, kind: 'cosmetic', name: { ko: "병 모양 '호리병'", en: "Bottle shape 'Gourd'" }, desc: { ko: '잘록한 허리의 병 모양', en: 'A bottle with a narrow waist' } },
  { id: 'bottle_lamp', priceKrw: 2900, kind: 'cosmetic', name: { ko: "병 모양 '램프 유리'", en: "Bottle shape 'Lamp Glass'" }, desc: { ko: '밤에 은은하게 빛나는 병', en: 'Glows softly at night' } },
  { id: 'window_rainy', priceKrw: 1500, kind: 'cosmetic', name: { ko: "창가 배경 '비 오는 창가'", en: "Window 'Rainy Sill'" }, desc: { ko: '빗방울 맺힌 창가', en: 'A window with raindrops' } },
  { id: 'window_snowy', priceKrw: 1500, kind: 'cosmetic', name: { ko: "창가 배경 '눈 쌓인 창가'", en: "Window 'Snowy Sill'" }, desc: { ko: '하얗게 눈 쌓인 창가', en: 'A snowy white window' } },
  { id: 'cork_set', priceKrw: 1200, kind: 'cosmetic', name: { ko: '병 마개 장식 세트', en: 'Cork decoration set' }, desc: { ko: '리본과 코르크 조각', en: 'Ribbon and cork pieces' } },
  { id: 'light_pack', priceKrw: 2200, kind: 'cosmetic', name: { ko: '작은 조명 팩', en: 'Little light pack' }, desc: { ko: '병 속 반딧불 전구가 늘어나요', en: 'More firefly bulbs in the bottle' } },
  { id: 'second_shelf', priceKrw: 3300, kind: 'convenience', name: { ko: '두 번째 병 선반', en: 'Second bottle shelf' }, desc: { ko: '병 하나 더 놓는 자리(다음 업데이트에서 사용)', en: 'Room for another bottle (used in a later update)' } },
  { id: 'storage_plus', priceKrw: 1500, kind: 'convenience', name: { ko: '재료 보관함 확장', en: 'Storage expansion' }, desc: { ko: '재료마다 50 → 99개', en: '50 → 99 per material' } },
  { id: 'photo_pack', priceKrw: 1200, kind: 'cosmetic', name: { ko: '사진 필터·액자 팩', en: 'Photo filter & frame pack' }, desc: { ko: '레이스·별빛 액자와 따뜻한 필터', en: 'Lace & starlight frames, warm filter' } },
  { id: 'supporter', priceKrw: 9900, kind: 'supporter', name: { ko: '후원자 팩', en: 'Supporter pack' }, desc: { ko: '광고 제거 + 금빛 병 라벨', en: 'Remove ads + golden bottle label' } },
];

/** 기능 플래그. '빨리 자라기/물뿌리개 한 번 더' 보상형 광고는 대표님 결정 전까지 꺼 둔다. */
export const FEATURE_FLAGS = {
  rewardedSeedBag: true,
  rewardedFastGrow: false,
};
