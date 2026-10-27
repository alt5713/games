# 컨셉 D — 소울 계열 액션 RPG (가칭: "등불 성채")

> StarRoad 게임개발센터 · 컨셉 조사 문서 · 작성일 2026-10-27
> 제환님 요청: 어려운 액션 RPG처럼 **화톳불 같은 체크포인트·회복·부활, 서로 이어지는 성 맵, 계속 나오는 중간 보스, 플레이어 간 PvP(침입·결투)**.
> 규칙: 레퍼런스 게임의 이름은 **3절(내부 조사용)과 이 문서의 표**에만 씁니다. 게임 안 문구, 에셋, 썸네일, 설명문, 코드 이름에는 레퍼런스의 이름, 로고, 캐릭터, 지명, 보스, 아이템 이름, 아트, 음악, 고유 용어(예: 화톳불, 영혼, 에스트, 축복, 혼백, 표식 이름)를 쓰지 않습니다. 실존 아이돌은 쓰지 않습니다. 출처가 없는 숫자는 **(예시 데이터)**로 표시했습니다.
> **신뢰도 주의:** 이번 조사 환경에서는 웹 페이지를 직접 열 수 없어서(프록시 차단), 모든 수치를 **검색 결과 발췌문으로 확인**했습니다. 로블록스 수치는 제3자 추적 사이트의 스냅샷이고 날짜가 없는 것도 있습니다. Rotrends는 "8월 31일 서비스 종료"를 알려서 수치가 오래됐을 수 있습니다. 외부 자료에 쓰기 전에 링크를 직접 열어 다시 확인해야 합니다.

## 1. 한 줄 컨셉

잠든 성채를 한 구역씩 밝혀 가는 3인칭 액션 RPG입니다. **등불**에 앉으면 회복하고 그 자리에서 부활하지만 적이 다시 나타납니다. 쓰러지면 모은 **불씨**를 그 자리에 떨어뜨리고 되찾으러 가야 합니다. 구역마다 패턴을 읽어야 이기는 **중간 보스**가 버티고, 지름길 문을 열면 성 전체가 하나로 이어집니다. PvP는 **결투 깃발을 켠 사람끼리만** 합니다.

## 2. 비슷한 인기작 (출처 있는 숫자만)

### 2-1. 로블록스 — 전투·보스·어려운 RPG 계열

| 게임 | 수치 (스냅샷 날짜) | 이 컨셉과의 관련 | 출처 |
|---|---|---|---|
| Deepwoken | 최고 동시 접속 3.68만, 방문 16억 (Rotrends, 날짜 없음) / 동시 접속 7,924, 방문 1,522,144,314 (RoWatcher, 날짜 없음) | **가장 가까운 비교작.** 어려운 전투, 캐릭터 영구 사망, 전투 중 로그아웃 처벌 | https://rotrends.com/game/1359573625/Deepwoken , https://rowatcher.com/games/1359573625/deepwoken |
| Deepwoken | 입장에 400로벅스(약 5달러), 종족 다시 뽑기 150로벅스 | 유료 입장 + 유료 랜덤 | https://www.gfinityesports.com/article/is-deepwoken-free-2023-guides-codes-and-more |
| The Strongest Battlegrounds | 최고 동시 접속 140만, 방문 188억~191억 (추적 사이트마다 다름) | 순수 PvP 격투 — PvP 수요의 크기 | https://rotrends.com/game/3808081382/The-Strongest-Battlegrounds |
| Blox Fruits | 2026년 방문 600억, 최고 동시 접속 2,768,133 (2024년 12월) | 안전지대 + 선택형 결투 | https://rowatcher.com/news/the-blox-fruits-timeline-from-2019-launch-to-60-billion-visits-in-2026 |
| DOORS | 최고 동시 접속 26.98만, 방문 76억, 즐겨찾기 810만, 평점 93%, 14일 평균 약 2.23만 | 구역을 하나씩 뚫고 보스급 위협을 넘는 진행 | https://rotrends.com/game/2440500124/DOORS |
| Dungeon Quest! RPG Adventure | 방문 23억, 즐겨찾기 590만 (2026년 7월 말), 추정 매출 1,860만 달러(모델 추정) | 던전 + 보스 반복 | https://profitable.app/roblox/games/dungeon-quest-rpg-adventure |
| Type Soul | 최고 동시 접속 18.76만, 방문 8.172억 (2026-07-09 갱신) | 전투 RPG | https://rotrends.com/game/4871329703 |
| Grand Piece Online | 최고 동시 접속 10.37만, 방문 13억 (Rotrends) / 역대 최고 6.7만 (2026-01-03, RoWatcher) | 보스·PvP RPG | https://rotrends.com/game/648454481/LEOPARD-Grand-Piece-Online , https://rowatcher.com/games/648454481/halloween-pt-1-grand-piece-online |
| Combat Warriors | 방문 약 14.55억, 역대 최고 7천(RoWatcher, 2025-12-06) / 2.71만(Rotrends) | 근접 무기 PvP | https://rowatcher.com/games/1390601379/combat-warriors |
| Dead Rails | 방문 약 61억~64억, 역대 최고 7.9만 (2025-11-28), 30일 38% 감소 | 협동 생존 진행 | https://rowatcher.com/games/7018190066/dead-rails |
| Arcane Odyssey | 방문 1.536억, 역대 최고 약 7천 (2026년 5월) | 오픈 월드 RPG | https://rowatcher.com/games/1180269832/arcane-odyssey |
| Elemental Battlegrounds | 방문 4.271억, 즐겨찾기 240만, 평점 89.7% | 능력 PvP | https://rotrends.com/experience/224422602 |

- Rogue Lineage(Monad Studios 제작. Deepwoken은 Rotrends에 Monad Studios East로 표기): 게임 페이지 설명에 "캐릭터마다 몇 번의 목숨만 있고 그 뒤에는 영원히 죽는다", "손잡아 주는 것이 거의 없는 매우 어려운 게임"이라고 적혀 있습니다. 방문·동시 접속은 찾지 못했습니다. https://www.roblox.com/games/3016661674/p

→ **해석(분석):**
1. **"어렵고 깊은 소울 계열"은 로블록스에 자리가 있습니다**(Deepwoken 방문 15억 이상). 다만 13세 이상 표시(제3자 표기, https://rotrends.com/game/1359573625), 유료 입장, 영구 사망 같은 하드코어 설계라 **초등학생 타깃과는 다릅니다.** 이 빈자리가 기회입니다: "아이도 할 수 있는 소울 계열".
2. **훨씬 큰 시장은 PvP 격투(The Strongest Battlegrounds)와 단계 진행형(DOORS)**입니다. 등불 성채는 DOORS처럼 "다음 구역이 궁금한" 진행 + 보스 손맛에 집중하고, PvP는 곁들이는 선택 콘텐츠로 둡니다.

### 2-2. 로블록스 밖 레퍼런스 판매량

| 게임 | 수치 | 출처 |
|---|---|---|
| Elden Ring | 출하 + 디지털 판매 3,000만 장 이상 (2025년 4월 발표) | https://gameinformer.com/2025/04/28/elden-ring-celebrates-30-million-copies-shipped , https://www.gematsu.com/2025/04/elden-ring-shipments-and-digital-sales-top-30-million |
| Elden Ring (분석가 추정, 회사 발표 아님) | 3,640만 장, 매출 20억 달러 (Alinea Analytics, 2026-10-23 보도) | https://ixbt.games/en/news/2026/10/23/elden-ring-prodalas-tirazom-364-mln-kopii-i-prinesla-2-mlrd-podscitali-analitiki.amp.html |
| Elden Ring 확장팩 | 1,000만 장 돌파 | https://www.gamewatcher.com/news/elden-ring-records-best-ever-sales-for-bandai-namco-brand-ceo-nao-udagawa |
| Elden Ring 협동 외전(2025년 5월 말) | 첫날 200만, 4일 350만, 약 두 달 만에 500만 | https://www.rpgsite.net/news/17605-elden-ring-nightreign-3-5-million-copies-sales-numbers-launch , https://wnhub.io/news/finance/item-48357 |
| Dark Souls 3부작 | 3,971만 장 (2025년 3월 말, 보도) | https://www.kitguru.net/tech-news/mustafa-mahmoud/dark-souls-trilogy-celebrates-major-milestone-as-franchise-passes-40-million-copies-sold/ |
| Hollow Knight (가벼운 소울 계열) | 1,500만 장 (2025년 8월) | https://www.nintendolife.com/news/2025/08/hollow-knight-has-now-sold-almost-15-million-copies |
| Hollow Knight 후속작 | 출시 약 3개월에 700만 장 이상 + 게임 패스 이용자 수백만 | https://tweaktown.com/news/109417/hollow-knight-silksong-sells-7-million-copies-since-launch-with-millions-of-game-pass-players/index.html |
| Elden Ring 수상 | 2022 The Game Awards 올해의 게임 | https://videogameschronicle.com/news/elden-ring-wins-game-of-the-year-at-the-game-awards-2022 |

## 3. 레퍼런스 분석 (내부 조사용)

> ⚠️ **이 절은 내부 조사 문서에만 둡니다.** Dark Souls, Elden Ring, Hollow Knight의 이름, 로고, 캐릭터, 보스, 지명, 아이템·시스템 고유 명칭, 아트, 음악, UI는 우리 게임 어디에도 쓰지 않습니다. 가져오는 것은 **재미의 구조**뿐입니다.

### 3-1. 체크포인트·회복·부활 (화톳불 계열)

| 요소 | 레퍼런스에서는 | 재미 분석 | 출처 |
|---|---|---|---|
| 쉼터 = 체크포인트 | 화톳불은 쉬는 곳이자 체크포인트. 비평가들이 "따뜻함과 안전"의 원천으로 칭찬했고 다른 게임의 체크포인트에 영향을 줌 | **위험한 세계 속 유일한 안심 지점** → 발견했을 때 안도감이 큰 보상 | https://en.wikipedia.org/wiki/Bonfire_(Dark_Souls) |
| 회복과 부활 | 쉬면 회복 물약이 다시 참. 죽으면 마지막으로 쉰 화톳불로 돌아감. 새 화톳불은 쉬어야 부활 지점이 됨 | "어디까지 갔다가 돌아올까"의 판단 | https://darksouls.wiki.fextralife.com/Bonfire |
| 대가: 적 재등장 | 죽거나 쉬면 월드의 적이 다시 나타남. 레벨이 낮은 플레이어가 근처 적을 사냥해 성장할 수 있게 함 | 회복의 대가 + **막히면 반복 사냥으로 강해지는 안전판** | https://foxssake.itch.io/blue-flame/devlog/104571/reinventing-the-wheel-a-different-approach-to-dark-souls-death-mechanic-devlog-08 |
| 물약 수 | 처음 5회, 특정 화톳불은 10회. 공물로 늘릴 수 있음 | 제한된 회복 = 긴장감. 늘리는 것 = 성장 | https://Giantbomb.Com/estus-flask/3055-6186/ |
| **죽음 = 떨어뜨림** | 죽으면 그 자리에 모은 화폐가 남음. 다시 죽기 전에 만지면 회복, 먼저 죽으면 영원히 사라짐 | **"되찾으러 간다"는 가장 강한 긴장 루프.** 같은 길을 더 잘 가게 됨 | https://www.giantbomb.com/wd/3030-32697 |
| 안전 아이템 | 3편의 반지: 한 번 죽어도 화폐를 잃지 않고 반지가 깨짐 | 손실 완화 장치의 선례 | https://darksouls3.wiki.fextralife.com/ring+of+sacrifice |
| 보조 부활 지점 (Elden Ring) | 보스 근처 등에 있는 보조 부활 지점. 죽으면 여기 또는 마지막 쉼터 중 선택. 빠른 이동은 안 됨 | **보스 재도전까지 걷는 시간 단축** — 아이에게 특히 중요 | https://wccftech.com/elden-ring-sites-of-grace-and-stalkes-of-marika-explained/amp/ |
| 보조 부활 지점 평가 | "가장 덜 쓰였지만 최고의 혁신" — 전투 근처에 플레이어를 붙잡아 둠 | — | https://punishedbacklog.com/game-design-discussion-elden-rings-stake-of-marika/ |
| 쉼터 기능 (Elden Ring) | 쉼터는 화톳불과 거의 같음: 부활 지점, 레벨업, 주문 정리, 체력·자원·물약 전부 회복 | 허브 메뉴 하나로 성장·정비 | 같은 wccftech URL |
| Hollow Knight | 죽으면 화폐를 가진 "그림자"가 남음. 다시 죽으면 이전 그림자와 화폐가 사라짐. 마지막 벤치에서 부활하고, 그림자를 이길 때까지 자원 게이지 상한이 66%. 구역마다 벤치 2~3개, 일부는 돈을 내야 열림 | 귀여운 아트로도 같은 긴장 구조가 통함 | https://en.wikipedia.org/wiki/Hollow_Knight , https://www.trueachievements.com/game/Hollow-Knight/walkthrough/2 |

### 3-2. 서로 이어지는 성 맵

| 요소 | 레퍼런스에서는 | 재미 분석 | 출처 |
|---|---|---|---|
| 허브 중심 연결 | 중앙 허브가 여러 구역과 연결되고, 나중에 여는 지름길로 다른 구역에 빨리 감 | "아, 여기가 거기랑 이어지네!"의 발견 쾌감 | https://giantbomb.com/wiki/Locations/Firelink_Shrine |
| 되감기는 미로 | "여러 구역으로 갈라졌다가 지름길과 엘리베이터로 자기 자신에게 되감기는 복잡한 미로 같은 세계". 한쪽에서만 열리는 문으로 세계가 점점 열림 | **한쪽에서만 열리는 문** = 진행을 증명하는 영구 보상 | https://amara.org/subtitles/4zZSGmv4Qxsz/en/1/download/The%20World%20Design%20of%20Dark%20Souls%20%20Boss%20Keys.en.txt (Game Maker's Toolkit 영상 자막) |
| 빠른 이동이 늦게 열림 | 초반에 빠른 이동이 없어서 세계가 되감기도록 설계 | 걸어서 익힌 길 = 머릿속 지도 | https://www.thegamer.com/dark-souls-1-fromsoftwares-magnum-opus-of-interconnected-level-design/ |
| 머릿속 지도 | 빠른 이동이 열릴 즈음 플레이어는 이미 세계의 지도를 머릿속에 가짐 | — | https://www.gfinityesports.com/article/dark-souls-genius-world-design-has-everyone-reminiscing-in-the-same-way |
| 주 경로 + 샛길 | 구역마다 주 경로 하나에 "수많은 샛길, 비밀 구역, 지름길". 지도 없이도 잘 길을 잃지 않음 | 1인 팀에게 좋은 소식: **구역은 일자 + 샛길**이면 충분 | https://www.gamedeveloper.com/design/9-things-we-can-learn-about-game-design-from-dark-souls |
| 탈것 (Elden Ring) | 넓은 오픈 월드, 새 이동 방식, 말 탈것 | 넓은 맵은 1인 팀에 과함 → 채택 안 함 | https://www.playstation.com/en-hk/games/elden-ring/ |

### 3-3. 보스와 난이도

| 요소 | 내용 | 출처 |
|---|---|---|
| 개발자 철학 | 디렉터: "가능한 한 많은 플레이어가 어려움을 이겨 내는 데서 오는 기쁨을 경험하길 바란다", "나는 실력이 좋지 않다. 많이 죽는다" (2022년 인터뷰 재인용) | https://www.nme.com/news/elden-ring-creator-hidetaka-miyazaki-wants-to-make-dying-in-games-enjoyable-3170114 |
| | 난이도는 "우리의 정체성", 어려움이 경험에 의미를 줌 | https://gamingbolt.com/difficulty-in-our-games-is-a-part-of-our-identity-says-elden-ring-director-hidetaka-miyazaki |
| | 난이도를 낮추면 극복의 기쁨이 사라지고 "게임 자체가 망가진다" | https://videogamer.com/news/miyazaki-says-making-elden-ring-more-accessible-and-easier-would-break-the-game |
| | 일부러 난이도를 낮추지는 않았지만, 멀티플레이 도움을 받기까지의 "절차"를 줄였다 | https://mp1st.com/news/elden-ring-easy-mode-and-difficulty-addressed-by-miyazaki |
| | 접근성 기능을 넣는 데 반대하지 않는다(보도) | https://hitmarker.net/news/making-elden-ring-easier-would-break-the-game-itself-says-miyazaki-902913 |
| 난이도 조절 밸브 | 소환 정령: 특정 장소(주로 보스 방) 근처에서만 부를 수 있고 자원을 씀 | https://shacknews.com/article/129026/how-to-summon-spirit-ashes-elden-ring |
| 논쟁 | 플레이어를 복사하는 정령이 "쉬운 모드"라 보상감을 없앤다는 비판 / "완전히 선택 사항"이라는 반론 | https://trending.knowyourmeme.com/editorials/guides/whats-the-matter-with-mimic-tear-the-controversial-tool-for-elden-ring-players-explained , https://www.dexerto.com/elden-ring/asmongold-elden-ring-isnt-easier-dark-souls-1787527/ |
| 난이도 옵션 | 다른 시리즈보다 쉽지만 난이도 옵션은 없다고 출시 전 발표 | https://www.purexbox.com/news/2021/06/elden_ring_will_be_easier_than_other_souls_games_but_has_no_difficulty_options |
| 난이도 반발 | 확장팩 스팀 평가가 난이도 불만으로 "복합적"까지 떨어짐 | https://80.lv/articles/elden-ring-s-dlc-reviews-drop-due-to-difficulty/ |

### 3-4. 멀티플레이 — 협동·침입·결투

| 요소 | 레퍼런스에서는 | 출처 |
|---|---|---|
| 협동 소환 | 흰 표식으로 다른 플레이어를 불러 구역·보스를 함께 공략. 붉은 표식은 기습이 아니라 **서로 합의한 결투** | https://www.gamepressure.com/ds2/multiplayer/z063af |
| 침입 조건 (Elden Ring) | 혼자 하는 플레이어는 특정 아이템을 쓰지 않으면 침입당하지 않음. 협동을 하면 침입에 열림 | https://inverse.com/gaming/elden-ring-co-op-details-multiplayer-coop |
| 설계 의도 | 혼자 하는 플레이어는 침입을 **스스로 선택(옵트인)**만 하게 해서 초보 괴롭힘을 줄이려 함. 저레벨 고수가 신규를 한 번에 쓰러뜨리는 괴롭힘 언급 | https://inverse.com/gaming/elden-ring-twinking-meaning |
| 퍼블리셔 설명 | 침입 허용 아이템을 쓰면 협동 없이도 침입을 받으며 최대 3명까지 | https://en.bandainamcoent.eu/elden-ring/news/elden-ring-introduction-the-multiplayer-system |
| 방어 장치 | 침입당하면 자동으로 사냥꾼을 부르는 반지, 결투 표식 아이템 | https://eldenring.wiki.fextralife.com/PVP |
| 결투장 | 2022-12-07 무료 업데이트 1.08: 1대1 결투, 팀전, 최대 6인 난투 | https://shacknews.com/article/133376/elden-ring-version-108-patch-notes |
| 괴롭힘 불만 | "괴롭히는 침입자, 괴롭히는 호스트, 괴롭히는 협력자가 다 있다", 3대1 집단 공격 + 이모트 조롱 (개인 글) | https://steamcommunity.com/app/1245620/discussions/0/3801650943416236667 |

### 3-5. 재미 요소 정리 (4축)

| 축 | 레퍼런스의 핵심 | 아이용으로 바꾸면 |
|---|---|---|
| 핵심 루프 | 쉼터 → 탐험·전투 → 화폐 획득 → 죽음/귀환 → 성장 → 더 깊이 | 등불 → 구역 탐험 → 불씨 → 쓰러짐/귀환 → 강해지기 → 다음 등불 |
| 보상 | 새 쉼터 발견, 지름길, 보스 처치, 장비 | 같음 + 보스 처치 배지, 무기 선택 |
| 긴장감 | 떨어뜨린 화폐 되찾기, 제한된 회복, 침입 | 되찾기는 유지하되 **영구 손실은 없음**, 침입은 동의한 경우만 |
| 성장 | 레벨업, 장비 강화, **플레이어 실력** | 같음. 실력 성장이 핵심이므로 패턴을 읽을 수 있게 신호를 크게 |

## 4. 오리지널 컨셉 — "등불 성채" (가칭)

### 4-1. 세계관
- 오래전 별빛이 꺼진 뒤 깊은 잠에 빠진 **성채 도시**. 성 안 곳곳의 **등불**만 아직 희미하게 남아 있습니다.
- 플레이어는 성문 마을 우물가에서 깨어난 **"등불지기"**입니다. 등불을 하나씩 다시 켜면 그 구역의 잠이 풀리고, 꺼진 등불을 지키는 **녹슨 문지기, 태엽 파수꾼** 같은 수호자(중간 보스)가 깨어납니다.
- 쓰러뜨린 적은 피 대신 **불씨(빛 조각)**로 흩어집니다(성숙도 "약함" 유지). 쓰러진 플레이어는 "잠들었다가" 마지막 등불에서 깨어납니다.
- 모든 이름(등불, 불씨, 성채 구역, 수호자)은 자체 창작입니다. 화톳불·영혼 등 레퍼런스 고유 용어와 겹치지 않게 했습니다.

### 4-2. 핵심 루프

```
등불(회복·저장) → 구역 탐험 → 적·중간 보스 → 불씨 획득 → 등불에서 강해지기
      ↑                                ↓ 쓰러짐
 새 등불·지름길 발견 ← 다시 도전 ← 마지막 등불에서 깨어남 + "불씨 그림자" 회수
```

- **짧은 루프 (3~5분, 예시 데이터):** 등불 → 다음 등불까지 한 구간 돌파
- **중간 루프 (한 세션):** 구역 하나 + 중간 보스 하나 + 지름길 하나
- **긴 루프 (주간):** **왕좌 탑 주간 보스 교체**(SL-03), 새 구역 업데이트, 무기 수집, 결투 랭크(선택)

### 4-3. 핵심 시스템

| 시스템 | 설계 | 레퍼런스와의 차이 |
|---|---|---|
| 등불 | 앉으면 체력·물약 전부 회복, 부활 지점 저장, 일반 적 재등장(보스 제외), 강해지기 메뉴, 등불 간 이동 (SL-01) | 등불 간 이동은 **처음부터** 허용(아이들 이동 피로 감소) |
| 보스 앞 "작은 등불" | 보스 방 바로 앞에 부활 전용 작은 등불 | Elden Ring 보조 부활 지점을 기본값으로 |
| 불씨와 그림자 | 쓰러지면 들고 있던 불씨가 "불씨 그림자"로 남음. 만지면 회수. **다시 쓰러져도 사라지지 않고 하나로 합쳐짐**, 24시간(예시 데이터) 뒤에는 자동으로 맡긴 불씨로 돌아옴 | 영구 손실 없음. 긴장감은 "빨리 되찾으면 바로 쓸 수 있다"로 |
| 맡긴 불씨 | 등불에서 불씨를 "맡기면" 쓰러져도 안 잃음 | 은행 = 위험 관리 학습 |
| 중간 보스 | 구역마다 1~2명. 패턴 2~4개, **공격 전 큰 빛 신호**. 3번 지면 도우미 정령(NPC) 추천 (SL-02) | 도우미는 친구 협동 또는 NPC. 보스 체력 기록 표시로 "점점 나아지는 중"을 보여 줌 |
| 이어진 성 | 6구역 MVP: 성문 마을(허브·안전지대) → 무너진 성벽 → 망루 → 시계탑 → 지하 수로 → 왕좌 탑. **안쪽에서만 열리는 지름길** (SL-03) | 구역은 일자 + 샛길 구조로 제작량 통제 |
| 무기 | 첫 보스 처치 후 검·창·지팡이 중 선택. 이후 보스 보상으로 해금 | 수치 강화는 상한을 둬서 실력 > 숫자 |
| 협동 | 등불에서 "도움 요청 표식" → 친구나 다른 플레이어가 들어와 함께 보스전 | 협동해도 **침입에 열리지 않음**(레퍼런스와 반대) |

### 4-4. 첫 5분 (SL-05 스토리보드, 시각은 예시 데이터)

| 시각 | 무엇을 하나 | 설계 의도 |
|---|---|---|
| 0:00 | 성문 마을 우물가에서 깨어남. "등불을 켜 보세요" 한 줄 | 첫 행동 = 저장 개념 |
| 0:30 | 허수아비 병사 2명. 공격·구르기 버튼만 강조, 공격 전 빛 신호 학습 | 60초 안에 핵심 손맛 |
| 1:30 | 큰 개 기습으로 **설계된 첫 패배** → 등불에서 깨어남 | 죽음이 벌이 아니라 규칙임을 일찍 체험 |
| 2:15 | 불씨 그림자 회수 | "다시 하면 된다" |
| 2:45 | 성벽 안쪽 문을 열자 마을로 이어짐 | 이어진 맵의 "아하!"를 3분 안에 |
| 3:15 | 중간 보스 "녹슨 문지기"(패턴 2개) | 보스 손맛 |
| 4:15 | 승리 → 무기 선택 + 망루 등불 해금 | 보상과 선택 |
| 4:45 | 시계탑 톱니 소리가 지도에 표시, 마을 광장 결투장은 보이기만(레벨 5부터) | 다음 목표 + PvP 예고 |

측정할 것: 첫 등불까지 시간, **첫 패배 직후 이탈률**(가장 중요), 중간 보스 처치율과 시도 횟수 분포, 5분 안 이탈 단계.

## 5. 초등학생 플랫폼에 맞춘 난이도·PvP 조절

### 5-1. 근거
- 콘텐츠 성숙도: 최소 = 가끔의 약한 폭력·비현실적 피 약간, 약함 = 반복되는 약한 폭력·비현실적 피 많음, 보통 = 보통 폭력·사실적 피 약간, 제한 = 강한 폭력·사실적 피 많음. https://create.roblox.com/docs/production/promotion/content-maturity
- 폭력 강도: 약함 = 암시적·비현실적 폭력(체력 0이면 몸이 사라짐), 보통 = 잔혹하지 않지만 사실적인 폭력·죽음, 제한 = 신체 절단 등 잔혹한 묘사. 같은 URL.
- **게임 안에서 도달할 수 있는 가장 강한 내용 기준으로 설문을 작성**해야 합니다(약함 게임에 보통 수준이 하나라도 있으면 보통으로 신고). 같은 URL.
- 최소·약함은 로블록스 키즈(5~8세)와 셀렉트(9~15세)에 노출, 보통은 셀렉트와 일반(16세 이상), 제한은 18세 이상 연령 확인 사용자만. 같은 URL.
- 키즈·셀렉트 계정은 2026-04-13 발표, 2026년 6월 초 도입. 키즈 계정은 선별 절차를 통과한 최소·약함 게임만 볼 수 있고 소통은 기본 꺼짐. https://www.businesswire.com/news/home/20260413497398/en/Roblox-Introduces-New-Age-Based-Accounts-and-Expanded-Parental-Controls-for-Users-Under-16
- 채팅 연령 확인: 2026-01-07 미국부터, 이어서 전 세계. 연령대 6개, 9세 미만은 보호자 동의 없이 채팅 꺼짐. https://www.nasdaq.com/press-release/roblox-requires-users-worldwide-age-check-access-chat-2026-01-07
- **13세 미만 PvP를 따로 다루는 로블록스 규정은 찾지 못했습니다.** PvP 전투는 위 폭력 설문으로 판단되는 것으로 보입니다.
- 로블록스 안 선례: Blox Fruits 안전지대는 PvP 불가(둘 다 전투 중이면 예외), "친선 PvP"는 결투 패드에서 동의해 하는 결투로 현상금 증감이 없음. https://blox-fruits.fandom.com/wiki/Safe_Zone , https://blox-fruits.fandom.com/wiki/Friendly_PvP
- 반대 선례: Deepwoken은 전투 중 메뉴 로그아웃 불가, 전투 표시 중 종료하면 대개 캐릭터가 죽음. https://deepwoken.fandom.com/wiki/Death

### 5-2. 우리 규칙 (제안, 수치는 예시 데이터)

| 장치 | 규칙 | 이유 |
|---|---|---|
| **목표 성숙도** | **"약함(Mild)"**: 판타지 무기, 적은 불씨로 흩어짐, 피 없음, 플레이어는 "잠듦" 연출. 공포 연출은 약하게 | 키즈·셀렉트 노출 유지. 한 장면이라도 보통 수준이면 전체가 보통이 되므로 보스 디자인도 점검 |
| **안전지대** | 성문 마을 전체와 모든 등불 주변은 PvP·침입 불가 (예외 없음) | 쉬는 곳은 완전히 안전해야 함 |
| **PvP 기본값 꺼짐** | 결투·침입 모두 기본 꺼짐. 레벨 5(예시 데이터)부터 등불 메뉴에서 켤 수 있음 (SL-04) | Elden Ring의 "혼자는 옵트인"을 더 강하게 |
| **결투** | 마을 광장 결투장에서만. 신청 → 수락 필요, 승패만 기록, 아이템·불씨 손실 없음 | Blox Fruits 친선 PvP, Elden Ring 결투장 |
| **침입** | "도전의 등"을 켠 플레이어끼리만 매칭. 침입당해 져도 불씨 손실 없음, 이기면 보너스. 등불에 앉거나 보스 방에 들어가면 침입 종료 | 협동 중이라고 자동으로 침입에 열리지 않음 |
| **괴롭힘 방지** | 레벨 차 매칭 제한, 같은 상대 연속 매칭 금지, 침입자 1명까지(레퍼런스 최대 3명 → 1명), 이모트는 긍정 이모트만, 신고·차단 상시 | 레퍼런스의 집단 공격·조롱 불만 |
| **13세 미만 PvP** | 연령대 정보에 따라 결투·침입 메뉴를 숨길지 **결정 필요(README 질문)** | 규정은 없지만 보호자 신뢰 |
| **손실 한도** | 영구 손실 0. 불씨 그림자는 합쳐지고 24시간 뒤 자동 회수(예시 데이터) | 레퍼런스의 "두 번 죽으면 영구 손실"은 아이에게 과함 |
| **전투 중 종료** | 처벌 없음(Deepwoken과 반대). 대신 PvP 중 나가면 상대 승리 처리 | 아이는 보호자가 부르면 바로 나가야 함 |
| **난이도 밸브** | ① 도우미 정령(NPC) ② 친구 협동 ③ 근처 적 반복 사냥으로 강해지기 ④ 보스 앞 작은 등불 ⑤ 보스 공격 전 빛 신호 크게 | Elden Ring의 소환 + 개발자가 "도움 받기 절차를 줄였다"는 방향. **난이도 자체는 유지, 도움을 쉽게** |
| **실패 피로** | 같은 보스 5회 패배(예시 데이터)면 연습 모드(보스 공격력 절반, 보상 없음) 제안 | 첫 패배 후 이탈 방지 |

## 6. 수익화

### 6-1. 수단

| 수단 | 안 | 원칙 / 근거 |
|---|---|---|
| 게임 패스 (영구) | 외형 세트(갑옷 색, 망토, 등불 불꽃 색), 추가 캐릭터 슬롯, 개인 결투장 서버 꾸미기, 감정 표현 묶음 | https://create.roblox.com/docs/production/monetization/passes.md |
| 개발자 상품 (소모) | 꾸미기 재화 묶음, 등불 장식 | https://create.roblox.com/docs/production/monetization/developer-products.md |
| 비공개 서버 | 친구끼리 협동·결투 연습용 비공개 서버(가격은 미정) | PvP를 원하지 않는 보호자에게도 매력 |
| 수수료 | 제작자 몫 70% | https://create.roblox.com/docs/monetize-experiences |
| **Creator Rewards** (2025-07-24부터 Premium Payouts 대체) | ① 일일 참여: 활성 지출자(최근 60일 9.99달러 이상)가 그날 첫 게임 3개 안에서 10분 이상 → 1인당 하루 5로벅스. → **"오늘의 수호자"(매일 바뀌는 보스 변형)**로 아침에 켤 이유. ② 사용자 확장: 링크·검색으로 들어온 신규·복귀 사용자 첫 두 달 구매액 중 처음 100달러의 35%. → **"보스 같이 잡아 줘" 초대 링크** | https://create.roblox.com/docs/production/monetization/engagement-based-payouts , https://create.roblox.com/docs/creator-rewards , https://devforum.roblox.com/t/introducing-creator-rewards-earn-more-by-growing-the-community/3777628 |
| DevEx | 1로벅스당 0.0038달러(2025-09-05부터) | https://create.roblox.com/docs/production/monetization/developer-exchange |

### 6-2. 페이투윈 피하기

| 하지 않는 것 | 이유 |
|---|---|
| 무기 성능, 능력치, 물약 수를 로벅스로 판매 | 실력 성장이 핵심인 장르에서 돈으로 이기면 보스 처치의 의미가 사라짐. PvP 승패도 돈으로 정해짐 |
| 불씨(성장 화폐) 판매 | 간접 능력치 판매 |
| 부활·되찾기 아이템 판매 ("죽어도 안 잃는 반지"류) | 손실 완화를 돈으로 팔면 손실을 일부러 아프게 만들고 싶은 유혹이 생김 |
| 유료 랜덤(무기 뽑기, 종족·특성 다시 뽑기) | 비교작은 종족 다시 뽑기를 150로벅스에 판매(https://www.gfinityesports.com/article/is-deepwoken-free-2023-guides-codes-and-more). 유료 랜덤은 확률 % 공개 의무(https://create.roblox.com/docs/production/monetization/paid-random-items). 초등 타깃이므로 넣지 않음 |
| 유료 입장 | 비교작은 400로벅스 유료 입장. 우리는 무료 입장으로 추천·리텐션 확보 |

원칙: **"보스를 이긴 아이가 '내가 잘해서 이겼다'고 말할 수 있어야 한다."** 판매는 외형, 슬롯, 비공개 서버, 꾸미기에 한정합니다.

## 7. 개발 난이도와 MVP (1인 + AI 팀 기준)

### 7-1. 기술 난이도 (분석)

| 요소 | 난이도 | 이유 |
|---|---|---|
| **근접 전투 손맛** (타격감, 구르기 무적 시간, 히트박스) | **상** | 이 장르의 생명. 로블록스 네트워크 지연에서 판정이 공정하게 느껴지게 하기 어려움. 애니메이션 품질 필요 |
| 보스 AI (패턴, 신호, 페이즈) | 중상 | 보스마다 손으로 만들어야 함. 보스당 1~2주(예시 데이터) |
| 등불·부활·적 재등장 | 하~중 | 상태 저장 + 구역 리셋 |
| 이어진 성 맵 | 중 | 레벨 디자인 + 한쪽 문 상태 저장. 스트리밍(대형 맵 로딩) 최적화 |
| 불씨 그림자·저장 | 하 | DataStore |
| 협동 | 중 | 보스 체력 스케일링, 동기화 |
| **PvP 침입·결투** | 상 | 지연 보정, 해킹(속도·무적) 방지, 매칭, 괴롭힘 방지 규칙 |
| 아트·애니메이션 | 상 | 무기 3종 × 공격·구르기·막기 애니메이션, 보스 모델 |

### 7-2. MVP 범위 (제안)

| 단계 | 포함 | 제외 | 기간(예시 데이터) |
|---|---|---|---|
| 7일 장난감 프로토타입 | 회색 박스 방 1개, 공격·구르기·막기, 보스 1명(패턴 2개), 등불 1개 | 맵 연결, 저장 | 1~2주 |
| MVP (비공개 테스트) | 구역 3개(성문 마을·무너진 성벽·망루) + 지름길 1개, 등불 3개, 중간 보스 2명, 무기 2종, 불씨 그림자, 저장, 도우미 정령 | PvP, 주간 보스 | 6~8주 |
| 공개 베타 | 구역 6개, 중간 보스 4명 + 왕좌 탑 보스, 친구 협동, 외형 게임 패스 | 침입 | +4주 |
| PvP 확장 | 마을 광장 결투(동의제) → 리텐션 확인 후 도전의 등 침입 | — | +3~4주 |

**핵심 판단:** 앞선 컨셉들(흡입 탐험, 블록 퍼즐, 우주 채굴)보다 **전투 손맛과 보스 제작이 훨씬 무겁습니다.** 7일 프로토타입의 질문은 하나입니다: "로블록스에서 우리 손으로 '한 번 더!'가 나오는 보스 1명을 만들 수 있는가?" 여기서 막히면 접는 것이 맞습니다. 결투는 침입보다 쉽고 안전하므로 PvP는 **결투 먼저, 침입은 나중**을 제안합니다.

## 8. 위험 요소

| 위험 | 설명 | 대응 |
|---|---|---|
| 초등학생에게 너무 어려움 | 장르 정체성이 어려움(개발자 발언). 첫 패배 후 이탈 | 난이도 밸브 5종, 연습 모드, 설계된 첫 패배 + 손실 없음 |
| 너무 쉬워서 장르 매력 상실 | "쉬운 모드" 논쟁처럼 보상감이 사라짐 | 보스 자체는 그대로, 도움은 선택. 도움 없이 이기면 별도 배지 |
| 성숙도 상승 | 보스 하나의 공포·폭력 연출만으로 "보통" | 디자인 체크리스트, 피 대신 불씨, 어두운 연출은 약하게 |
| 전투 품질 | 1인 팀이 타격감과 애니메이션을 못 맞출 위험 | 7일 프로토타입에서 접는 기준 명확히. 로블록스 기본 애니메이션 + AI 보조로 시작 |
| 제작량 | 보스·구역은 손으로 만들어야 함. 주간 보스 교체가 과부하 | 주간 보스는 **기존 보스 변형**(패턴 순서·속도·장소)으로 |
| PvP 괴롭힘 | 레퍼런스에서도 불만 | 동의제, 1명 제한, 레벨 차 매칭, 긍정 이모트만 |
| 경쟁작 | Deepwoken 등 하드코어 팬층이 이미 있음 | 타깃이 다름(초등). 썸네일·톤을 밝게 |
| IP 유사성 | 이 장르는 레퍼런스의 시각 언어(화톳불, 어두운 기사)가 매우 강함 | 등불·불씨·등불지기 등 자체 용어, 밝은 동화풍 성채, 화톳불 모양(칼 꽂힌 모닥불) 금지, 레퍼런스 사운드·UI 배치 모방 금지 |

## 9. 데모 디자인

### 9-1. 와이어프레임 (demo/ 폴더)

| 파일 | 화면 |
|---|---|
| [sl-01-lantern-rest.svg](./demo/sl-01-lantern-rest.svg) | 등불 휴식 메뉴 — 회복·부활 지점·강해지기·등불 이동·결투 깃발 |
| [sl-02-combat-hud.svg](./demo/sl-02-combat-hud.svg) | 전투 HUD — 중간 보스전, 공격 전 신호, 도우미 |
| [sl-03-castle-map.svg](./demo/sl-03-castle-map.svg) | 이어진 성 지도 — 6구역, 등불, 지름길 |
| [sl-04-pvp-consent.svg](./demo/sl-04-pvp-consent.svg) | 결투·침입 동의 화면 — 기본 꺼짐, 결투 신청, 침입 알림 |
| [sl-05-first5min.svg](./demo/sl-05-first5min.svg) | 첫 5분 스토리보드 |

### 9-2. UI 구성

| 영역 | 요소 |
|---|---|
| 좌상단 | 체력(빨강), 기력(초록), 회복 물약 수 |
| 상단 우측 | 동료·도우미 상태, 보스 체력 기록 |
| 하단 중앙 | 보스 이름 + 체력 막대(보스전에서만) |
| 화면 중앙 | 보스 공격 예고 신호(큰 빛 + 짧은 글) |
| 좌하단 | 이동 조이스틱 (모바일) |
| 우하단 | 공격(가장 큼), 구르기, 막기, 물약, 대상 고정 |
| 등불 메뉴 | 강해지기, 등불 이동, 물약 정리, 도움 요청 표식, 결투 깃발 |
| PvP | 결투 신청 수락/거절(10초 자동 거절), 침입 알림 + 도우미 부르기 + 신고·차단 |
| 결제 | 일반 버튼과 다른 색, 구매 확인 2단계. 전투 HUD와 보스 방에는 결제 버튼 없음. 패배 화면에 구매 유도 금지 |
