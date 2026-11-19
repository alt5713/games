(function (root) {
  const nav = root.navigator || {};
  const LANG = String((nav.languages && nav.languages[0]) || nav.language || '').toLowerCase().startsWith('ko') ? 'ko' : 'en';
  const EN = {
    'Tiny Dash — 귀여운 복셀 동물들과 함께 도로, 강, 철길을 건너며 최고 기록에 도전하는 3D 캐주얼 브라우저 게임.': 'Tiny Dash: hop cute voxel animals across roads, rivers and railways and chase your best score. A 3D casual browser game.',
    '귀여운 복셀 친구들과 차도·강·철길을 뛰어넘는 3D 캐주얼 게임. 너무 오래 머뭇거리면 허리케인이 찾아와요!': 'Hop cute voxel friends across roads, rivers and railways. Wait too long and the hurricane comes!',
    '점수': 'Score', '클릭하여 테마 변경': 'Click to change theme', '스테이지': 'Stage', '소리 켜기/끄기 (M)': 'Sound on/off (M)',
    '오늘의 목표': "Today's goal", '⬆ 앞으로 · ⬅ ➡ 옆으로': '⬆ Forward · ⬅ ➡ Sideways', '탭: 앞으로 · 밀기: 방향': 'Tap: forward · Swipe: turn',
    '🚗 차 · 🚆 기차 · 🌊 물 조심! 통나무는 밟아요': '🚗 Cars · 🚆 trains · 🌊 water! Hop on the logs',
    '방향키 또는 W, A, S, D로 점프 · M 소리': 'Arrow keys or W, A, S, D to hop · M sound',
    '캐릭터 선택': 'Choose a character', '매 판 랜덤 캐릭터 (Random)': 'Random character each run', '스킨 바꾸기': 'Change skin',
    '개구리': 'Frog', '노랑 병아리': 'Yellow duckling', '갈색 암탉': 'Brown hen', '아기돼지': 'Piglet', '펭귄': 'Penguin',
    '🏆 최고': '🏆 Best', '게임 오버': 'Game over', '이번 점수': 'Score', '최고 기록': 'Best', '다시 시작하기 🔄': 'Play again 🔄', 'Space · Enter로 다시 시작': 'Space · Enter to restart',
    '광고 보고 이어하기 (자리표시자)': 'Watch an ad to continue (placeholder)', '광고 자리 (비활성 자리표시자)': 'Ad space (inactive placeholder)',
    '봄날 초원': 'Spring Meadow', '겨울 설원': 'Winter Snowfield', '석양 사막': 'Sunset Desert', '네온 사이버': 'Neon Cyber',
    '스킨: ': 'Skin: ', '다음 스킨: ': 'Next skin: ', '다음 스킨 ': 'Next skin ', '테마는 판을 시작하기 전에 바꿀 수 있어요': 'You can change the theme before a run starts',
    '🏆 신기록!': '🏆 New best!', '오늘의 목표 달성!': "Today's goal done!", '오늘의 목표: ': "Today's goal: ", '🎨 새 스킨 해금: ': '🎨 New skin unlocked: ',
    '스테이지 클리어!': 'Stage clear!', '스테이지 ': 'Stage ', ' · 속도 업!': ' · Speed up!', ' 보너스': ' bonus',
    '허리케인에 휩쓸려 날아갔어요!': 'Blown away by the hurricane!', '달리는 차에 부딪혔습니다!': 'Hit by a car!', '차에 부딪혔습니다!': 'Hit by a car!',
    '강물 밖으로 떠내려갔습니다!': 'Swept down the river!', '강물에 빠져 익사했습니다!': 'Fell into the river!', '초고속 열차에 치였습니다!': 'Hit by a high-speed train!',
    '한 판에 20칸 가기': 'Go 20 lanes in one run', '한 판에 30칸 가기': 'Go 30 lanes in one run', '모두 합쳐 60칸 가기': 'Go 60 lanes in total', '모두 합쳐 100칸 가기': 'Go 100 lanes in total',
    '3판 플레이하기': 'Play 3 runs', '5판 플레이하기': 'Play 5 runs',
    '기본': 'Default', '금빛': 'Gold', '한밤': 'Midnight', '왕관': 'Crown', '최고 기록 30점': 'Best score 30', '누적 300칸 이동': '300 lanes in total', '오늘의 목표 3일 달성': "Today's goal on 3 days"
  };
  const tr = (s) => (LANG === 'ko' ? s : EN[s] ?? s);

  function translatePage(doc) {
    doc.documentElement.lang = LANG;
    if (LANG === 'ko') return;
    const walker = doc.createTreeWalker(doc.body, 4);
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
      const s = n.nodeValue.trim();
      if (EN[s]) n.nodeValue = n.nodeValue.replace(s, EN[s]);
    }
    doc.querySelectorAll('[title],[aria-label],meta[content]').forEach((el) => {
      for (const a of ['title', 'aria-label', 'content']) if (EN[el.getAttribute(a)]) el.setAttribute(a, EN[el.getAttribute(a)]);
    });
  }

  root.tr = tr;
  if (root.document) translatePage(root.document);
})(globalThis);
