import type { DecorTag, L10n, NeighborDef, PlantTag } from '../core/types';

/** 이웃 '병톨이' 8명. 모두 사물·식물에서 태어난 오리지널 생물. */
export const NEIGHBORS: NeighborDef[] = [
  {
    id: 'bangul', name: { ko: '방울', en: 'Droplet' }, hello: { ko: '똑똑! 병 안이 궁금해요.', en: 'Knock knock! I wonder what is inside.' }, color: '#a9d8f0',
    desc: { ko: '동그란 물방울 아이. 작은 잎 모자를 쓰고 눈이 반짝인다. 가장 먼저 와서 병 안내를 맡는다.', en: 'A round water-drop kid in a tiny leaf hat. The first to arrive and your guide.' },
    wantPlant: 'clover', taste: { layer: 'soil', plantTag: 'herb', decorTag: 'stone' }, weather: [],
    lines: [
      { ko: '병이 반짝반짝해졌어요! 고마워요.', en: 'The bottle is sparkling! Thank you.' },
      { ko: '오늘은 어떤 씨앗을 심을까요?', en: 'Which seed shall we plant today?' },
      { ko: '식물은 절대 시들지 않아요. 천천히 와도 돼요.', en: "Plants never wilt. Take your time." },
    ],
  },
  {
    id: 'kkomul', name: { ko: '꼬물', en: 'Wiggle' }, hello: { ko: '저… 들어가도 될까요?', en: 'Um... may I come in?' }, color: '#f7f3ea',
    desc: { ko: '가는 뿌리 다리가 달린 작은 무 뿌리 생물. 흰 몸통에 연두 잎. 수줍고 늘 꼬물거린다.', en: 'A tiny radish-root creature with thin root legs, white body and lime leaves. Shy and wiggly.' },
    wantPlant: 'tinyberry', taste: { layer: 'soil', plantTag: 'fruit', decorTag: 'soft' }, weather: ['cloudy'],
    lines: [
      { ko: '저, 저기… 흙이 따뜻해서 좋아요.', en: 'Um... the soil is warm. I like it.' },
      { ko: '(꼬물꼬물)', en: '(wiggle wiggle)' },
      { ko: '열매 냄새가 나면 마음이 놓여요.', en: 'The smell of berries calms me.' },
    ],
  },
  {
    id: 'jagal', name: { ko: '자갈 할배', en: 'Grandpa Pebble' }, hello: { ko: '허허, 쉬어 갈 곳을 찾는다네.', en: 'Ho ho, I am looking for a place to rest.' }, color: '#b9b4ad',
    desc: { ko: '둥글넓적한 회색 조약돌 할아버지. 이끼 눈썹과 작은 이끼 모자. 언제나 느긋하다.', en: 'A broad grey pebble grandpa with moss eyebrows and a moss cap. Never in a hurry.' },
    wantPlant: 'mossball', taste: { layer: 'moss', plantTag: 'moss', decorTag: 'seat' }, weather: ['fog'],
    lines: [
      { ko: '허허, 천천히 하게나. 병 속 시간은 느긋하다네.', en: 'Ho ho, slow down. Time in the bottle is gentle.' },
      { ko: '이 병이 처음 생겼을 때 이야기를 해 줄까?', en: 'Shall I tell you how this bottle began?' },
      { ko: '앉아서 이끼 자라는 소리를 듣는 게 낙이지.', en: 'I love sitting and listening to moss grow.' },
    ],
  },
  {
    id: 'solsol', name: { ko: '솔솔', en: 'Conelet' }, hello: { ko: '솔솔~ 나무 냄새가 나요!', en: 'Sniff~ I smell wood!' }, color: '#b98a5e',
    desc: { ko: '솔방울 비늘 옷을 입은 통통한 아이. 나무 냄새를 맡으면 비늘이 활짝 열린다.', en: 'A chubby kid wearing a pinecone-scale coat. Its scales open at the smell of wood.' },
    wantPlant: 'tinyapple', taste: { layer: 'moss', plantTag: 'tree', decorTag: 'wood' }, weather: ['clear'],
    lines: [
      { ko: '나무 냄새! 비늘이 간질간질해요.', en: 'Wood smell! My scales tickle.' },
      { ko: '언젠가 병 속에 숲을 만들고 싶어요.', en: 'Someday I want a forest in this bottle.' },
      { ko: '바람이 불면 솔솔 소리가 나요.', en: 'I rustle softly when the air moves.' },
    ],
  },
  {
    id: 'ttokttak', name: { ko: '똑딱', en: 'Ticktock' }, hello: { ko: '똑딱똑딱, 딱 맞춰 왔어요!', en: 'Tick-tock, right on time!' }, color: '#d9c08a',
    desc: { ko: '해바라기씨 모양 몸에 시계바늘 무늬가 있는 씨앗 생물. 시간을 잘 알려 준다.', en: 'A seed-shaped creature with clock-hand stripes. Always knows the time.' },
    wantPlant: 'dewbell', taste: { layer: 'soil', plantTag: 'flower', decorTag: 'path' }, weather: ['clear'],
    lines: [
      { ko: '똑딱똑딱, 다음 수확까지 조금만 기다려요.', en: 'Tick-tock, just a little until the next harvest.' },
      { ko: '길이 있으면 산책 시간을 지킬 수 있어요.', en: 'With a path I can keep my walking schedule.' },
      { ko: '아침 이슬은 6시쯤 맺혀요.', en: 'Morning dew forms around six.' },
    ],
  },
  {
    id: 'bandikong', name: { ko: '반디콩', en: 'Glowbean' }, hello: { ko: '반짝! 어두운 곳을 밝혀 줄게요.', en: 'Blink! I can light up dark spots.' }, color: '#a8d878',
    desc: { ko: '꼬투리 모양 연두 몸에 꼬리 끝이 노랗게 빛나는 콩 생물. 밤 산책을 좋아한다.', en: 'A pod-shaped green bean whose tail tip glows yellow. Loves night walks.' },
    wantPlant: 'lanternflower', taste: { layer: 'moss', plantTag: 'flower', decorTag: 'light' }, weather: ['cloudy', 'rain'],
    lines: [
      { ko: '반짝! 제 꼬리 보셨어요?', en: 'Glow! Did you see my tail?' },
      { ko: '어두운 밤에도 불빛이 있으면 무섭지 않아요.', en: "With a little light, nights aren't scary." },
      { ko: '초롱꽃이랑 저는 친구예요.', en: 'Lantern blooms and I are friends.' },
    ],
  },
  {
    id: 'banjjak', name: { ko: '반짝', en: 'Prism' }, hello: { ko: '와, 햇빛이 무지개가 돼요!', en: 'Wow, sunlight turns into rainbows!' }, color: '#e7d6ff',
    desc: { ko: '색유리 조각으로 된 작은 결정 생물. 햇빛을 받으면 무지개를 흩뿌린다. 낮을 좋아한다.', en: 'A tiny crystal creature made of colored glass. Scatters rainbows in sunlight.' },
    wantPlant: 'glassblossom', taste: { layer: 'sky', plantTag: 'flower', decorTag: 'sparkle' }, weather: ['clear', 'rainbow'],
    lines: [
      { ko: '햇빛이다! 무지개 만들어 줄게요.', en: 'Sunlight! Let me make you a rainbow.' },
      { ko: '유리병이랑 저는 먼 친척이래요.', en: "They say the bottle and I are distant cousins." },
      { ko: '반짝이는 건 다 좋아요.', en: 'I love everything that sparkles.' },
    ],
  },
  {
    id: 'posil', name: { ko: '포실', en: 'Puff' }, hello: { ko: '둥실둥실… 폭신한 곳이 있나요?', en: 'Floaty... is there a soft spot here?' }, color: '#ffffff',
    desc: { ko: '솜뭉치 같은 하얀 안개·구름 생물. 둥실둥실 떠다니고, 습한 날 더 커진다.', en: 'A cotton-ball cloud creature that floats about and grows on damp days.' },
    wantPlant: 'cloudcotton', taste: { layer: 'sky', plantTag: 'herb', decorTag: 'soft' }, weather: ['rain', 'fog', 'snow'],
    lines: [
      { ko: '둥실… 오늘은 몸이 가벼워요.', en: 'Float... I feel light today.' },
      { ko: '비 오는 날엔 조금 커져요. 부끄러워요.', en: 'I get bigger on rainy days. How embarrassing.' },
      { ko: '푹신한 곳에서 낮잠 자고 싶어요.', en: 'I want a nap somewhere fluffy.' },
    ],
  },
];

export const NEIGHBOR_BY_ID: Record<string, NeighborDef> = Object.fromEntries(NEIGHBORS.map((n) => [n.id, n]));

export const PLANT_TAG_HINTS: Record<PlantTag, L10n> = {
  flower: { ko: '꽃 향기가 나는 칸이면 좋겠어요.', en: 'A spot that smells of flowers, please.' },
  herb: { ko: '싱그러운 풀 내음이 나는 칸이 좋아요.', en: 'I like spots with a fresh grassy smell.' },
  fruit: { ko: '달콤한 열매가 열리는 칸이 좋아요.', en: 'I like spots where sweet fruit grows.' },
  mushroom: { ko: '그늘진 버섯 곁이 마음이 편해요.', en: 'I feel at ease beside shady mushrooms.' },
  moss: { ko: '보들보들 이끼 곁이 좋아요.', en: 'I like to be near soft moss.' },
  vine: { ko: '덩굴이 감아 오르는 칸이 좋아요.', en: 'I like spots with climbing vines.' },
  tree: { ko: '작은 나무 그늘이 있으면 좋겠어요.', en: 'I would love the shade of a little tree.' },
};

export const DECOR_TAG_HINTS: Record<DecorTag, L10n> = {
  stone: { ko: '단단한 돌로 만든 것이 곁에 있으면 든든해요.', en: 'Something made of sturdy stone makes me feel safe.' },
  light: { ko: '따뜻한 불빛이 있으면 좋겠어요.', en: 'I wish there were a warm light.' },
  seat: { ko: '편히 앉아 쉴 곳이 있으면 좋겠어요.', en: 'I need somewhere comfy to sit.' },
  water: { ko: '졸졸 물소리가 나는 것이 좋아요.', en: 'I like the sound of trickling water.' },
  soft: { ko: '푹신푹신한 것이 있으면 좋겠어요.', en: 'Something soft and fluffy would be nice.' },
  path: { ko: '걸어 다닐 수 있는 길이 있으면 좋겠어요.', en: 'I would like a path to walk on.' },
  sparkle: { ko: '반짝반짝 빛나는 것이 좋아요.', en: 'I love things that sparkle.' },
  wood: { ko: '나무 냄새가 나는 물건이 좋아요.', en: 'I like things that smell of wood.' },
};
