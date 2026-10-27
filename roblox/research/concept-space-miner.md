# 컨셉 C — 우주 채굴·해적 샌드박스 (가칭: "별광맥 항로")

> StarRoad 게임개발센터 · 컨셉 조사 문서 · 작성일 2026-10-27
> 제환님 요청: 큰 우주 샌드박스 게임처럼 **광물 채굴 → 크레딧 → 우주선 구매·교체 → 행성 간 이동 → 다른 플레이어 우주선에 침입해 자원 약탈**.
> 규칙: 레퍼런스 게임의 이름은 **3절(내부 조사용)과 이 문서의 표**에만 씁니다. 게임 안 문구, 에셋, 썸네일, 설명문, 코드 이름에는 레퍼런스의 이름, 로고, 캐릭터, 지명, 함선 이름, 아트, 음악, 고유 용어를 쓰지 않습니다. 실존 아이돌은 쓰지 않습니다. 출처가 없는 숫자는 **(예시 데이터)**로 표시했습니다.
> **신뢰도 주의:** 이번 조사 환경에서는 웹 페이지를 직접 열 수 없어서(프록시 차단), 모든 수치를 **검색 결과 발췌문으로 확인**했습니다. 로블록스 방문 수와 동시 접속자는 제3자 추적 사이트(Rolimons, RoWatcher, Rotrends)의 날짜별 스냅샷이며, 추적 사이트끼리 숫자가 다를 때는 둘 다 적었습니다. 외부 자료에 쓰기 전에 링크를 직접 열어 다시 확인해야 합니다.

## 1. 한 줄 컨셉

작은 채굴선을 타고 소행성대에서 광석을 캐서 정거장에 팔고, 번 크레딧으로 더 큰 배를 사서 더 먼 성계로 나갑니다. 위험을 감수하고 싶은 플레이어만 **"붉은 항로"(PvP 동의 구역)**에 들어가 다른 플레이어의 화물을 빼앗거나 지킵니다. **배와 장비는 절대 잃지 않고, 잃을 수 있는 것은 그 항해에서 실은 화물 일부뿐입니다.**

## 2. 비슷한 인기작 (출처 있는 숫자만)

### 2-1. 로블록스 — PvP·약탈·바다/우주 항해 계열

| 게임 | 수치 (스냅샷 날짜) | 이 컨셉과의 관련 | 출처 |
|---|---|---|---|
| Blox Fruits | 방문 651억 이상, 최고 동시 접속 2,781,531 (2024-12-31) | **PvP 켜기/끄기 + 안전지대**의 대표 사례(5-1절) | https://www.rolimons.com/game/2753915549 |
| Blox Fruits | 최고 동시 접속 2,768,133 (2024년 12월), 첫 100만 동시 접속 2023년 10월, 2026년 3월까지 방문 600억 돌파 | 같은 게임, 다른 추적 사이트 | https://rowatcher.com/news/the-blox-fruits-timeline-from-2019-launch-to-60-billion-visits-in-2026 |
| Jailbreak | 방문 약 80.6억, 역대 최고 동시 접속 17.3만 (RoWatcher, 2026년 6월) / 53만 399 (Rolimons, 2020-04-04). 추적 사이트끼리 다름 | 경찰·도둑 역할을 **고르는** 약탈 게임 | https://rowatcher.com/games/245662005/jailbreak , https://www.rolimons.com/game/606849621 |
| Build a Boat for Treasure | 방문 약 52억, 즐겨찾기 약 860만, 동시 접속 약 1.4만 | 배 만들기 + 항해 | https://allthings.how/?p=191775 |
| Pilfering Pirates | 방문 12억, 최고 동시 접속 1.56만, 14일 평균 동시 접속 약 3,200 (2026-07-15 갱신) | **배끼리 싸우고 상대 배에서 금을 훔침** — 가장 가까운 PvP 약탈 루프 | https://rotrends.com/game/2220495353 |
| Arcane Odyssey | 방문 약 1.54억~1.56억, 최고 동시 접속 7천(RoWatcher, 2026년 5월) / 2.4만(Rotrends). 추적 사이트끼리 다름 | 배로 바다 항해 RPG | https://rowatcher.com/games/1180269832/arcane-odyssey , https://rotrends.com/game/1180269832 |
| Pirate Mayhem | 방문 25,868,790, 최고 동시 접속 2,318 (2026-01-10), 30일 최고 244 | 해적 PvP | https://www.rolimons.com/game/110823256031006 |

### 2-2. 로블록스 — 채굴·우주 계열

| 게임 | 수치 (스냅샷 날짜) | 출처 |
|---|---|---|
| Mining Simulator 2 | 방문 210,750,547, 최고 동시 접속 76,120 (2022-07-09), 30일 최고 100 | https://www.rolimons.com/game/9551640993 |
| Mining Simulator (1편) | 방문 약 8.3억 (앞선 조사 sv 문서에서 인용) | https://rotrends.com/game/564406126 |
| Ultimate Mining Tycoon | 방문 약 9,080만 | https://www.rolimons.com/game/18680867089 |
| Space Sailors (로켓 비행 시뮬레이터) | 방문 79,863,980 이상, 최고 동시 접속 5,885 (2026-04-11) | https://www.rolimons.com/game/5000143962 |
| Azure Mines | 방문 약 5,200만, 즐겨찾기 817,481, 최고 동시 접속 668 (2021-04-29), 서버당 10명 | https://www.rolimons.com/game/428114181 |
| Space Combat Tycoon | 방문 약 2,580만 | https://www.rolimons.com/game/3778517789 |
| Space Station Tycoon | 방문 약 2,420만 | https://www.rolimons.com/game/7535149098 |
| Starscape (오픈 우주 탐험·전투, 2017) | 방문 16,075,032, 최고 동시 접속 1,453 (2021-03-18), 30일 최고 54 | https://www.rolimons.com/game/679715583 |

→ **해석(분석):**
1. **본격 우주 샌드박스(Starscape)는 로블록스에서 작습니다.** 깊고 복잡한 우주 게임은 로블록스의 주 사용자층과 잘 맞지 않았다는 신호로 봅니다.
2. **크게 성공한 것은 "단순한 성장 + PvP는 선택"(Blox Fruits)과 "역할을 고르는 약탈"(Jailbreak)**입니다. 이 컨셉도 우주 시뮬레이션 깊이보다 **채굴 손맛 + 배 수집 + 선택형 약탈**에 집중해야 합니다.
3. 채굴 시뮬레이터는 출시 직후 정점(Mining Simulator 2: 2022년 7만 6천 → 30일 최고 100)을 찍고 빠르게 식는 패턴이 보입니다. 장기 리텐션 장치(4-3절)가 필요합니다.
4. 로블록스 전체 동시 접속은 2026-10-27 02:00 UTC 기준 약 960만이었습니다. https://rowatcher.com/roblox-player-count

## 3. 레퍼런스 분석 (내부 조사용)

> ⚠️ **이 절은 내부 조사 문서에만 둡니다.** 아래 게임들의 이름, 로고, 함선·회사·행성·정거장 이름, 화폐 이름, 아트, 음악, UI는 우리 게임 어디에도 쓰지 않습니다. 가져오는 것은 **재미의 구조**뿐입니다.

### 3-1. Star Citizen (기준 레퍼런스)

**기본 정보**
- 크라우드펀딩 누적액이 2026년 5월 24일에 10억 달러를 넘었습니다. https://gagadget.com/en/712046-star-citizen-hits-1-billion-in-funding-and-still-has-no-release-date-amp/ (같은 날짜: https://es.vgtimes.com/articles/164362-star-citizen-one-billion-dollars.html)
- 2025년 12월 초 누적 후원액은 917,667,428달러였습니다. https://massivelyop.com/2025/12/02/star-citizen-funding-roars-past-900m/
- 개발 기간 동안 주 수입원은 후원 상점(Pledge Store) 판매와 선택 구독입니다. https://www.galaxus.de/en/page/aerger-um-star-citizen-community-criticises-pay-to-win-decision-of-developers-38031

**재미 요소 분석**

| 축 | 레퍼런스에서는 | 왜 재미있나 (분석) | 출처 |
|---|---|---|---|
| **핵심 루프 — 채굴** | 탐사(스캔) → 파쇄 → 추출 → 정제 4단계 | 단계마다 판단이 있음. 단순 클릭이 아니라 "기술" | https://starcitizen.tools/Mining |
| **긴장감 — 파쇄 게이지** | 레이저 출력을 조절해 바위 에너지를 초록 구간에 유지해야 깨짐. 과충전하면 바위가 폭발하고 배까지 다칠 수 있음 | **위험과 보상이 손끝에 있는 미니게임.** 우리 압력 게이지(SP-02)의 근거 | https://starcitizen.tools/3.2 |
| 정보 = 보상 | 스캔하면 바위의 성분이 보임 | 어느 바위를 캘지 고르는 재미 | https://starcitizen.tools/Update%3AStar_Citizen_Alpha_3.2.0 |
| 경제 판단 | 정제소 수수료가 이익에 영향. 수수료 낮은 곳, 대량 정제가 유리 | "어디서 팔까" 고민 = 중간 루프 | https://heartbeatapi.appbase.io/?p=6814 (신뢰도 낮은 사이트) |
| **성장 — 배 구매** | 게임 안 화폐로 매장에서 배를 사고, 일부는 대여만 가능 | 배가 곧 레벨. 눈에 보이는 성장 | https://starcitizen.tools/Purchasing_ships |
| 이동 | 퀀텀 드라이브: 충전·보정 후 연료를 써서 장거리 이동, 속도와 연료의 교환 | 출발 전 준비 → 도착의 기대감 | https://starcitizen.tools/Quantum_Drive |
| **보험** | 기본 선체와 기본 무기만 보험 처리. 개조 부품과 화물은 제외. 청구 대기 시간과 빠른 처리 수수료 | **"배는 돌아오지만 화물은 위험"** — 우리 손실 한도 설계의 뼈대 | https://starcitizen.tools/Ship_insurance |
| 화물 위험 | "사고든 해적이든 화물 손실의 모든 위험은 플레이어가 진다" | 운송 = 긴장감 | https://starcitizen.tools/Cargo |
| **해적 — 약탈 흐름** | 화물선을 무력화 → 트랙터 빔으로 화물을 내 배로 옮김 → 해적 전초기지에서 판매 | 침입 → 훔치기 → 도망의 3단 긴장 | https://starcitizen.tools/Trading |
| 해적 설계 의도 | 배를 부수기 어렵게 만들어, 즉시 격침보다 탑승이나 "통행료 협상"을 유도 | 약탈이 "죽이기"가 아니라 "빼앗기" | https://starcitizen.tools/Piracy |
| **안전지대** | 휴게 정거장 주변 "휴전 구역"에서는 개인 화기 사용 불가. 3.11부터 정거장 주변 함선 전투는 허용, 구역 안에서 배·방어 시설을 공격하면 중범죄 | 쉬는 곳이 있어야 위험한 곳이 의미 있음 | https://robertsspaceindustries.com/spectrum/community/SC/forum/190048/thread/star-citizen-alpha-3-11-0-live-6218077-patch-notes/ |
| 범죄 기록 | 범죄 등급 2 이상이면 감옥행. 형기는 접속하지 않아도 실제 시간으로 흐름 | 해적에게도 대가가 있어야 균형 | https://starcitizen.tools/Prison , https://www.gamestar.de/artikel/star-citizen-knast,3358578.html |

**비판받은 점 (우리가 피할 것)**

| 문제 | 내용 | 출처 | 우리 대응 |
|---|---|---|---|
| **페이투윈 논란** | 기동성·최고 속도를 올리는 부품을 처음에 현금 전용으로 팔았다가 반발 후 게임 화폐로도 살 수 있게 바꿈 | https://hothardware.com/news/star-citizen-dev-responds-to-angry-backlash | 성능 부품은 **로벅스로 팔지 않음**(6-2절) |
| 고가 함선 | 2014년 한정 판매 함선 200척을 척당 2,500달러에 판매. 다른 고급 함선은 25,000달러로 보도 | https://robertsspaceindustries.com/en/comm-link/transmission/14314-Star-Citizen-Anniversary-Sale , https://mein-mmo.de/en/the-5-most-expensive-ships-in-star-citizen,1246370/3 | 아동 플랫폼에서는 절대 따라 하지 않음 |
| 현금 자산과 노력 자산의 차이 | 현금으로 산 배는 데이터 초기화(와이프)에서 살아남고, 게임 화폐로 산 배는 패치마다 달랐음 | https://www.gamepressure.com/newsroom/wipe-in-star-citizen-315/zb3987 | 우리는 와이프를 하지 않거나, 한다면 **모든 배를 동일하게** 보존 |
| 괴롭힘 | 개발사 운영 포럼에 그리핑 불만 글 | https://robertsspaceindustries.com/spectrum/community/SC/forum/3/thread/to-the-griefers-i-m-not-ok-i-m-p-ssed (검색 제목만 확인) | 재침입 금지, 손실 한도, 동의 구역 |
| 미완성 | 2026년에도 정식 출시일 없음. 정식 버전은 2027년 말~2028년 보도 | https://gagadget.com/en/712046-star-citizen-hits-1-billion-in-funding-and-still-has-no-release-date-amp/ | 범위를 작게: 1인 팀은 "우주 전체"가 아니라 "소행성대 하나"부터 |

### 3-2. 보조 레퍼런스 — 위험 구역과 PvP 동의 설계

| 게임 | 방식 | 출처 | 배울 점 |
|---|---|---|---|
| EVE Online | 하이섹(0.5~1.0): 보안 NPC가 공격자를 처벌(1.0은 즉시, 0.5는 약 19초). 로우섹(0.1~0.4): 보안 NPC 없음, 관문 포탑만. 널섹: 무법 | https://wiki.eveuniversity.org/HiSec , https://wiki.eveuniversity.org/Tips_For_War , https://wiki.eveuniversity.org/0.0 | **구역별 위험도 3단계** = 우리 초록·노랑·빨강 |
| EVE Online | 하이섹도 완전히 안전하지 않음. 실은 화물이 공격자 배값보다 비싸면 "자폭 습격"이 이득 | https://wiki.eveuniversity.org/Tips_For_War | 안전지대는 **완전히 안전해야** 아이들이 믿음 |
| Elite Dangerous | 오픈(PvP 가능), 비공개 그룹, 솔로 3가지 모드. 같은 은하·경제를 공유하고 언제든 같은 배로 전환 | https://steamcommunity.com/app/359320/discussions/0/2149846913188383049 (플레이어 포럼) | PvP는 **모드 선택**이어야 함 |
| Elite Dangerous | 가장 큰 비공개 그룹이 동의 없는 PvP를 금지 | https://steamcommunity.com/app/359320/discussions/0/4203615946839107019 (플레이어 포럼) | 플레이어가 스스로 PvE 공간을 만들 정도로 수요가 있음 |
| Sea of Thieves | 다른 배를 가라앉히고 보물을 빼앗을 수 있음. 동맹도 배신 가능 | https://en.wikipedia.org/wiki/Sea_of_Thieves | 약탈 루프의 재미 |
| Sea of Thieves | 대표 깃발(에미서리)을 올리면 보상이 오르지만 표적이 됨. 다른 대표 깃발을 가라앉히는 세력이 보상받고, 그 배들은 지도에 항상 표시 | https://gamesradar.com/sea-of-thieves-emissaries | **위험을 스스로 고르면 보상이 오름** = 붉은 항로 시세 상승 |
| Sea of Thieves | PvE 전용 "Safer Seas"가 2023-12-07(시즌 10)에 나옴. 처음엔 금·평판 30%, 레벨 상한 40 | https://news.instant-gaming.com/en/articles/3830-sea-of-thieves-private-servers-available-from-december-7 , https://caniplaythat.com/2023/09/22/safer-seas-brings-relaxed-more-accessible-mode-to-sea-of-thieves/ | PvP 게임도 결국 PvE 전용 모드를 넣음 |
| Sea of Thieves | 패치 3.2.2(2024년 12월 무렵)에 Safer Seas의 금을 100%로 올리고 평판 상한을 25로 낮춤 | https://seaofthieves.wiki.gg/wiki/High_Seas | PvE 보상을 너무 깎으면 불만 → **안전 쪽도 충분히 보상** |
| Sea of Thieves | 2018년 패치 1.0.2에서 가라앉은 배를 더 멀리 부활시켜 반복 공격을 막음 | https://mein-mmo.de/en/sea-of-thieves-update-1-0-2,221303/ | **재침입 금지 시간**의 근거 |
| Sea of Thieves | 2024년 고수가 신규 배를 계속 노려 "플레이 시간이 낭비될 때까지" 괴롭힌다는 불만 | https://steamcommunity.com/app/1172620/discussions/5/6361980908415872976 (개인 글) | 레벨 차 매칭 제한 |
| No Man's Sky | 멀티플레이 PvP는 선택. 다른 플레이어가 내 물건을 훔칠 수 없고 해적 화물선은 NPC뿐 | https://news.xbox.com/en-us/2018/07/17/multiplayer-new-no-mans-sky-trailer/ , https://steamcommunity.com/app/275850/discussions/0/3801650156488010808 (포럼) | 해적 콘텐츠를 **NPC로** 먼저 제공 = 노랑 구역 |

### 3-3. 재미 요소 정리 (4축)

| 축 | 레퍼런스의 핵심 | 아이용으로 바꾸면 |
|---|---|---|
| 핵심 루프 | 스캔 → 파쇄 → 운반 → 판매 → 배 업그레이드 | 스캔(색으로 표시) → 압력 게이지 미니게임 → 화물칸 → 판매 |
| 보상 | 크레딧, 더 큰 배, 희귀 광석 | 크레딧, **배 수집(보관함)**, 광석 도감 |
| 긴장감 | 파쇄 실패, 해적, 화물 손실 | 파쇄 실패(조각 일부 손실), NPC 해적, **동의한 경우에만** PvP 약탈. 손실 상한 고정 |
| 성장 | 배 크기·역할, 장비 | 배 3계열(채굴·운송·요격), 레이저 등급, 새 성계 해금 |

## 4. 오리지널 컨셉 — "별광맥 항로" (가칭)

### 4-1. 세계관
- 오래전 부서진 행성의 조각이 띠를 이룬 **"부스러기 성계"**. 조각마다 빛나는 광석(푸른 결정, 노을 구리, 별꿀 호박 등 자체 이름)이 들어 있습니다.
- 플레이어는 성계 입구의 **"닻별 정거장"**에서 첫 배를 받은 신입 광부입니다. 정거장은 오래된 등대를 개조한 곳이라 그 빛이 닿는 곳에서는 누구도 싸울 수 없습니다(= 안전지대의 세계관 설명).
- 성계 깊은 곳 "붉은 항로"에는 시세가 두 배인 희귀 광맥이 있지만, 그곳에 들어가면 다른 광부가 화물을 노릴 수 있습니다. 플레이어는 **광부, 호위대, 약탈자** 중 원하는 방식으로 삽니다.
- 모든 이름(정거장, 광석, 배, 성계)은 자체 창작입니다. 배 이름은 동물 이름(참새호, 곰돌이호, 매처럼호)으로 아이들이 기억하기 쉽게 합니다.

### 4-2. 핵심 루프

```
정거장(안전) → 출항 → 소행성 스캔 → 압력 게이지로 파쇄 → 조각 수거 → 화물칸 가득
   ↑                                                            ↓
배 구매·교체 ← 크레딧 ← 판매(정거장 시세) ← 귀환(위험 구역이면 약탈 위험)
```

- **짧은 루프 (2~3분, 예시 데이터):** 스캔 → 파쇄 → 수거 → 귀환 → 판매
- **중간 루프 (한 세션):** 크레딧 모아 레이저 강화 또는 새 배 → 더 큰 소행성, 더 먼 구역
- **긴 루프 (주간):** 배 수집, 광석 도감, 주간 "광맥 폭풍" 이벤트(특정 구역 시세 상승), 함대(친구 그룹) 목표
- **선택 루프 (붉은 항로):** 약탈자 = 요격선으로 상대 화물칸에 침입해 상자 들고 도망 / 호위대 = 친구 화물선 지키고 보상 나눔

### 4-3. 리텐션 장치 (재방문 이유)
- **오늘의 의뢰 3개**와 **매일 바뀌는 광맥 위치** → 하루 첫 게임 3개 안에 들기(Creator Rewards 일일 참여 조건, 6-1절)
- **배 수집 보관함**: 배는 팔지 않아도 보관됨. 수집 자체가 목표
- **함대 초대 보너스**: 친구 초대 링크로 들어온 신규 플레이어와 함께 출항하면 둘 다 보너스 → Creator Rewards 사용자 확장 보상과 맞물림

### 4-4. 첫 5분 (시각은 예시 데이터)

| 시각 | 무엇을 하나 | 설계 의도 |
|---|---|---|
| 0:00 | 닻별 정거장에서 시작. "출항하기" 버튼 하나만 강조 (SP-01) | 선택지를 하나로 |
| 0:20 | 자동 비행으로 초록 소행성대 도착 | 조작 없이 "우주를 난다" |
| 0:40 | 스캔 버튼 → 소행성이 색으로 빛남. "푸른 결정 62%" | 정보가 보상 |
| 1:00 | 레이저 홀드 → 압력 게이지 → 초록 칸에서 손 떼기 → "쩍!" 갈라짐 (SP-02) | 60초 안에 핵심 손맛 |
| 1:40 | 조각 수거, 화물칸 차오름 | 쌓이는 쾌감 |
| 2:30 | 귀환 버튼 → 판매 → 크레딧 효과 | 루프 한 바퀴 완성 |
| 3:00 | 첫 레이저 강화 무료 | 첫 성장 체감 |
| 3:40 | NPC 해적(노랑 구역) 예고 장면 — 멀리서 지나가는 붉은 배 | 긴장감 예고, 아직 위험 없음 |
| 4:30 | 조선소에서 "곰돌이호 30분 무료 시승" (SP-03) | 다음 목표(배 구매)를 손에 쥐어 줌 |

측정할 것: 첫 파쇄 성공까지 시간, 첫 판매 도달률, 시승 사용률, 5분 안 이탈 단계(커스텀 이벤트 퍼널).

## 5. 초등학생 플랫폼에 맞춘 난이도·PvP·약탈 조절

### 5-1. 근거
- 로블록스 콘텐츠 성숙도: "최소(Minimal)"는 가끔의 약한 폭력, "약함(Mild)"은 반복되는 약한 폭력, "보통(Moderate)"은 보통 수준 폭력과 사실적인 피 약간. https://create.roblox.com/docs/production/promotion/content-maturity
- 약함(Mild) 폭력의 예: 비현실적·암시적 폭력(체력이 0이 되면 몸이 사라짐). 보통(Moderate)은 사실적인 폭력·죽음. https://create.roblox.com/docs/en-us/production/promotion/content-maturity
- 최소·약함 등급 게임은 로블록스 키즈(5~8세)와 셀렉트(9~15세) 계정 등급에 노출되고, 보통 등급은 셀렉트와 일반(16세 이상)에 노출된다고 보도·문서화됐습니다. https://create.roblox.com/docs/en-us/production/promotion/content-maturity , https://engadget.com/gaming/roblox-introduces-mandatory-age-gated-account-tiers-121535702.html
- 키즈·셀렉트 계정은 2026-04-13에 발표되어 2026년 6월 초 도입됐습니다. 키즈 계정은 선별 절차를 통과한 최소·약함 게임만 볼 수 있고 소통은 기본 꺼짐입니다. https://www.businesswire.com/news/home/20260413497398/en/Roblox-Introduces-New-Age-Based-Accounts-and-Expanded-Parental-Controls-for-Users-Under-16
- 로블록스 커뮤니티 기준은 무기와 폭력은 허용하지만 사실적인 잔혹 묘사는 금지합니다. 게임 속 가상의 절도·약탈 메커닉을 따로 다루는 규정은 찾지 못했습니다. https://about.roblox.com/en-au/community-standards
- 로블록스는 2026년 1월 7일부터 전 세계에서 채팅에 연령 확인을 요구합니다. https://www.nasdaq.com/press-release/roblox-requires-users-worldwide-age-check-access-chat-2026-01-07
- Blox Fruits의 PvP 규칙(로블록스 안 선례): 레벨 20 초과부터 PvP 해제, 켜고 끌 수 있고 죽은 뒤 15분이 지나면 자동으로 다시 켜짐. https://blox-fruits.fandom.com/wiki/Levels 안전지대에서는 두 사람 모두 이미 전투 중이 아니면 PvP 불가, 안에서는 이동 속도 약 37.5% 감소. https://blox-fruits.fandom.com/wiki/Safe_Zone 비공개 서버에서는 PvP를 전부 끄는 모드를 고를 수 있음. https://blox-fruits.fandom.com/wiki/Private_Servers

### 5-2. 우리 규칙 (제안, 수치는 예시 데이터)

| 장치 | 규칙 | 이유 |
|---|---|---|
| **목표 성숙도** | "약함(Mild)" — 배는 폭발하지 않고 "기절(전원 꺼짐)" 연출, 사람 캐릭터 간 무기 전투 없음. 침입 시 몸싸움 대신 **상자 들고 술래잡기** | 키즈·셀렉트 계정 노출 유지 |
| **안전지대** | 닻별 정거장과 초록 구역은 **완전 안전**: 공격, 갈고리, 침입 시스템 자체가 작동하지 않음(Blox Fruits처럼 "둘 다 전투 중이면 예외"를 두지 않음) | EVE의 "하이섹도 안전하지 않다"를 반면교사로 |
| **3단계 구역** | 초록(PvE, NPC 위험도 없음) / 노랑(NPC 해적만) / 빨강(PvP 동의 구역) (SP-04) | EVE 구역 등급, No Man's Sky의 NPC 해적 |
| **PvP 동의** | 빨강 구역 입구 게이트에서 "동의하고 진입" 버튼을 눌러야 들어감. 해적 모드(갈고리)는 빨강 구역에서만 작동 | Elite의 모드 선택, Sea of Thieves의 Safer Seas |
| **연령 기본값** | 빨강 구역 게이트는 레벨 조건(예시 데이터: 레벨 8) + 처음 진입 시 규칙 설명 화면. 13세 미만 계정은 기본 숨김으로 할지 **결정 필요(README 질문)** | 초등 저학년 보호 |
| **손실 한도** | 빨강 구역에서 잃을 수 있는 것은 **그 항해 화물의 최대 30%(상자 3개)**. 배·장비·크레딧·보관 화물은 절대 잃지 않음 | 레퍼런스의 "화물은 위험, 배는 보험"을 아동용으로 축소 |
| **보험** | 모든 배 기본 보험 무료. 기절하면 정거장으로 귀환, 수리비 없음 | 손실 공포 최소화 |
| **재침입 금지** | 같은 상대를 10분간 다시 노릴 수 없음 | Sea of Thieves 반복 공격 대응 |
| **레벨 차 매칭** | 갈고리는 레벨 차 ±5 안의 배에만 걸림 | 고수의 신규 괴롭힘 방지 |
| **도망 수단** | 방어 측 점프 충전이 끝나면 침입 자동 종료. 문 잠금, 보호막, 함대 호출 (SP-05) | 피해자에게도 "할 수 있는 것"을 줌 |
| **약탈자에게도 대가** | 약탈 성공 시 "현상금 표시"가 붙어 일정 시간 다른 플레이어의 표적이 되고 정거장 상점 이용 제한(예시 데이터: 5분) | 레퍼런스의 범죄 기록·감옥을 가볍게 |
| **안전 쪽 보상** | 초록 구역만 다녀도 모든 배와 장비를 얻을 수 있음. 빨강 구역은 희귀 광석 시세만 높음 | Sea of Thieves가 PvE 보상을 100%로 올린 교훈 |
| **소통** | 침입 상대에게 글 채팅 대신 정해진 이모트만. 신고·차단 버튼 상시 표시 | 연령 확인 채팅 정책과 맞춤 |

## 6. 수익화

로블록스 수익 규칙은 [game-dev-procedure.md 7절](./game-dev-procedure.md)을 기준으로 합니다.

### 6-1. 수단

| 수단 | 안 | 원칙 / 근거 |
|---|---|---|
| 게임 패스 (영구) | 배 꾸미기 세트(도색, 엔진 불꽃 색, 데칼), 정거장 개인 격납고 확장(보관 칸), "함대 깃발" 꾸미기, 자동 수거 드론(편의) | 한 번 사서 계속 쓰는 혜택. https://create.roblox.com/docs/production/monetization/passes.md |
| 개발자 상품 (소모) | 꾸미기 재화 묶음, 30분 "광맥 탐지기" 부스트(희귀 광석 위치 표시, 확률은 바꾸지 않음) | 반복 구매 상품. https://create.roblox.com/docs/production/monetization/developer-products.md |
| 수수료 | 게임 패스·개발자 상품 모두 제작자 몫 70% | https://create.roblox.com/docs/monetize-experiences |
| **Creator Rewards** (2025-07-24부터 Premium Payouts 대체) | ① 일일 참여: 활성 지출자(최근 60일 9.99달러 이상 지출)가 그날 첫 게임 3개 안에서 내 게임을 10분 이상 하면 1인당 하루 5로벅스 → "오늘의 광맥"으로 아침에 켤 이유. ② 사용자 확장: 링크나 검색으로 들어온 신규·복귀 사용자가 첫 두 달간 쓴 금액 중 처음 100달러의 35% → 함대 초대 링크 | https://create.roblox.com/docs/production/monetization/engagement-based-payouts , https://create.roblox.com/docs/en-us/creator-rewards , https://devforum.roblox.com/t/introducing-creator-rewards-earn-more-by-growing-the-community/3777628 |
| 지급 보류 | Creator Rewards 로벅스는 60일 보류 후 지급 | 같은 DevForum URL. 초기 현금 흐름 계획에 반영 |
| 참고(일화) | 전환 후 10일 기준 45,000 → 13,925로벅스로 줄었다는 개발자 불만 글 | https://devforum.roblox.com/t/shorten-the-hold-period-of-engagement-payouts-or-restore-the-old-premium-payouts-system/3956591 (개인 사례, 일반화 금지) |
| DevEx | 1로벅스당 0.0038달러(2025-09-05부터) | https://create.roblox.com/docs/production/monetization/developer-exchange |

### 6-2. 페이투윈 피하기

| 하지 않는 것 | 이유 |
|---|---|
| 성능 좋은 배, 레이저, 화물칸을 로벅스로 판매 | 레퍼런스의 부품 현금 판매 반발(3-1절). 특히 PvP가 있는 게임에서 성능 판매는 약탈의 승패를 돈으로 정함 |
| 로벅스로 크레딧 구매 | 크레딧 = 배 = 성능이므로 간접 페이투윈 |
| 유료 랜덤 상자(배 뽑기) | 로벅스 또는 로벅스로 산 재화로 사는 랜덤 아이템은 모든 결과와 % 확률(합계 100%) 공개 의무. https://create.roblox.com/docs/en-us/production/monetization/paid-random-items 초등 타깃이므로 아예 넣지 않음(앞선 두 컨셉과 같은 방침) |
| 유료 "보험", "약탈 방어막" | 안전을 돈으로 사게 하면 PvP 구역이 돈 내는 사람만 안전한 구역이 됨 |
| 빨강 구역 입장권 판매 | 위험 선택은 무료여야 동의가 진짜 동의 |

**판매해도 되는 것:** 외형(같은 성능, 다른 모양의 배 스킨 포함), 보관·정리 편의, 시간 절약형 부스트 중 PvP에 영향이 없는 것(초록 구역 전용 자동 수거 등). 원칙: **"돈을 쓴 플레이어와 안 쓴 플레이어가 빨강 구역에서 만났을 때 승패가 바뀌면 안 된다."**

## 7. 개발 난이도와 MVP (1인 + AI 팀 기준)

### 7-1. 기술 난이도 (분석)

| 요소 | 난이도 | 이유 |
|---|---|---|
| 우주선 비행 조작(모바일 포함) | 중상 | 3D 비행 + 터치 조작. 모바일에서 어지럽지 않게 고정 고도 "평면 비행"으로 단순화 권장 |
| 채굴 미니게임 | 하 | UI 게이지 + 서버 판정 |
| 경제(판매·구매·데이터 저장) | 중 | DataStore, 서버 권한 거래, 복제 버그 방지 |
| 배 여러 종 + 교체 | 중 | 모델 + 능력치 테이블(Configs로 관리) |
| 성계 이동 | 하~중 | 구역마다 별도 장소(Place)로 텔레포트하면 단순 |
| **PvP 탑승 침입** | **상** | 움직이는 배 위 물리, 지연 보정, 악용(무적·순간이동 해킹) 방지, 신고 처리 |
| 안전 규칙(구역, 동의, 손실 한도) | 중 | 서버 쪽 규칙 엔진. 반드시 서버에서 판정 |

### 7-2. MVP 범위 (제안)

| 단계 | 포함 | 제외 | 기간(예시 데이터) |
|---|---|---|---|
| 7일 장난감 프로토타입 | 회색 박스 소행성 1개, 압력 게이지 채굴, 판매 1곳 | 배 교체, PvP | 1주 |
| MVP (비공개 테스트) | 정거장 + 초록·노랑 구역, 배 3종, 레이저 강화 3단계, NPC 해적, 의뢰 3개, 저장 | **플레이어 간 PvP 약탈** | 4~6주 |
| 공개 베타 | 꾸미기 게임 패스, 함대(친구) 출항, 광석 도감 | PvP | +2~3주 |
| PvP 확장 | 빨강 구역, 탑승 침입, 손실 한도, 재침입 금지, 현상금 | — | 리텐션 지표 확인 후 +4주 |

**핵심 판단:** 제환님이 원하는 약탈은 이 컨셉의 개성이지만, 가장 어렵고 가장 위험한 부분입니다. **PvE 루프가 재미있다는 것을 먼저 증명한 뒤** 붉은 항로를 여는 순서를 제안합니다. Sea of Thieves와 No Man's Sky처럼 NPC 해적(노랑 구역)으로 약탈 긴장감을 먼저 맛보게 할 수 있습니다.

## 8. 위험 요소

| 위험 | 설명 | 대응 |
|---|---|---|
| 아동 괴롭힘·그리핑 | 약탈 게임에서 가장 큰 불만(Sea of Thieves 사례) | 동의 구역, 손실 한도, 재침입 금지, 레벨 차 제한, 이모트만 소통 |
| 성숙도 등급 상승 | 무기 전투를 넣으면 "보통"으로 올라 9~15세 노출이 줄어들 수 있음 | 기절 연출, 사람 대 사람 무기 없음 |
| 본격 우주 게임의 작은 시장 | Starscape 수준(방문 1,600만)에 머물 위험 | 깊이보다 손맛과 수집. 썸네일에 "채굴 쩍!" 장면 |
| 시뮬레이터 급랭 | Mining Simulator 2처럼 출시 후 빠르게 식음 | 배 수집, 주간 광맥 폭풍, 함대 목표 |
| 모바일 비행 조작 | 3D 비행은 터치에서 어려움 | 평면 비행 + 자동 항법 |
| 경제 악용 | 복제 버그, 약탈 담합(친구끼리 일부러 빼앗아 주기) | 서버 권한 거래, 같은 상대 반복 제한, 이상 거래 로그 |
| IP 유사성 | 우주 샌드박스 장르의 유명 레퍼런스와 닮아 보임 | 함선·회사·지명·UI·음악 모두 자체 제작. "퀀텀" 등 고유 용어 대신 "점프" |
| 데이터 와이프 불만 | 레퍼런스의 자산 차별 논란 | 와이프하지 않음. 필요하면 모든 자산 동일 보존 |

## 9. 데모 디자인

### 9-1. 와이어프레임 (demo/ 폴더)

| 파일 | 화면 |
|---|---|
| [sp-01-station-hub.svg](./demo/sp-01-station-hub.svg) | 닻별 정거장(허브), 안전지대 표시 |
| [sp-02-mining-hud.svg](./demo/sp-02-mining-hud.svg) | 소행성 채굴 HUD, 압력 게이지 |
| [sp-03-shipyard.svg](./demo/sp-03-shipyard.svg) | 조선소 — 배 구매·교체·대여, 비교 패널 |
| [sp-04-starmap.svg](./demo/sp-04-starmap.svg) | 성계 지도 — 초록·노랑·빨강 구역, PvP 동의 버튼 |
| [sp-05-boarding.svg](./demo/sp-05-boarding.svg) | 붉은 항로 탑승 침입 — 공격·방어 화면, 손실 한도 |

### 9-2. UI 구성

| 영역 | 요소 |
|---|---|
| 좌상단 | 화물 게이지(수치 + 막대), 선체·연료 |
| 상단 중앙 | 지금 할 일 한 줄 안내 |
| 우상단 | **현재 구역 배지(초록·노랑·빨강 + 아이콘 + "PvP 없음/있음" 글자)** — 색만으로 구분하지 않음, 레이더 |
| 좌하단 | 비행 조이스틱 (모바일) |
| 우하단 | 레이저(가장 큰 버튼, 홀드), 스캔, 수거 |
| 하단 중앙 | 정거장 귀환 |
| 허브 | 거래소, 조선소, 정비소, 의뢰 게시판, 출항 버튼 |
| 빨강 구역 전용 | 갈고리 버튼(요격선만), 방어 버튼 4개, 침입 타이머 |
| 결제 | 일반 버튼과 다른 색, 구매 확인 2단계. 채굴·전투 HUD에는 결제 버튼 없음 |
| 안전 | 신고·차단 상시, 침입 결과 화면에 "잃은 것 / 지켜진 것"을 함께 표시 |
