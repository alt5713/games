// 게임 데이터(텍스트·수치). 로직은 main.js, 여기엔 선언만 둔다.
export const ICON = { wood: '🪵', flower: '🌼', seed: '🌱', wheat: '🌾', bread: '🍞', ore: '⛏️', egg: '🥚', fish_a: '🐟', fish_b: '🐠', fish_c: '🐠', fish_d: '🐡', fish_e: '✨' };
export const ITEM_NAME = { wood: '나무', flower: '꽃', seed: '밀 씨앗', wheat: '밀', bread: '갓 구운 빵', ore: '반짝 광석', egg: '금빛 알', fish_a: '초록 크로미스', fish_b: '불꽃 천사고기', fish_c: '여우얼굴 고기', fish_d: '달빛 고기', fish_e: '황금 고기' };
export const PRICE = { wood: 3, flower: 5, seed: 1, wheat: 6, bread: 14, ore: 9, egg: 22, fish_a: 6, fish_b: 14, fish_c: 18, fish_d: 42, fish_e: 60 };
export const COST = { shelter: { wood: 6, flower: 3 }, market: { wood: 8, flower: 0 } };
export const BAG_UP = [{ cap: 15, cost: 30 }, { cap: 20, cost: 80 }, { cap: 30, cost: 160 }];
export const WAGE = { rabbit: 2 };
export const PLOT_NAME = { shelter: '쉼터 오두막', market: '장터 가판' };

export const SHOP = [
  { id: 'axe', slot: 'tool', ic: '🪓', name: '낡은 도끼', cost: 40, desc: '나무를 흔들 때 나무를 1개 더 얻어요.' },
  { id: 'boots', slot: 'shoes', ic: '👟', name: '가벼운 신발', cost: 50, desc: '이동 속도가 15% 빨라져요.' },
];
export const SLOT_NAME = { tool: '도구', shoes: '신발' };

export const SKILLS = {
  sprint: { ic: '🏃', name: '달리기', passive: true, desc: 'Shift를 누른 채 이동하면 빨라져요. 스태미나를 써요. (모바일: 🏃 버튼)', learn: '처음부터 알고 있어요' },
  lantern: { ic: '🔦', name: '손전등', desc: '주변을 밝혀요. 한 번 누르면 켜지고, 또 누르면 꺼져요. 밤에 특히 좋아요.', learn: '하루의 심부름: 모닥불에 장작 2개' },
  climb: { ic: '🧗', name: '나무 오르기', passive: true, desc: '사다리가 달린 큰 나무에 올라 캐노피 길을 걸을 수 있어요.', learn: '2장 마을 아이 다래의 부탁' },
  whistle: { ic: '🎵', name: '모모 휘파람', desc: '모모가 주변 채집물과 목적지를 반짝이는 빛기둥으로 알려줘요. (쿨타임 25초)', learn: '하루의 심부름: 꽃 3송이 건네기' },
};

export const CODEX = [
  { id: 'momo', cat: '친구', ic: '🐻', name: '구름 곰 모모', desc: '지도책을 물고 다니는 여행 길잡이. 낯을 전혀 안 가려요.' },
  { id: 'haru', cat: '친구', ic: '👵', name: '하루 할머니', desc: '꺼진 쉼표 등대를 지키던 등대지기. 차 한 잔이면 이야기가 끝나질 않아요.' },
  { id: 'rabbit', cat: '친구', ic: '🐰', name: '숲토끼 보리', desc: '불씨지기 집안의 수줍은 막내. 빛나는 버섯 수프를 제일 좋아해요.' },
  { id: 'wild', cat: '식물', ic: '🌼', name: '들꽃', desc: '길가에 피는 작은 노란 꽃. 따뜻한 날엔 향이 나요.' },
  { id: 'daisy', cat: '식물', ic: '🌸', name: '데이지', desc: '아침 이슬을 머금는 하얀 꽃. 시장에서 인기가 많아요.' },
  { id: 'glow', cat: '식물', ic: '🍄', name: '빛나는 갓버섯', desc: '어둑한 나무 그늘에서 은은하게 빛나는 버섯.' },
  { id: 'fir', cat: '식물', ic: '🌲', name: '키 큰 소나무', desc: '흔들면 마른 가지가 후두둑 떨어져요. 좋은 땔감이 돼요.' },
  { id: 'birch', cat: '식물', ic: '🌳', name: '하얀 자작나무', desc: '껍질이 종이처럼 하얘서 옛 여행자들이 편지를 썼대요.' },
  { id: 'ember1', cat: '이야기', ic: '✨', name: '반딧불 불씨', desc: '안개 숲의 첫 번째 쉼표 불씨. 손바닥 위에서 따뜻하게 깜빡여요.' },
  { id: 'duri', cat: '친구', ic: '🧑‍🌾', name: '농부 두리', desc: '언덕 마을의 농부. 씨앗은 서두르면 안 된다고 늘 말해요.' },
  { id: 'baker', cat: '친구', ic: '👨‍🍳', name: '제빵사 밀가루', desc: '마을 빵집 주인. 빵은 하룻밤 재워야 맛있대요.' },
  { id: 'windkeeper', cat: '친구', ic: '🌬️', name: '풍차지기 바람', desc: '멈춘 풍차 곁을 지키는 과묵한 산지기.' },
  { id: 'courier', cat: '친구', ic: '📮', name: '우체부 편지', desc: '언덕 마을과 동굴까지 편지를 나르는 걸음 빠른 배달꾼.' },
  { id: 'child', cat: '친구', ic: '🧒', name: '꼬마 다래', desc: '나무 타기 대장. 잃어버린 연을 찾고 있어요.' },
  { id: 'scholar', cat: '친구', ic: '🧑‍🏫', name: '동굴 학자', desc: '지하 유적을 연구하는 학자. 어둠 속에서도 책을 읽어요.' },
  { id: 'hermit', cat: '친구', ic: '🧗', name: '구름 산악인', desc: '캐노피 꼭대기에 사는 산악인. 하늘 위 차 한 잔이 일품이에요.' },
  { id: 'wheat', cat: '식물', ic: '🌾', name: '밀', desc: '씨앗을 심고 이틀을 기다리면 황금빛으로 익어요.' },
  { id: 'crystal', cat: '식물', ic: '💎', name: '깨어난 수정', desc: '동굴 깊은 곳에서 빛을 기다리던 수정. 손길에 깨어나요.' },
  { id: 'kite', cat: '이야기', ic: '🪁', name: '다래의 연', desc: '캐노피 꼭대기에 걸려 있던 알록달록한 연.' },
  { id: 'ember2', cat: '이야기', ic: '🌬️', name: '바람결 불씨', desc: '두 번째 쉼표 불씨. 풍차 날개가 돌 때마다 따뜻한 바람이 불어요.' },
  { id: 'angler', cat: '친구', ic: '🎣', name: '낚시 노인 강태', desc: '호숫가 오두막의 낚시 선생. 서두르는 물고기는 없다고 말해요.' },
  { id: 'fisher', cat: '친구', ic: '🧑‍🔧', name: '어부 물결', desc: '배를 고치고 물고기를 사 주는 부지런한 어부.' },
  { id: 'diver', cat: '친구', ic: '🤿', name: '등대지기 파랑', desc: '호수 섬 등대를 홀로 지키는 잠수부. 진주를 모으고 있어요.' },
  { id: 'fish_a', cat: '생물', ic: '🐟', name: '초록 크로미스', desc: '호숫가 얕은 곳에서 떼 지어 다니는 작은 물고기. 아무 때나 잘 물어요.' },
  { id: 'fish_b', cat: '생물', ic: '🐠', name: '불꽃 천사고기', desc: '노을처럼 붉은 지느러미. 해 질 무렵에 자주 올라와요.' },
  { id: 'fish_c', cat: '생물', ic: '🐠', name: '여우얼굴 고기', desc: '깊은 물에 사는 영리한 물고기. 배 위에서 낚기 쉬워요.' },
  { id: 'fish_d', cat: '생물', ic: '🐡', name: '달빛 고기', desc: '밤에만 수면 가까이 올라오는 은빛 물고기.' },
  { id: 'fish_e', cat: '생물', ic: '✨', name: '황금 고기', desc: '새벽 안개 속에서 아주 드물게 나타나는 전설의 물고기.' },
  { id: 'pearl', cat: '이야기', ic: '🦪', name: '물속 동굴의 진주', desc: '고요한 호수 밑 동굴에서 잠자던 진주. 등대의 불을 되살려요.' },
  { id: 'shard', cat: '이야기', ic: '✨', name: '별조각', desc: '한 장의 별조각 다섯 개를 모두 모으면 하나로 빛나요.' },
  { id: 'ember3', cat: '이야기', ic: '🌊', name: '물결빛 불씨', desc: '세 번째 쉼표 불씨. 호수의 파도처럼 천천히 일렁여요.' },
  { id: 'training', cat: '이야기', ic: '🎓', name: '수습 여행자 수료증', desc: '걷기, 줍기, 쉬기를 모두 익힌 증표. 지도책 뒷면에 도장이 찍혔어요.' },
];
export const CODEX_MILES = [{ n: 3, coins: 10 }, { n: 6, coins: 20 }, { n: 10, coins: 50 }, { n: 15, coins: 60 }, { n: 20, coins: 120 }, { n: 25, coins: 80 }, { n: 31, coins: 200 }];

export const STAGE_INFO = [
  { n: 1, name: '아침 안개 숲', note: '훈련과 마을 만들기 입문' },
  { n: 2, name: '초록 언덕 마을', note: '농사 타이밍: 씨앗을 심고 며칠 뒤 수확' },
  { n: 3, name: '고요한 호수', note: '낚시와 배 타기, 물고기 도감' },
  { n: 4, name: '옛 유적 계곡', note: '퍼즐과 점프, 숨은 방 찾기' },
  { n: 5, name: '눈꽃 산 정상', note: '온천과 별 보기로 휴식' },
];

// 훈련 과정: 어떤 순서로 해도 되고, 조건을 만족하면 자동으로 체크된다. s = state
export const TRAIN = [
  { id: 'move', t: '걸어서 이동하기', hint: 'WASD / 방향키', touch: '왼쪽 조이스틱', done: (s) => s.stat.walk >= 15 },
  { id: 'look', t: '시점 돌려보기', hint: '마우스 드래그 또는 Q·R 키', touch: '화면 드래그', done: (s) => s.flags.look },
  { id: 'view', t: '시점 모드 바꾸기', hint: 'C 키 또는 🎥 버튼', touch: '🎥 버튼', done: (s) => s.flags.view },
  { id: 'talk', t: '하루 할머니와 이야기하기', hint: '가까이 가서 E', touch: '가까이 가서 행동 버튼', done: (s) => s.metHaru },
  { id: 'shake', t: '나무를 3번 흔들기', hint: '나무 앞에서 E', touch: '나무 앞에서 행동 버튼', done: (s) => s.stat.shake >= 3 },
  { id: 'pick', t: '꽃 2송이 줍기', hint: '꽃 앞에서 E', touch: '꽃 앞에서 행동 버튼', done: (s) => s.stat.pick >= 2 },
  { id: 'inv', t: '인벤토리 열기', hint: 'I 키 또는 🎒 표시', touch: '🎒 표시 누르기', done: (s) => s.flags.inv },
  { id: 'book', t: '지도책 열기', hint: 'B 키 또는 📖 지도책', touch: '📖 지도책 누르기', done: (s) => s.flags.book },
  { id: 'sprint', t: '달려보기 (2초)', hint: 'Shift를 누른 채 이동', touch: '🏃 버튼을 누른 채 이동', done: (s) => s.flags.sprint },
  { id: 'feed', t: '모닥불에 장작 넣기', hint: '모닥불에서 E → 장작 넣기', touch: '모닥불에서 행동 → 장작 넣기', done: (s) => s.sq.wood >= 1 },
  { id: 'equip', t: '스킬을 핫바에 장착하기', hint: '인벤토리 → 장비·스킬 탭 (손전등은 장작 2개로 얻어요)', touch: '인벤토리 → 장비·스킬 탭', done: (s) => s.hotbar.some(Boolean) },
  { id: 'skill', t: '스킬 사용하기', hint: '1·2·3 키 (손전등은 F)', touch: '화면 아래 핫바 누르기', done: (s) => s.flags.skill },
  { id: 'rest', t: '모닥불에서 쉬며 저장하기', hint: '모닥불에서 E → 쉬기', touch: '모닥불에서 행동 → 쉬기', done: (s) => !!s.savedAt },
  { id: 'settings', t: '설정 창 열어보기', hint: 'O 키 또는 ⚙️', touch: '⚙️ 누르기', done: (s) => s.flags.settings },
];
export const TRAIN_REWARD = 5;
export const TRAIN_GRAD = 30;

export const VIEWS = {
  follow: { name: '추적', dist: 9, pitch: 0.42, pmin: 0.12, pmax: 1.0 },
  close: { name: '어깨너머', dist: 4.8, pitch: 0.28, pmin: 0.05, pmax: 0.8 },
  top: { name: '탑뷰', dist: 19, pitch: 1.15, pmin: 0.9, pmax: 1.4 },
  first: { name: '1인칭', dist: 0, pitch: 0, pmin: -0.7, pmax: 0.7 },
};
export const VIEW_ORDER = ['follow', 'close', 'top', 'first'];

export const PROLOGUE = [
  '도시의 불빛은 꺼질 줄 몰랐다.\n{name}의 책상 위에는 읽지 않은 메시지와 식어 버린 커피만 쌓여 있었다.',
  '야근을 마친 막차 유리창에 낯선 얼굴이 비쳤다.\n"나, 언제부터 이렇게 서두르고 있었지?"',
  '역 의자 밑에서 낡은 지도책 한 권을 주웠다.\n첫 장에는 손글씨로 이렇게 적혀 있었다.\n\n— 천천히 걸을 것. 쉬어 갈 것. 불씨를 모을 것.',
  '지도책을 펼친 순간, 따뜻한 빛이 번졌다.\n\n눈을 떴을 때, 그곳은 아침 안개가 내려앉은 숲이었다.',
];

// ---------- 육성 ----------
export const LV_MAX = 10;
export const XP_NEED = (lv) => 20 + (lv - 1) * 12; // 다음 레벨까지 필요한 경험치
export const GROWTH = {
  stamina: { ic: '💪', name: '체력', max: 5, desc: '스태미나 최대치 +15, 회복 속도 증가' },
  forage: { ic: '🧺', name: '채집 솜씨', max: 5, desc: '나무를 흔들 때 추가로 얻을 확률 +8%, 줍기 범위 증가' },
  stride: { ic: '👟', name: '걸음걸이', max: 5, desc: '이동 속도 +4%' },
  sense: { ic: '🌟', name: '감각', max: 5, desc: '휘파람 쿨타임 −3초, 빛기둥 범위 +4m' },
};
export const XP_GAIN = { shake: 2, flower: 2, mush: 5, codex: 5, train: 5, build: 15, rest: 3, sell: 1, quest: 25, ember: 60, pet: 1, grad: 40 };

// 모모 친밀도: 누적 점수 → 단계(1~5)
export const BOND_AT = [0, 3, 8, 15, 25];
export const BOND_PERK = [
  '기본 휘파람',
  '휘파람 쿨타임 −5초',
  '하루 정산 때 꽃 1송이를 물어와요',
  '휘파람 빛기둥 범위 +6m',
  '하루 정산 때 꽃 2송이 + 나무 1개를 물어와요',
];
// 보리 숙련도: 일한 날 수 → 단계(1~4)와 하루 생산량
export const BOLI_AT = [0, 3, 8, 15];
export const BOLI_OUT = [{ flower: 2, wood: 1 }, { flower: 3, wood: 1 }, { flower: 3, wood: 2 }, { flower: 4, wood: 2 }];
