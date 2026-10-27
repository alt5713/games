# 컨셉 B — 블록 조립 퍼즐 (가칭: "쌓아쌓아 공방")

> StarRoad 게임개발센터 · 컨셉 조사 문서 · 작성일 2026-10-27
> 기준 레퍼런스: 제환님이 직접 플레이한 블록 퍼즐 게임(3절, **내부 조사용**). 그 게임의 재미 구조만 가져오고 이름과 에셋은 쓰지 않습니다.
> 규칙: 남의 IP, 이름, 로고, 특정 완구 브릭·스터드 모양(윗면 돌기), 미니피규어, 기존 레벨은 쓰지 않습니다. 게임 안에 들어갈 문구와 에셋에는 레퍼런스 이름도 넣지 않습니다. 이 게임의 블록은 **돌기가 없는 단순 정육면체(복셀)와 그 조합**입니다. 아래 숫자는 모두 출처가 있는 것만 적었고, 출처가 없는 수치는 **(예시 데이터)**로 표시했습니다.

## 0. 조사 방법과 신뢰도 주의

- 조사는 2026-10-27에 웹 검색으로 했습니다. 이번 세션에서는 일부 사이트에 직접 접속이 막혀서, **상당수 수치를 검색 결과 요약문으로만 확인**했습니다. 피치 자료나 투자 자료에 넣기 전에 링크를 직접 열어 다시 확인해야 합니다.
- 로블록스 방문 수와 동시 접속자(CCU)는 날마다 바뀝니다. 제3자 추적 사이트(Rolimons, RoTrends, RoWatcher, Profitable.app)의 **특정 날짜 스냅샷**입니다.
- 매출은 대부분 AppMagic이나 Sensor Tower 같은 **제3자 추정치**입니다. 총매출(gross)과 순매출(net) 차이가 약 40% 납니다(예: Royal Match 누적 총매출 60억 달러 이상, 순매출 약 36억 달러, 2025년 5월 AppMagic 기준 https://0xspectrum.substack.com/p/royal-match-breaks-6-billion-in-player).

## 1. 한 줄 컨셉

작은 작업대 무대에서 정해진 정육면체 블록 조각을 끼워 맞추는 3D 조립 퍼즐입니다. 스테이지는 두 종류입니다. ① 점선 실루엣(목표 모양) 채우기 ② 꼬마 로봇이 건너갈 길 잇기. 완성하면 구조물이 **움직이는 장치**(로봇, 수레, 풍차 등)로 살아나고, 퍼즐에서 해금한 블록으로 **자유 조립(샌드박스)**을 하고 친구에게 전시합니다.

## 2. 비슷한 인기작 (출처 있는 숫자만)

### 2-1. 모바일 블록·퍼즐

| 게임 | 수치 | 출처 |
|---|---|---|
| Block Blast! (Hungry Studio) | 2025년 다운로드 약 3억 6,800만, 그해 모바일 게임 1위 (AppMagic 추정). 2024년은 2억 2,200만 | https://mobilegamer.biz/the-top-mobile-game-downloads-of-2025/ |
| Block Blast! | 회사 발표: 2026년 3월 MAU 3억, DAU 7,000만 (자체 주장) | https://www.businesswire.com/news/home/20260312018779/en |
| Block Blast! | 성장이 사용자 획득(유료 광고)에 크게 의존했다는 회사 부사장 발언 | https://mobilegamer.biz/block-blast-has-disappeared-from-googles-play-store/ |
| Block Blast! | 수익 대부분이 광고(배너, 전면, 보상형 영상)이고 인앱 결제는 작음 | https://www.blog.udonis.co/statistics/block-blast |
| Royal Match (Dream Games) | 연매출 추정: 2023년 8억 5,100만 달러, 2024년 14억 6,000만 달러, 2025년 약 13억 7,000만 달러 (Sensor Tower 추정, Gamigion 인용) | https://www.gamigion.com/?p=32992 |
| Toon Blast (Peak Games) | 누적 매출 약 26억 달러 (2024년 보도) | https://www.pocketgamer.biz/toon-blast-surpasses-25-billion-with-newfound-revenue-resurgence |
| Monument Valley (ustwo) | 출시 2년간 매출 14,378,500달러, 다운로드 26,102,459 (그중 21,007,189는 무료 프로모션 기간) | https://www.pocketgamer.biz/news/63216/monument-valley-2-year-revenue/ |
| Poly Bridge 시리즈 (Dry Cactus) | 시리즈 누적 판매 600만 장 이상 (2023년 3월, 개발사 발표) | https://gamespress.com/Dry-Cactus-announces-Poly-Bridge-3-launching-May-30th |
| Unpacking (Witch Beam) | 전 플랫폼 누적 판매 100만 장 돌파 (2022년 11월) | https://nintendolife.com/news/2022/11/cosy-indie-darling-unpacking-has-sold-over-1-million-copies-since-launch |
| Townscaper | 스팀 판매 38만 장 (MCV 보도) | https://mcvuk.com/business-news/when-we-made-townscaper |

### 2-2. 로블록스 조립·건설·퍼즐 계열

| 게임 | 수치 (스냅샷 날짜) | 출처 |
|---|---|---|
| Build a Boat for Treasure | 방문 약 52억, 즐겨찾기 약 860만, 동시 접속 약 1.4만 (2026-10-21). **가장 가까운 비교작**: 블록으로 배를 지어 목표까지 감 | https://allthings.how/?p=191775 |
| Tower of Hell (장애물 코스) | 방문 약 282억, 즐겨찾기 1,180만 (2026-07-30) | https://profitable.app/roblox/games/tower-of-hell |
| DOORS (LSPLASH) | 방문 약 75억, 누적 매출 추정 5,990만 달러 (추적 사이트 추정, 2026-07-15) | https://profitable.app/roblox/games/doors |
| Welcome to Bloxburg | 누적 방문 100억 이상, 즐겨찾기 약 1,400만 (2026-07-31, 10주년) | https://allthings.how/welcome-to-bloxburg-10-year-anniversary/ |
| Theme Park Tycoon 2 | 방문 약 16억, 즐겨찾기 610만 | https://rotrends.com/game/31970568/Theme-Park-Tycoon-2 |
| Dress to Impress (창작·경쟁형) | 방문 약 97억~105억 (2026년 중반, 출처마다 다름) | https://rowatcher.com/news/dress-to-impress-how-a-teen-developer-s-fashion-game-hit-9-7-billion-visits |

**로블록스에서 순수 블록 퍼즐은 작은 시장입니다.** 이 점이 기회일 수도, 수요가 없다는 신호일 수도 있습니다.
- "Block Puzzle (REWARDS)": 방문 약 7,480만, 최고 동시 접속 약 2,900. https://rotrends.com/game/5372679817/Block-Puzzle-REWARDS
- "Blast a Block!": 방문 약 87만. https://rowatcher.com/games/9642011381/blast-a-block

→ 해석: 모바일에서는 블록 퍼즐이 다운로드 최상위입니다. 반면 로블록스에서 크게 성공한 "블록" 게임은 **조립해서 무언가를 하는 게임(Build a Boat)**이나 **꾸미고 짓는 게임(Bloxburg)**입니다. 그래서 순수 퍼즐보다 **퍼즐 + 조립 결과물을 쓰고 자랑하는 요소**를 함께 가져가야 합니다.

## 3. 레퍼런스 분석 — LEGO Builder's Journey (내부 조사용)

> ⚠️ **이 절은 내부 조사 문서에만 둡니다.** 이 게임의 이름, 로고, 캐릭터, 브릭·스터드 모양, 미니피규어, 기존 레벨(디오라마 구성)과 스토리는 우리 게임의 문구, 에셋, 썸네일, 설명문, 코드 이름 어디에도 쓰지 않습니다. 가져오는 것은 **재미의 구조**뿐입니다.
> 제환님이 직접 플레이한 기준 레퍼런스입니다. 아래 사실은 웹 검색 발췌로 확인했고, 페이지를 직접 열지는 못했습니다.

### 3-1. 기본 정보
- 2019년 12월 19일 Apple Arcade 독점으로 출시됐고, 2021년 6월 PC와 Switch, 이어서 다른 콘솔로 나왔습니다. https://en.wikipedia.org/wiki/Lego_Builder%27s_Journey
- 개발사 Light Brick Studio는 내부 스튜디오로 시작해 2020년 말 독립했습니다. 팀 규모는 출처에 따라 9명 또는 14명입니다. https://en.wikipedia.org/wiki/Light_Brick_Studio
- 메타크리틱(위키백과 인용): iOS 80, PC 79, PS5 77, Switch 76. OpenCritic 평균은 77, 추천 비율은 79%입니다. https://opencritic.com/game/11574/-
- 2020 골든 조이스틱 어워드 올해의 모바일 게임을 받았습니다. https://en.brickimedia.org/wiki/Lego_Builder%27s_Journey
- 플레이 시간은 리뷰에 따라 약 1.9~3시간이고, Switch에서 5시간이라는 리뷰도 있습니다. 레벨 수는 집계 방식에 따라 약 35개 또는 약 63~65개로 다릅니다. https://gamecritics.com/brian-theisen/lego-builders-journey-review/

### 3-2. 재미 요소 분석

| 재미 요소 | 레퍼런스에서는 | 왜 아이들이 좋아하나 (분석) | 출처 |
|---|---|---|---|
| **핵심 루프: 작은 디오라마에 정해진 조각으로 길 잇기** | 레벨마다 작은 3D 디오라마가 있고, 주어진 조각을 놓아 캐릭터가 목표 지점까지 갈 길을 만듭니다. 후반에는 기계 장치 퍼즐, 성이나 로봇 만들기 같은 목표가 나옵니다 | 목표가 눈에 보이고("저기까지 가자") 조각이 적어 시도하기 쉬움 | https://www.gameinformer.com/review/lego-builders-journey/lego-builders-journey-review-peaceful-pieces |
| **동사 하나: 집기 → 위치 → 회전 → 딸깍** | 크리에이티브 디렉터는 핵심 동작을 "조각을 집고, 자리를 고르고, 돌리고, 끼운다"로 설명합니다. 실제 블록이 딸깍 끼워지는 느낌을 흉내냅니다 | 동작이 하나라 배우기 쉽고, 끼워지는 순간의 감각적 보상이 큼 | https://www.pocketgamer.biz/interview/72360/making-of-lego-builders-journey/ |
| **조작감: 햅틱** | 터치 화면에서 조각이 끼워질 때 진동을 준 것이 초기의 돌파구였습니다 | 손끝으로 "맞았다"를 느낌 | 같은 URL |
| **블록이 주인공** | "블록이 주인공이어야 한다"는 원칙 때문에 캐릭터를 작게 그렸습니다 | 시선이 퍼즐에 집중됨 | https://www.nintendoworldreport.com/feature/57331/lego-builders-journey-is-a-new-kind-of-lego-game-interview |
| **말 없는 이야기** | 부모와 아이가 여행 중 떨어졌다가 길을 만들어 다시 만나는 이야기를 대사 없이 전합니다 | 글을 못 읽는 아이도 이해. 감정 보상 | https://www.pcgamer.com/lego-builders-journey-review |
| **글 거의 없음** | 말 없는 연출이 어려워서 글 안내는 처음에만 조금 넣었습니다. 매달 새 프로토타입을 만들고 매주 플레이테스트했습니다 | 저연령 친화. 개발 절차 참고 | https://nintendoeverything.com/interview-lego-builders-journey-director-on-the-games-origins-switch-version-and-more/ |
| **정답 없는 창작 순간** | 조립 설명서나 따라 할 정답 구조 없이 목표만 줍니다 | 자기 방식으로 풀었다는 자부심 | https://www.gamespew.com/2021/06/lego-builders-journey-review/ |
| **차분한 분위기** | 리뷰들은 편안하고 잔잔한 분위기, "유레카 순간", 음악과 비주얼을 칭찬합니다 | 압박 없는 놀이 | https://www.gameinformer.com/review/lego-builders-journey/lego-builders-journey-review-peaceful-pieces |

### 3-3. 비판받은 점 (우리가 피할 것)

| 문제 | 내용 | 출처 | 우리 대응 |
|---|---|---|---|
| 붙는 위치가 안 보임 | 떠 있는 조각이 어디에 붙을지 알기 어렵고, 배치 표시가 필요하다는 의견 | https://www.nintendoworldreport.com/review/57626/lego-builders-journey-switch-review | **반투명 미리보기(고스트)**와 바닥 그림자를 항상 표시 |
| 깊이 판단, 선택 표시 | 깊이를 읽기 어렵고, 선택 외곽선이 물 반사와 헷갈림. 시간 제한 기계 퍼즐에서 반복 실패 | https://gamechronicles.com/lego-builders-journey-review-xbox-series-x/ | 선택 표시는 굵은 외곽선 + 색 펄스. 시간 제한 퍼즐 없음 |
| 카메라 제한 | 카메라가 일부만 회전 | https://gamecritics.com/brian-theisen/lego-builders-journey-review/ | 90도 단위 회전 버튼 + 위에서 보기 버튼 |
| 짧음 | 캠페인 이후 할 것이 없음 | 같은 URL | 샌드박스, 전시관, 주간 테마로 이후 콘텐츠 확보 |
| 반론 | 회전과 배치를 고정해 둔 덕분에 오히려 헷갈리지 않는다는 평가도 있음 | https://www.brothers-brick.com/2021/07/06/lego-builders-journey-on-nintendo-switch-review/ | 초반 스테이지는 회전 고정(2.5D) → 점점 자유롭게 |

### 3-4. 우리 컨셉에 녹이는 방법 (재미 구조만, 오리지널 구현)

| 레퍼런스의 재미 | 오리지널 구현 ("쌓아쌓아 공방") | 이름·모양 차별화 |
|---|---|---|
| 정해진 조각으로 길 잇기 | **두 가지 스테이지 유형:** ① 실루엣 채우기 ② **꼬마 로봇이 건너갈 길 잇기.** 완성하면 로봇이 걸어가거나 장치가 움직임 | 캐릭터는 자체 디자인 꼬마 로봇. 무대는 "작업대 위 종이 지형" 등 자체 테마 |
| 집기 → 회전 → 딸깍 | 드래그 → 고스트 미리보기 → 손을 떼면 "딸깍" 소리 + 모바일 진동 + 작은 반짝임 | 블록은 돌기 없는 정육면체. 소리는 자체 제작 |
| 말 없는 이야기 | 작업대 주인 로봇이 잃어버린 부품을 찾아 공방을 다시 돌리는 이야기를 그림으로만 전함. 월드가 끝날 때 짧은 무대사 컷신 | 이야기, 등장인물, 무대 모두 새로 만듦 |
| 글 거의 없음 | 손가락 아이콘 애니메이션으로 안내. 텍스트는 버튼 이름 정도 | — |
| 정답 없는 창작 | 실루엣을 채우는 방법이 여러 가지인 스테이지 + 샌드박스 | — |
| 차분한 분위기 | 시간 제한 없음, 실패 없음, 잔잔한 배경음 | — |
| (보완) 짧은 분량 | 레벨 편집기 + AI 후보 생성 + 사람 검수, 주간 테마 대회 | — |

**채택하지 않는 것:** 레퍼런스 고유의 디오라마 장면 구성과 스토리, 고사양 렌더링(로블록스 모바일에서는 저폴리 + 단색), 시간 제한 기계 퍼즐.


## 4. 핵심 루프

```
스테이지 선택 → 조각 집기·회전·딸깍(고스트 미리보기, 되돌리기 무제한) → 완성 연출(장치가 움직임)
   ↑                                                        ↓
전시관에서 남의 작품 구경·좋아요 ← 샌드박스에서 자유 조립 ← 별/코인/새 블록 해금
```

- **짧은 루프 (1~3분):** 스테이지 하나 풀기 → 별과 코인 받기
- **중간 루프 (하루):** 월드(테마) 하나 클리어 → 새 블록 종류와 색 해금 → 샌드박스에서 만들기
- **긴 루프 (주간):** 주간 테마 전시 대회(예: "움직이는 동물") → 좋아요 많이 받은 작품을 전시관 입구에 걸기

## 5. 차별점

1. **"완성하면 움직인다"**: 정답 모양을 맞추는 데서 끝나지 않고 완성물이 걷거나 굴러가거나 날아갑니다. 정답 화면이 보상 연출을 겸합니다.
2. **실패 없는 퍼즐**: 목숨, 이동 수 제한, 시간 제한을 기본으로 두지 않습니다. 초등학생도 끝까지 해볼 수 있습니다. 대신 별 3개 조건(조각을 남기지 않기, 힌트 없이 풀기)으로 실력자에게 도전을 줍니다.
3. **퍼즐 → 창작 연결**: 퍼즐에서 해금한 블록이 그대로 샌드박스 재료가 됩니다. 로블록스 사용자가 좋아하는 "짓고 자랑하기"로 이어집니다.
4. **집기 → 돌리기 → 딸깍, 동작 하나**: 반투명 미리보기(고스트)와 바닥 그림자로 붙을 위치를 항상 보여주고, 끼워질 때 소리, 진동, 반짝임을 줍니다. 레퍼런스가 비판받은 "어디에 붙을지 모름"을 처음부터 해결합니다.
5. **말 없는 이야기**: 공방 주인 로봇이 잃어버린 부품을 찾는 이야기를 그림과 짧은 컷신으로만 전합니다. 글을 못 읽는 아이도 따라옵니다.
6. **친구 협동 퍼즐**: 2명이 각자 다른 조각을 가지고 하나의 실루엣을 함께 채웁니다. 로블록스는 친구와 함께 노는 플랫폼이라는 점을 활용합니다.

## 6. 수익화

로블록스의 수익 수단은 세 가지입니다. Premium Payouts는 2025년 7월 24일에 종료되고 Creator Rewards로 바뀌었습니다(https://create.roblox.com/docs/production/monetization/engagement-based-payouts). 각 상품의 정확한 규칙은 [game-dev-procedure.md](./game-dev-procedure.md)의 "플랫폼 사실" 절과 그 출처를 따릅니다.

| 수단 | 이 게임에서의 안 | 원칙 |
|---|---|---|
| 게임 패스 (1회 구매, 영구) | 샌드박스 확장(작업대 크기 2배), 특별 재질 팩(유리, 빛나는 블록), 전시관 개인 부스 | 퍼즐 진행 자체는 무료로 끝까지 가능해야 함 |
| 개발자 상품 (소모형, 반복 구매) | 힌트 묶음, 주간 대회 추가 출품권 | 힌트는 하루 몇 개 무료 지급 (개수는 예시 데이터) |
| **Creator Rewards** (2025-07-24부터 Premium Payouts 대체) | ① 일일 참여: "오늘의 퍼즐" 1개(매일 교체)로 **하루 첫 게임 3개 안**에 들게 함. ② 사용자 확장: 전시관 작품 공유 링크로 친구가 들어오게 함 | 일일 참여 보상은 10분 이상 플레이 1회 기준이고, 그 이상은 반영되지 않음. 체류 시간을 억지로 늘리는 장치(강제 대기)는 쓰지 않음. 근거: https://create.roblox.com/docs/creator-rewards |

- 모바일 퍼즐 게임의 전형적인 수익 구조는 목숨, 부스터, 추가 이동, 이어하기, 시즌 패스입니다. https://www.blog.udonis.co/mobile-marketing/mobile-games/royal-match-analysis , https://www.pocketgamer.biz/news/73469/gamerefinery-match-three-snapshot-may-2020/
- 이 중 **"실패 후 돈 내고 이어하기"는 넣지 않습니다.** 초등학생이 주 타깃이라 실패 압박으로 결제를 유도하는 설계는 위험합니다(아래 8절).
- Block Blast처럼 광고로 버는 모델은 로블록스에서 그대로 쓰기 어렵습니다. 로블록스는 13세 미만 사용자에게 광고를 보여주지 않는다고 밝혔습니다. https://corp.roblox.com/resource/parenting-in-the-digital-age-young-kids

## 7. 타깃

- **1차: 초등학생 (8~12세)**과 그 형제·친구. 로블록스 연령 확인 사용자 중 13세 미만은 35%입니다 (2026년 1월 31일 기준, 로블록스 2025년 4분기 주주서한). https://s27.q4cdn.com/984876518/files/doc_financials/2025/q4/Q4-2025-Shareholder-Letter.pdf
- **2차: 13~17세 창작 성향 사용자**. 같은 자료에서 13~17세는 38%입니다. 샌드박스와 전시 대회로 붙잡습니다.
- 콘텐츠 성숙도 라벨은 "최소(Minimal)"를 목표로 합니다. Minimal·Mild 등급 게임은 어린 연령대용 노출 영역에 들어갈 수 있습니다. https://create.roblox.com/docs/production/promotion/content-maturity
- UI 원칙: 글자를 최소화하고 아이콘과 손가락 안내 애니메이션을 씁니다. 블록은 색과 무늬를 함께 써서 색약 사용자도 구분할 수 있게 합니다. 터치 영역은 크게 잡습니다.

## 8. 위험 요소

| 위험 | 설명 | 대응 |
|---|---|---|
| 수요 불확실 | 로블록스 순수 퍼즐은 성적이 작음 (2-2절) | 프로토타입 단계에서 "샌드박스와 전시" 유무를 A/B로 비교 |
| 3D 조작 난이도 | 터치 화면에서 3D 블록을 회전하고 배치하기 어려움 | 초반 스테이지는 2.5D(한 면 고정), 회전은 버튼 하나로 90도씩 |
| 콘텐츠 소모 | 스테이지를 손으로 만들면 공급이 느림 | 레벨 편집기를 먼저 만들고 AI로 후보를 생성한 뒤 사람이 검수. 난이도는 톱니 모양 곡선(쉬움-어려움 반복) 참고 https://paperswithcode.com/paper/elimination-from-design-to-analysis |
| IP 유사성 | 블록 조립 = 특정 완구 연상 위험. 기준 레퍼런스(3절)와 닮아 보일 위험 | 돌기 없는 정육면체만 사용. 미니피규어형 캐릭터, 특정 완구의 색 조합과 상자 디자인을 모방하지 않음. 레퍼런스의 디오라마 구성, 스토리, 레벨을 재현하지 않음. 게임 문구, 썸네일, 설명문, 태그에 레퍼런스와 브랜드 이름을 쓰지 않음 |
| 아동 보호 | 샌드박스 작품에 부적절한 모양(글자, 상징)이 나올 수 있음 | 전시관은 좋아요 스탬프만 허용(자유 채팅 없음). 신고 버튼과 운영자 숨김 기능 제공. 로블록스는 2026년 1월부터 채팅에 연령 확인을 요구함 https://www.nasdaq.com/press-release/roblox-requires-users-worldwide-age-check-access-chat-2026-01-07 |
| 개인정보·광고 규제 | 미국 COPPA 개정(2025), 영국 아동 연령 적합 설계 기준 | 자체 외부 데이터 수집 없음. 로블록스 기본 기능만 사용. https://www.whitecase.com/insight-alert/unpacking-ftcs-coppa-amendments-what-you-need-know , https://techcrunch.com/2020/01/22/uk-watchdog-sets-out-age-appropriate-design-code-for-online-services-to-keep-kids-privacy-safe |

## 9. 퍼즐 디자인 참고

- 좋은 퍼즐은 단순한 규칙에서 "어, 이게 되네?"라는 발견이 나오게 만들어야 합니다 (Jonathan Blow의 퍼즐 설계 방식). https://gamedeveloper.com/design/indiecade-inside-jonathan-blow-s-puzzle-design-process
- 좋은 퍼즐의 요소로 메커닉과 "캐치"(겉보기 모순)를 꼽은 Game Maker's Toolkit 영상(2018). https://amara.org/v/C3BEg/
- 대형 퍼즐 게임은 초반 레벨을 짧고 쉽게 유지합니다. Royal Kingdom은 버전 1과 2 사이에 첫 13개 레벨을 그대로 유지했습니다. https://www.deconstructoroffun.com/blog/2024/07/01/royal-kingdom-will-it-outgrow-its-big-brothers-influence

## 10. 데모 디자인

### 10-1. 와이어프레임 (demo/ 폴더)

| 파일 | 화면 |
|---|---|
| [bp-01-level-select.svg](./demo/bp-01-level-select.svg) | 스테이지 선택(월드맵) + 모드 3개 |
| [bp-02-puzzle-play.svg](./demo/bp-02-puzzle-play.svg) | 조립 퍼즐 플레이 화면 |
| [bp-03-result.svg](./demo/bp-03-result.svg) | 클리어 결과와 보상 |
| [bp-04-sandbox.svg](./demo/bp-04-sandbox.svg) | 자유 조립(샌드박스)과 전시 |
| [bp-05-first5min.svg](./demo/bp-05-first5min.svg) | 첫 5분 스토리보드 |

### 10-2. 첫 5분 플레이 흐름 (목표 시간은 예시 데이터)

| 시각 | 무엇을 하나 | 설계 의도 |
|---|---|---|
| 0:00 | 작업대에 스폰. 빈 실루엣 1개와 조각 1개만 보임 | 설명 없이 "넣으면 된다"를 알게 함 |
| 0:20 | 1번 스테이지: 조각 1개를 드래그 → 즉시 완성 → 작은 연출 | 20초 안에 첫 성공 |
| 0:50 | 2번: 회전이 필요한 조각. 회전 버튼이 반짝임. 고스트 미리보기로 붙을 자리 표시 | 조작을 한 번에 하나씩 가르침 |
| 1:15 | 길 잇기 첫 스테이지: 조각 2개로 다리를 놓으면 꼬마 로봇이 건너감 | 두 번째 스테이지 유형 소개, 말 없는 이야기 시작 |
| 1:40 | 3번: 조각 3개, 놓는 순서를 고민하기 시작 | 첫 "생각하는" 순간 |
| 2:40 | 첫 큰 연출: 완성물(수레)이 굴러감 + 새 색 해금 | 핵심 차별점을 일찍 보여줌 |
| 3:30 | 샌드박스 열림. 방금 얻은 블록으로 아무거나 짓기 | 창작 루프 소개 |
| 4:30 | 전시관 구경. 남의 작품에 좋아요 스탬프 | 사회적 루프 소개, 재방문 동기 |

측정할 것: 스테이지별 이탈률, 스테이지별 평균 소요 시간, 힌트와 되돌리기 사용 횟수, 샌드박스 진입률.

### 10-3. UI 구성

| 영역 | 요소 |
|---|---|
| 상단 | 스테이지 번호, 남은 조각 수, 일시정지 |
| 중앙 | 3D 작업대(쿼터뷰), 점선 실루엣 또는 길 목표 지점, 배치된 블록, 고스트 미리보기와 바닥 그림자 |
| 하단 | 조각 트레이(가로 스크롤, 드래그해서 배치) |
| 우측 | 회전, 되돌리기, 힌트, 시점 버튼 (큰 원형) |
| 우하단 | 완성 확인 (주요 행동 버튼은 늘 같은 자리) |
| 결제 관련 | 일반 버튼과 다른 색. 구매 전 확인창 2단계. 퍼즐 화면 안에는 결제 버튼을 두지 않음 |
