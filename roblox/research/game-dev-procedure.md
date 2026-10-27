# 게임 개발 절차 조사 — StarRoad 게임개발센터용

> 작성일 2026-10-27 · 조사 범위: GDC 강연, Roblox Creator Hub 문서, 로블록스 스튜디오 인터뷰·보도, 인디 개발 가이드
> **신뢰도 주의:** 이번 조사 환경에서는 웹 페이지를 직접 열 수 없었습니다(프록시 차단). 아래 사실은 모두 **웹 검색 결과에 나온 해당 URL의 발췌문**으로 확인했습니다. URL은 실제 검색 결과이지만, 중요한 결정에 쓰기 전에 브라우저로 다시 열어 확인하세요. 확인이 약한 항목은 **[미확인]**으로 표시했습니다.

## 0. 한눈에 보기

| 단계 | 핵심 질문 | 주요 산출물 | 넘어가는 조건(게이트) |
|---|---|---|---|
| 1. 컨셉 | 누구에게 어떤 재미를 주나? | 1쪽 컨셉, 비교작 표, 핵심 루프 그림 | 결정자가 컨셉 1~2개 선택 |
| 2. 프로토타입 | 핵심 동작이 재미있나? | 회색 박스 플레이 빌드, 질문 목록 | 핵심 질문에 "예"라고 답할 근거 확보 |
| 3. 플레이테스트 | 남이 해도 재미있나, 이해하나? | 테스트 기록, 수정 목록, 첫 5분 흐름 | 처음 해보는 사람이 설명 없이 핵심 루프를 완주 |
| 4. 소프트런치 | 다시 오나? 돈이 되나? | 비공개→공개 베타, 지표 대시보드, 성숙도 설문 | 비슷한 게임 대비 D1·체류 시간이 뒤지지 않음 |
| 5. 출시 | 더 많은 사람에게 보여줄 준비가 됐나? | 썸네일 여러 장, 출시 공지, 광고 계획 | 크래시·결제 오류 없음, 지표 안정 |
| 6. 라이브 운영 | 계속 오게 하려면? | 업데이트 일정, A/B 실험, 이벤트 | 주기적 반복 (끝이 없음) |

---

## 1. 컨셉 단계

### 조사 내용
- **빨리 만들어서 보여줘라.** Rami Ismail은 많은 인디 개발자가 첫 프로토타입을 플레이어나 퍼블리셔에게 보여주기 전에 1.5~2년을 쓰는데, 이 시간을 낭비로 봅니다. 인디의 핵심 교훈은 "빨리 움직이는 것"이라고 했습니다. https://www.gamereactor.eu/key-tips-for-pitching-video-games-to-publishers-by-indie-advisor-rami-ismail-1532963/
- **완성해야 존재한다.** "Finish your game" 글은 "게임은 완성되기 전까지 아무도 플레이하지 않으므로 존재하지 않는 것과 같다"고 말합니다. https://www.gamedeveloper.com/business/finish-your-game
- Derek Yu는 처음 만든 게임들이 프로토타입이었고, 그것이 Spelunky로 이어졌다고 말했습니다. https://gamemaker.io/en/blog/derek-yu-gm25
- 로블록스에서는 디스커버리(추천)가 장기 리텐션을 중시하는 쪽으로 바뀌고 있습니다(5절). 그래서 컨셉 단계에서부터 **"며칠, 몇 주 뒤에도 다시 올 이유"**를 설계해야 합니다. https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox

### 산출물
- 1쪽 컨셉 문서: 한 줄 설명, 타깃, 핵심 루프, 차별점, 수익화 가설, 위험 요소
- 비교작 표(출처 있는 숫자만)
- 핵심 질문 3개 (예: "흡입하는 손맛이 재미있나?")

### 체크리스트
- [ ] 한 문장으로 설명할 수 있다
- [ ] 비교작 3개 이상과 그 성과(출처 포함)
- [ ] 타인의 IP, 이름, 모양을 쓰지 않았다
- [ ] 타깃 연령에서 콘텐츠 성숙도 "최소/약함"이 가능한 내용이다
- [ ] 다시 올 이유(일·주 단위 루프)가 적혀 있다

---

## 2. 프로토타입 단계

### 조사 내용
- **7일 안에 프로토타입 만들기.** 카네기멜런대 Experimental Gameplay Project의 규칙은 "게임 하나를 7일 안에, 혼자서, 공통 주제로"입니다. 대학원생 4명이 한 학기에 약 50개를 만들었습니다. 글에는 "실패 가능성을 받아들여라 — 창의적인 모험을 장려한다"는 절이 있습니다. https://www.gamedeveloper.com/game-platforms/how-to-prototype-a-game-in-under-7-days
- 같은 내용이 GDC 2006 강연 "How to Prototype a Game"(Kyle Gabler, Kyle Gray)으로 발표됐습니다. https://gdcvault.com/play/1013294/How-to-Prototype-a-Game
- 그 프로토타입 중 하나인 Tower of Goo가 나중에 World of Goo가 됐습니다. https://en.wikipedia.org/wiki/World_of_Goo
- 반론: Jesper Juul은 1인 7일 규칙이 좋은 "메커닉"은 만들지만 좋은 "게임"은 아니라며 2인 2주를 제안했습니다. https://www.jesperjuul.net/ludologist/2005/10/29/how-to-prototype-a-game-in-under-7-days/
- Chris Hecker와 Chaim Gingold의 "Advanced Prototyping"(GDC 2006, Spore 개발 경험)은 데이터 조정부터 스크립팅까지 여러 프로토타이핑 방식을 탑처럼 쌓아 보여주고, 가능한 한 아래쪽(가벼운 방식)에 머물라고 권합니다. https://chrishecker.com/Advanced_Prototyping
- 용어 참고 [약한 출처]: 버티컬 슬라이스는 출시 품질에 가까운 작은 구간, 알파는 모든 기능이 들어가 처음부터 끝까지 플레이 가능한 상태, 베타는 콘텐츠를 고정하고 버그·밸런스·최적화를 하는 단계입니다. 스튜디오마다 정의가 다릅니다. https://www.wayline.io/blog/setting-game-development-milestones-concept-launch

### 산출물
- 회색 박스(단순 도형) 플레이 빌드. 아트 없음
- "이 프로토타입이 답할 질문" 목록과 답

### 체크리스트
- [ ] 7일 안에 핵심 동작 1개가 돌아간다
- [ ] 아트, UI, 결제는 넣지 않았다
- [ ] 질문마다 예/아니오와 근거를 기록했다
- [ ] 재미없으면 버린다(버린 이유를 기록)

---

## 3. 플레이테스트 단계

### 조사 내용
- **"게임 디자인은 가설, 플레이테스트는 실험이다."** Valve의 Mike Ambinder가 GDC 2009에서 발표했습니다. https://cdn.fastly.steamstatic.com/apps/valve/2009/GDC2009_ValvesApproachToPlaytesting.pdf
- Bungie의 John Hopson은 Destiny 사용자 리서치에 시선 추적, 다이얼 테스트, 대규모 데이터 분석 등을 썼다고 발표했습니다(GDC 2015). https://gdcvault.com/play/1022354/User-Research-on
- **로블록스 스튜디오 테스트 도구**
  - 로컬 서버 테스트: 가상 플레이어를 최대 8명까지 띄울 수 있고, 보통 1~2명이면 충분합니다. https://create.roblox.com/docs/studio/testing-modes
  - 팀 테스트: 협업자가 각자의 스튜디오에서 공유 테스트 세션에 들어옵니다. https://create.roblox.com/docs/en-us/studio/testing-modes
  - StudioTestService: 여러 클라이언트를 띄우고, 중간에 플레이어를 추가하고, 연결을 끊는 테스트를 스크립트로 자동화할 수 있습니다. https://create.roblox.com/docs/en-us/reference/engine/classes/StudioTestService.md
- 새로 만든 로블록스 게임은 **비공개로 시작**합니다. 제작자와 편집·플레이테스트 권한이 있는 사람만 들어갈 수 있습니다. 공개할 때 "베타" 표시를 할 수 있고, 문서는 베타 테스트를 개발 주기의 필수 부분으로 권합니다. https://create.roblox.com/docs/production/publishing/publish-games-and-places

### 산출물
- 테스트 기록표: 누가 / 몇 분 / 어디서 막혔나 / 무슨 말을 했나
- 첫 5분 흐름도(이 저장소의 demo/ 스토리보드 참고)
- 수정 우선순위 목록

### 체크리스트
- [ ] 처음 해보는 사람 5명 이상 (초등학생 타깃이면 반드시 해당 연령 포함, 보호자 동의)
- [ ] 테스트 중에는 설명하지 않고 관찰만 한다
- [ ] 막힌 지점을 시각(분:초)과 함께 기록한다
- [ ] 다중 접속 테스트(로컬 서버 2명 이상)를 했다
- [ ] 휴대폰 화면에서 테스트했다

---

## 4. 소프트런치 단계

### 조사 내용
- **모바일 소프트런치는 보통 두 단계입니다**(a16z). 알파에서는 핵심 루프와 기술(프레임, 크래시율, 지연)을 보고, 베타에서는 메타 루프, 사용자 획득, 서버 규모, 수익화를 봅니다. https://a16z.com/mobile-game-soft-launch/
- **Wooga, GDC 2016 정리.** 소프트런치는 보통 4~6개월이었고, 리텐션은 한 달에 0.5~1.5%p씩 올랐습니다. 리텐션은 기능보다 마케팅으로 들어온 사용자의 질에 더 좌우됩니다. https://mobilefreetoplay.com/how-to-soft-launch-2016/
- 소프트런치의 목적은 데이터 수집, 버그 발견, 서버 부하 테스트, 그리고 "글로벌 출시를 할지 접을지" 결정입니다. https://www.gamedeveloper.com/business/ultimate-guide-to-soft-launch-your-mobile-game
- Unity 2022 보고서 기준 평균 소프트런치 기간은 약 6.5주, 주요 테스트 국가는 캐나다, 호주, 필리핀 순입니다. https://unity.com/user-acquisition-insights-mobile-report-2022
- **로블록스에는 국가별 소프트런치가 사실상 없습니다.** 로블록스가 직접 낸 소프트런치 가이드는 찾지 못했습니다. 대신 이 순서를 씁니다: 비공개 + 플레이테스트 권한 → 공개 "베타" 표시 → 광고 관리자(Ads Manager). https://create.roblox.com/docs/production/publishing/publish-games-and-places , https://create.roblox.com/docs/production/promotion/ads-manager
- 로블록스 문서는 광고를 돌리거나 이벤트를 알리기 **전에** 리텐션과 참여 지표가 탄탄해야 한다고 권합니다. https://create.roblox.com/docs/production/analytics/acquisition
- **공개 전 필수: 성숙도·준수 설문.** 공개하는 모든 게임은 설문을 정확히 작성해야 합니다. https://create.roblox.com/docs/en-us/safety.md 계정이 30일 이상 되어야 작성할 수 있고, 내용이 바뀌면 다시 작성해야 합니다. https://create.roblox.com/docs/production/promotion/content-maturity 로블록스는 2025년 8월에 등급 없는 게임을 개발자와 협업자에게만 보이게 제한하겠다고 발표했습니다. https://corp.roblox.com/newsroom/2025/08/extending-roblox-policy-on-romantic-and-sexual-content

### 산출물
- 공개 베타 빌드, 성숙도 설문 완료
- 분석 대시보드 화면 캡처(주간)
- "계속 / 고치기 / 접기" 결정 메모

### 체크리스트
- [ ] 성숙도 설문을 작성했다 (목표: 최소 또는 약함 등급)
- [ ] 결제 처리(ProcessReceipt)를 테스트 구매로 검증했다
- [ ] 분석 대시보드 조건을 충족했다: 7일 연속 DAU 10명 초과, 플레이 10시간 초과. 벤치마크 비교는 DAU 100명 이상부터 https://create.roblox.com/docs/production/analytics
- [ ] D1 리텐션과 평균 세션 시간을 비슷한 게임 벤치마크와 비교했다
- [ ] 접기 기준을 미리 정했다

---

## 5. 출시 단계

### 조사 내용
- **로블록스 분석 3단계 계획.** 1단계로 D1 리텐션과 평균 세션 시간을 비슷한 게임 수준까지 올린 뒤에 대규모 트래픽을 넣으라고 권합니다. D7과 D30은 장기 진행을 보여줍니다. 업데이트할 때마다 리텐션, 참여, 수익화, 획득(신규 사용자, 플레이스루율)을 확인합니다. https://create.roblox.com/docs/production/analytics
- 로블록스 벤치마크는 고정 숫자가 아니라 **비슷한 게임과의 상대 비교**입니다. 매일 갱신되며, 추천 알고리즘에 직접 들어가는 입력은 아니라고 합니다. D1을 올리려면 핵심 루프, 첫 사용자 경험, 성능을 보라고 안내합니다. https://create.roblox.com/docs/en-us/production/analytics/retention
- **추천(Recommended For You) 순위 신호**(디스커버리 FAQ). 로블록스는 어떤 신호 하나가 순위를 정하지 않는다고 밝힙니다. https://create.roblox.com/docs/discovery-faq
  - 플레이스루율(PTR)
  - 첫 플레이 이탈률(60초 이하, 61~180초 구간)
  - 사용자당 플레이 일수(D1, D2~7, D8~28)
  - 사용자당 플레이 시간(게임당 하루 60분까지만 계산)
- 로블록스 직원 게시글: 기존 QPTR(적격 플레이스루율)을 없애고 PTR과 첫 플레이 이탈률로 바꿨습니다. https://devforum.roblox.com/t/recommended-for-you-algorithm-improvements-that-better-value-long-term-retention/4684575
- 2026년 6월 로블록스 뉴스룸: 추천이 장기 리텐션을 7일 대신 28일 기준으로 봅니다. 이유는 "자극적인 썸네일로 관심을 끌지만 장기적 가치를 주지 못하는 게임"이 과하게 보상받았기 때문이라고 합니다. https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox
- **썸네일 개인화.** 썸네일 2~5개를 켜두면 사용자마다 가장 잘 맞을 것을 보여줍니다. 로블록스 테스트에서 적격 플레이스루율이 평균 8.5% 올랐습니다. https://create.roblox.com/docs/production/publishing/thumbnails
- 리텐션 숫자 기준은 로블록스가 공개하지 않습니다(대시보드 안의 스코어카드로만 비교). 참고로 모바일 전체(GameAnalytics 2025)의 상위 25% D1은 약 26~28%입니다. 로블록스에 그대로 적용하면 안 됩니다. https://gamedevreports.substack.com/p/gameanalytics-mobile-gaming-benchmarks

### 산출물
- 썸네일 3~5장, 아이콘, 설명문(연령 친화적 문구)
- 출시 공지(그룹, SNS), 첫 주 업데이트 계획
- 수익화 상품 등록(게임 패스, 개발자 상품)

### 체크리스트
- [ ] 썸네일 개인화를 켰다 (과장된 썸네일 금지: 실제 게임 장면 기반)
- [ ] 첫 60초 안에 핵심 동작이 나온다 (첫 플레이 이탈률 대응)
- [ ] 결제 버튼은 확인 단계가 있고 일반 버튼과 구분된다
- [ ] 랜덤 아이템을 판매한다면 확률을 표시했다 (6-4절)
- [ ] 출시 후 첫 72시간 동안 모니터링할 사람과 시간을 정했다

---

## 6. 라이브 운영 단계

### 조사 내용
- **로블록스 실험(A/B 테스트).** 게임 내 실험과 매치메이킹 실험 두 종류가 있습니다. 실험 기간은 14~60일이고, 약 20%의 사용자가 대조군입니다. https://create.roblox.com/docs/production/experiments.md
- **Configs.** 새 버전을 배포하지 않고 값을 바꿀 수 있는 설정입니다. 초안으로 준비해 점진적으로 배포하고 되돌릴 수 있습니다. 최대 1,000개까지 쓸 수 있습니다. https://create.roblox.com/docs/production/configs
- 2026년 8월 로블록스 발표: 실시간 성능 알림과 세분화(활동, 플랫폼, 가입 기간, 지출)를 추가했고, 실험이 플레이 시간이나 매출을 떨어뜨리면 조기 경고를 줍니다. Adopt Me! 팀(Uplift Games)이 이 실험 도구로 기능을 시험한다고 소개했습니다. https://about.roblox.com/newsroom/2026/08/optimize-testing-live-updates-roblox-analytics-experimentation-platform
- **Grow a Garden 팀(Splitting Point)**은 라이브 서비스를 도입해 주간 업데이트를 했습니다. https://gamesbeat.com/janzen-madsen-interview/ 이후 2025년 8월에 개발자는 주간 이벤트를 "계속 새롭게 유지하기가 너무 어렵다"며 더 깊은 시스템 쪽으로 방향을 바꿨습니다. https://www.nme.com/news/gaming-news/roblox-grow-a-garden-major-changes-coming-update-cooking-3884432
- **Uplift Games**는 Adopt Me! 제작자들이 2021년에 세웠습니다. 원격 근무로 약 40명이며, "과로와 번아웃을 최소화"하는 것을 목표로 밝혔습니다. https://www.pocketgamer.biz/interview/76516/roblox-adopt-me-devs-launch-uplift-games/ , https://www.pcgamesn.com/roblox/adopt-me-developer
- Brookhaven을 인수한 Voldex는 자체 라이브 운영 플랫폼과 분석으로 정기 업데이트를 한다고 밝혔습니다(2025년 2월, 인수 당시 방문 600억). https://www.businesswire.com/news/home/20250204037702/en/Voldex-Acquires-Brookhaven-the-Most-Visited-Game-on-Roblox
- Supercell은 Clash Royale에서 좋은 라이브 운영 도구 덕분에 "작은 팀으로" 운영한다고 했습니다. https://www.pocketgamer.biz/interview/75689/how-supercell-continues-to-grow-multi-billion-dollar-hit-clash-royale-five-years-on/
- GDC 라이브 운영 강연: James Gwertzman "Effective LiveOps Strategies"(2015) https://gdcvault.com/play/1021947/Effective-LiveOps , thatgamecompany의 Sky 이벤트 강연(2023) https://gdcvault.com/play/1029070/Free-to-Play-Summit-Creating

### 산출물
- 업데이트 달력(격주 또는 월간), 이벤트 템플릿
- 실험 기록표: 가설 / 지표 / 결과 / 결정
- 패치 노트(아이도 읽을 수 있는 짧은 문장)

### 체크리스트
- [ ] 업데이트 주기를 지킬 수 있는 수준으로 잡았다 (1인 팀은 주간이 과할 수 있음)
- [ ] 자주 바꿀 값(가격, 드롭률, 이벤트 기간)은 Configs로 뺐다
- [ ] 실험마다 가설과 성공 기준을 먼저 적었다
- [ ] 신고와 모더레이션 처리 시간을 정했다

---

## 7. 플랫폼 사실 — 로블록스 수익화 (두 컨셉 문서에서 참조)

### 7-1. 게임 패스와 개발자 상품
- **게임 패스:** 한 번 사서 계속 쓰는 혜택(구역 입장, 꾸미기, 영구 능력)입니다. 반복 구매 상품은 개발자 상품으로 만들어야 합니다. https://create.roblox.com/docs/production/monetization/passes.md
- **개발자 상품:** "여러 번 살 수 있는 아이템이나 능력"(재화, 탄약, 물약 등)입니다. 지급은 서버의 ProcessReceipt 콜백으로 처리합니다. https://create.roblox.com/docs/production/monetization/developer-products.md
- 자기 게임에서 자기 패스를 팔면 제작자가 사용된 로벅스의 70%를 받습니다. https://create.roblox.com/docs/monetize-experiences 게임 패스와 개발자 상품의 수수료 통일은 2020년에 발표됐습니다. https://devforum.roblox.com/t/unified-marketplace-fee-for-dev-products-and-game-passes/507109

### 7-2. Premium Payouts → Creator Rewards (2025-07-24부터)
- **Premium Payouts(이후 이름: Engagement-Based Payouts)는 2025년 7월 24일에 종료되고 Creator Rewards로 바뀌었습니다.** https://create.roblox.com/docs/production/monetization/engagement-based-payouts
- Creator Rewards의 두 가지 보상 https://create.roblox.com/docs/creator-rewards
  - **일일 참여(Daily Engagement):** "활성 지출자"가 그날 처음 실행한 게임 3개 안에 내 게임이 있고 10분 이상 플레이하면 5로벅스를 받습니다. 활성 지출자는 최근 60일 동안 9.99달러 이상 쓴 사용자입니다. 10분을 넘겨도 추가 보상은 없습니다.
  - **사용자 확장(Audience Expansion):** 신규 사용자(또는 60일 이상 쉬다 돌아온 사용자)가 내 게임 링크나 이름 검색으로 들어와 10분 이상 플레이하면, 첫 두 달 동안 그 사용자가 산 로벅스 중 처음 100달러분의 35%를 받습니다. 60일 보류 후 지급되며 상한은 없습니다.
- 발표 게시글: https://devforum.roblox.com/t/introducing-creator-rewards-earn-more-by-growing-the-community/3777628
- **설계 시사점:** 오래 붙잡아 두는 것보다 **"매일 일찍 켜고 싶은 게임"**(하루 첫 게임 3개 안에 들기)과 **"외부 링크로 친구를 데려오는 게임"**이 보상받는 구조입니다. 10분 이후 체류 시간은 이 보상에 반영되지 않습니다.

### 7-3. 현금화(DevEx)
- 표준 환율은 1로벅스당 0.0038달러(3만 로벅스 = 114달러)이며 2025년 9월 5일부터 적용됐습니다. 그 전에는 0.0035달러였습니다. https://create.roblox.com/docs/production/monetization/developer-exchange
- 18세 이상으로 확인된 미국 사용자의 구매에는 0.0054달러가 적용됩니다. 초등학생 타깃 게임에는 해당이 적습니다. 같은 URL.

### 7-4. 유료 랜덤 아이템(뽑기)
- 로벅스, 또는 로벅스로 살 수 있는 게임 재화로 사는 랜덤 아이템에는 정책이 적용됩니다. 캡슐, 강화·합성, 확률 조정(행운 부스트, 천장)도 포함됩니다. 모든 결과와 확률을 %로 표시해야 하고, 합계는 정확히 100%여야 합니다. https://create.roblox.com/docs/production/monetization/paid-random-items
- 로벅스로 산 열쇠나 티켓처럼 간접적으로 사는 경우까지 넓힌 개정이 2026년 6월에 전 세계에 적용됐다고 보도됐습니다. https://www.techtimes.com/articles/319148/20260626/koreas-loot-box-rules-push-roblox-disclose-item-odds-worldwide.htm
- **우리 방침(제안):** 초등학생 타깃이므로 **유료 랜덤 아이템을 팔지 않습니다.**

### 7-5. 아동 안전 관련
- 로블록스는 2026년 1월 7일부터 전 세계에서 채팅에 연령 확인을 요구합니다. 연령대는 9세 미만, 9~12, 13~15, 16~17, 18~20, 21세 이상입니다. https://www.nasdaq.com/press-release/roblox-requires-users-worldwide-age-check-access-chat-2026-01-07
- 보호자 계정을 연결하면 월 지출 한도와 지출 알림을 관리할 수 있습니다. https://about.roblox.com/parental-controls
- 로블록스는 13세 미만 사용자에게 광고를 보여주지 않는다고 밝혔습니다. https://corp.roblox.com/resource/parenting-in-the-digital-age-young-kids

---

## 8. 우리 절차안 — 1인 + AI 팀용

전제: 결정자 1명(제환님)이 기획 결정, 테스트 관찰, 출시 승인을 맡습니다. AI가 조사, 코드 초안, 레벨 후보, 문서, 데이터 정리를 맡습니다. 기간은 모두 **(예시 데이터)**이며, 첫 프로젝트 후 실제 속도에 맞춰 고칩니다.

| 단계 | 기간(예시 데이터) | 사람이 하는 일 | AI가 하는 일 | 게이트 |
|---|---|---|---|---|
| 0. 컨셉 | 1주 | 컨셉 선택, 금지 사항 확인 | 비교작 조사, 컨셉 문서, 와이어프레임 | 컨셉 1개 확정 |
| 1. 장난감 프로토타입 | 1~2주 | 직접 만져보고 "손맛" 판정 | Luau 스크립트 초안, 회색 박스 맵 | 핵심 동작이 1분 동안 재미있음 |
| 2. 루프 프로토타입 | 2~3주 | 가족과 지인 3~5명 관찰 | 진행·보상·저장 구현, 테스트 기록 정리 | 처음 해보는 사람이 15분 플레이 |
| 3. 버티컬 슬라이스 | 3~4주 | 아트 방향 결정, 첫 5분 다듬기 | 첫 5분 튜토리얼, UI, 분석 이벤트 심기 | 첫 5분 완주율 목표 달성(목표치는 예시 데이터) |
| 4. 비공개 → 공개 베타 | 2~4주 | 성숙도 설문, 결제 상품 승인 | 버그 수정, 주간 지표 보고서 | 분석 대시보드 활성화(7일간 DAU 10명 초과) |
| 5. 출시 | 1주 | 출시 결정, 공지 | 썸네일 시안, 설명문, 패치 노트 | 크래시·결제 오류 0 |
| 6. 라이브 운영 | 격주 업데이트 | 우선순위 결정, 커뮤니티 확인 | 업데이트 구현, 실험 설계·분석 | 반복 |

### 1인 + AI 팀 운영 원칙
1. **한 번에 질문 하나.** 각 단계는 "이번에 답할 질문"을 먼저 적고 시작합니다.
2. **버리는 기준을 먼저 정한다.** 7일 프로토타입 원칙처럼 실패를 정상으로 봅니다.
3. **AI 산출물은 사람이 검수한다.** 특히 아동 대상 문구, IP 유사성, 결제 화면은 반드시 사람이 확인합니다.
4. **주간보다 지킬 수 있는 주기.** 1인 팀은 격주 업데이트로 시작합니다. 주간 이벤트를 유지하기 어려웠다는 Grow a Garden 사례를 참고합니다.
5. **값은 설정으로 뺀다.** 가격, 드롭률, 난이도는 Configs로 빼서 코드 배포 없이 조정합니다.
6. **기록이 곧 자산.** 테스트 기록, 실험 결과, 결정 이유를 이 저장소 `roblox/` 아래에 남깁니다.

### 단계별 공통 산출물 템플릿
```
# [단계명] 결과 보고 — YYYY-MM-DD
- 이번 단계의 질문:
- 한 일:
- 결과(숫자는 출처나 측정 방법 명시):
- 결정: 계속 / 수정 후 재시도 / 접기
- 다음 단계 질문:
```

## 9. 못 찾은 것 (추가 확인 필요)
- 로블록스가 공개한 D1·D7·세션 시간 숫자 기준 (대시보드 안에서만 비교 가능)
- 로블록스가 직접 낸 출시 체크리스트 페이지
- 로블록스 스튜디오(Adopt Me!, BIG Games 등)의 GDC 강연
- Derek Yu "Finishing a Game" 원문 [미확인]: https://makegames.tumblr.com/post/1136623767/finishing-a-game
