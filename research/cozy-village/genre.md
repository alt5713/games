# 힐링 마을 생활 게임 장르 조사

StarRoad 게임개발센터 · 조사·기획 작업 5 · 작성일 2026-10-31

> 범위: 웹(브라우저)용 느긋한 마을 생활 게임. 실시간 시계로 돌아가는 "매일 조금씩" 장르.
> 원칙: 숫자는 출처가 있는 것만 적었다. 출처가 2차 보도(언론 기사)이면 그렇게 표시했다.
> 참고: 이 세션의 네트워크 설정 때문에 `nintendo.co.jp`, `en.wikipedia.org` 원문은 직접 열지 못했다. 이 두 곳을 근거로 한 숫자는 검색 결과 요약과 언론 보도로 확인했으며, 원문은 링크로만 달아 두었다.

---

## 1. 이 장르의 재미 요소

### 1-1. 매일 돌아오는 이유: 실시간 시계

- **실시간 시계가 장르의 뼈대다.** 이 장르의 원조 격 시리즈는 게임 안의 시간이 현실 시계와 같이 흐르고, 계절과 이벤트도 현실 날짜를 따른다. 원래 N64 확장기기의 시계 기능을 쓰려던 기획이었고, N64용으로 낼 때는 카트리지 안에 시계를 넣었다고 알려져 있다. (2차 출처: [Wikipedia – Animal Crossing](https://en.wikipedia.org/wiki/Animal_Crossing))
- **"불편함"이 오히려 재미가 된다.** 개발자 에구치 가쓰야는 GDC 2006 강연에서, 실시간 시계와 계절 때문에 이벤트·아이템을 만나기 어렵다는 점이 이 시리즈를 끌어당기는 힘이라고 설명했다. 동시에 너무 답답하지 않도록 시간과 상관없이 바로 보상이 오는 활동도 함께 넣었다고 했다. (2차 출처: 위 Wikipedia 문서의 GDC 강연 요약)
- **현실과 맞물린 일체감.** 닌텐도 사장 인터뷰(Iwata Asks)에서는 현실 세계와 같은 속도로 시간이 흐를 때 생기는 "일체감"을 이 시리즈의 매력으로 다룬다. ([Iwata Asks – Animal Crossing: New Leaf](https://iwataasks.nintendo.com/interviews/3ds/animalcrossing-newleaf/0/1))
- **시간 조작 문제.** 기기 시계를 바꿔 하루를 건너뛰는 "타임 트래블"은 플레이어 사이에서 오래된 논쟁거리다. ([Game Informer – The Ethics Of Time Travel In Animal Crossing](https://gameinformer.com/video-feature/2020/04/01/the-ethics-of-time-travel-in-animal-crossing)) → 웹에서도 `Date.now()`는 기기 시계를 그대로 믿기 때문에 같은 문제가 생긴다(3장 참고).
- **하루 분량을 정해 두는 설계.** Cozy Grove는 실제 시간과 맞춰 매일 30~60분 분량의 새 퀘스트를 주고, 그 뒤에는 낚시·제작·꾸미기를 마음껏 하게 한다. ([Nintendo – Cozy Grove 상품 페이지](https://www.nintendo.com/games/detail/cozy-grove-switch)) 또 "오늘은 여기까지, 내일 다시 와"라고 플레이어에게 그만하라고 말하는 점이 오히려 좋은 평가를 받았다. ([VICE – Cozy Grove Is OK Telling Players to Log Off](https://broadly.vice.com/en/article/bvx9vw/cozy-grove-is-ok-telling-players-to-log-off-its-delightful))

### 1-2. 수집

- 계절·시간대마다 나오는 것이 달라서 "지금만 만날 수 있는 것"이 생긴다(위 GDC 요약).
- Neko Atsume는 마당에 놓은 물건에 따라 고양이가 찾아오는 단순한 수집 구조로 2018년 기준 전 세계 1,900만 다운로드를 넘었다. ([Anime News Network, 2018-04-18](https://cdn.animenewsnetwork.com/news/2018-04-18/neko-atsume-vr-ps4-game-launches-in-japan-on-may-31/.130543)) 시리즈 전체로는 3,300만 다운로드 이상이라고 앱스토어 소개에 적혀 있다. ([App Store – Neko Atsume 2](https://apps.apple.com/app/id6499131935))
  → **시사점:** 조작이 거의 없어도 "다음에 들어오면 누가 와 있을까"만으로 매일 돌아오게 만들 수 있다. 하루 5~10분 웹게임에 잘 맞는다.

### 1-3. 꾸미기

- 꾸미기는 이 장르의 가장 큰 결제 동기다. 모바일 스핀오프인 Pocket Camp는 2021년 11월까지 앱스토어·구글플레이에서 누적 2억 5천만 달러 이상을 벌었고, 그중 일본이 1억 7,200만 달러(67.3%)였다. ([Sensor Tower](https://sensortower.com/blog/animal-crossing-pocket-camp-250-million-revenue))
- Pocket Camp 온라인 서비스는 2024년 11월 28일에 끝났고 ([Nintendo Support](https://en-americas-support.nintendo.com/app/answers/detail/a_id/66115)), 인앱 결제 없는 유료 오프라인판 "Pocket Camp Complete"로 바뀌었다. ([Nintendo Life](https://www.nintendolife.com/news/2024/12/animal-crossing-pocket-camp-complete-is-available-now-on-mobile))
  → **시사점:** 서버를 계속 운영하는 데 드는 비용이 부담되면, 서버 없이 돌아가는 오프라인형으로 바꾸는 선택지도 있다. StarRoad처럼 작은 팀은 처음부터 "서버 없음"으로 시작하는 편이 안전하다.

### 1-4. 주민 관계

- 주민과 대화하고, 선물하고, 부탁을 들어주면서 관계가 깊어지는 구조가 장르의 정서적 중심이다. Stardew Valley도 같은 축(농사 + 마을 주민 관계)으로 2024년 12월까지 4,100만 장 이상 팔렸다(PC 2,600만, 스위치 790만). ([PocketGamer.biz](https://www.pocketgamer.biz/stardew-valley-sells-over-41-million-copies), [Game Developer](https://gamedeveloper.com/business/stardew-valley-sales-grew-to-over-41-million-by-2024-s-end))

### 1-5. 계절 이벤트

- 현실 날짜를 따르는 계절·기념일 이벤트는 "그날 들어올 이유"를 만든다. 원조 시리즈와 Cozy Grove 모두 실제 날짜와 시간에 맞춰 돌아간다(1-1의 출처 참고).
- 웹에서는 서버 없이도 **날짜표(JSON)를 게임 파일에 미리 넣어 두는 방식**으로 계절 이벤트를 구현할 수 있다(3장).

---

## 2. 비슷한 인기작과 지표 (출처 있는 숫자만)

| 플랫폼 | 작품 | 지표 | 출처 |
|---|---|---|---|
| 콘솔 | Animal Crossing: New Horizons (닌텐도) | 누적 5,029만 장 (2026년 6월 말 기준, 2026-08 실적 발표 보도) | [Shacknews](https://www.shacknews.com/article/150276/animal-crossing-new-horizons-50-million-units-sold), 원 자료 [Nintendo IR](https://www.nintendo.co.jp/ir/en/finance/software/index.html) |
| 콘솔 | 같은 작품 | 출시 후 11일 동안 1,177만 장 | [Niche Gamer](https://nichegamer.com/2020/05/07/animal-crossing-new-horizons-sold-11-77-million-units-in-first-11-days-13-4-million-in-first-six-weeks/) |
| PC·콘솔·모바일 | Stardew Valley | 4,100만 장 이상 (2024년 12월) | [PocketGamer.biz](https://www.pocketgamer.biz/stardew-valley-sells-over-41-million-copies) |
| 모바일 | Animal Crossing: Pocket Camp | 누적 매출 2억 5천만 달러 이상 (2021년 11월) | [Sensor Tower](https://sensortower.com/blog/animal-crossing-pocket-camp-250-million-revenue) |
| 모바일 | Neko Atsume | 1,900만 다운로드 이상 (2018년) | [Anime News Network](https://cdn.animenewsnetwork.com/news/2018-04-18/neko-atsume-vr-ps4-game-launches-in-japan-on-may-31/.130543) |
| 모바일·콘솔 | Cozy Grove (Spry Fox) | 2021-03-19 Apple Arcade 출시, 하루 30~60분 분량의 새 퀘스트 | [Gematsu](https://gematsu.com/2021/03/cozy-grove-now-available-for-apple-arcade-launches-april-8-for-ps4-xbox-one-switch-and-pc), [Nintendo](https://www.nintendo.com/games/detail/cozy-grove-switch) |
| 로블록스 | Grow a Garden | 동시 접속 2,160만 명, 그때까지 포트나이트 최고 기록 1,520만 명을 넘음 (2025년 6월, 로블록스 발표 인용 보도) | [Free Malaysia Today (AFP)](https://fmtv5.freemalaysiatoday.com/category/leisure/2025/06/27/robloxs-grow-a-garden-explodes-online-video-game-numbers) |
| 로블록스 | Grow a Garden | 최고 동시 접속 2,230만 명 (2025-08-23), 2025년 9월에 다른 게임에 1위를 내줌 | [Wikipedia](https://en.wikipedia.org/wiki/Grow_a_Garden) (2차 요약) |
| 로블록스 | Adopt Me! (펫 키우기·집 꾸미기) | 로블록스 최초로 누적 방문 200억 회 | [PCGamesN](https://www.pcgamesn.com/adopt-me-robloxs-most-popular-game-has-been-played-20-billion-times) |
| 로블록스 | Adopt Me! | 최고 동시 접속 192만 명 | [Wikipedia](https://en.wikipedia.org/wiki/Adopt_Me!) (2차 요약) |
| 웹 포털 | Poki (브라우저 게임 포털) | 매달 1억 명 이상의 플레이어 | [Poki 블로그, 2025-12](https://poki.com/blog/poki-wins-dutch-game-awards-2025) |

**읽는 법**
- Grow a Garden은 "심어 두고 → 시간이 지나 자라면 → 다시 와서 거둔다"는 실시간 성장 구조다. 10대 개발자가 만든 게임이 이렇게까지 커졌다는 점이 보도되었다. ([ClickOnDetroit / AP](https://www.clickondetroit.com/business/2025/07/30/millions-are-flocking-to-grow-virtual-gardens-in-viral-roblox-game-created-by-teenager/)) → 이 장르의 "기다렸다가 돌아오기"는 아이들·청소년에게도 통한다.
- 웹 포털(Poki)은 설치나 가입 없이 바로 실행되는 게임을 모아 둔 곳이다(같은 Poki 출처). 대표님의 game.alt5713.com 모음 페이지와 같은 구조이고, 나중에 포털에 따로 내보내는 판로도 생각해 볼 수 있다.
- 웹에서만 도는 "마을 생활 게임" 하나의 지표(DAU 등)는 믿을 만한 공개 자료를 찾지 못했다. 그래서 표에 넣지 않았다.

---

## 3. 브라우저에서 되는 범위

### 3-1. 저장 (localStorage)

| 항목 | 내용 | 출처 |
|---|---|---|
| 용량 | localStorage는 출처(origin)마다 대략 5MiB, sessionStorage도 5MiB | [Patrick Brosset, 2023](https://patrickbrosset.com/articles/2023-01-17-web-storage/) (이후 MDN 문서 작성자) |
| 할당량 단위 | 할당량과 삭제 기준은 페이지가 아니라 **출처 전체**에 적용됨 | [MDN – Storage quotas and eviction criteria](https://developer.mozilla.org/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria) |
| 삭제 위험 | 기기 저장 공간이 부족하면 브라우저가 출처 데이터를 지울 수 있음 | 같은 MDN 문서 |
| 삭제 방지 요청 | `navigator.storage.persist()`로 데이터를 지우지 말아 달라고 요청할 수 있음 | [MDN – StorageManager.persist()](https://developer.mozilla.org/docs/Web/API/StorageManager/persist) |
| Safari 7일 제한 | Safari(ITP)는 사이트를 7일 동안 쓰지 않으면 스크립트로 쓴 저장소(localStorage 등)를 지움. 홈 화면에 추가한 웹앱은 예외 | [WebKit 블로그 – Full Third-Party Cookie Blocking and More](https://webkit.org/blog/10218/full-third-party-cookie-blocking-and-more/) |

**중요한 결론**
1. **같은 출처를 같이 쓰는 문제.** game.alt5713.com 아래의 모든 게임(`/tiny-dash/`, `/cozy-xxx/`)은 같은 출처라서 5MiB를 나눠 쓴다. 키 이름 앞에 `starroad.<게임>.` 같은 접두어를 반드시 붙이고, 저장 데이터는 수십 KB 안으로 줄인다.
2. **iPhone 사용자가 일주일 쉬면 마을이 사라질 수 있다.** "느긋하게 가끔 오는" 장르와 정면으로 부딪친다. 대책:
   - 홈 화면에 추가하도록 안내한다(PWA).
   - **"마을 열쇠" 내보내기/불러오기**: 저장 데이터를 압축한 문자열·QR·파일로 보관하게 한다.
   - `navigator.storage.persist()`를 요청한다.
3. 저장 데이터에는 버전 번호를 넣어, 업데이트 뒤에도 옛 저장 파일을 읽을 수 있게 한다.

### 3-2. 서버 없이 되는 것 / 서버가 필요한 것

| 기능 | 서버 없이 | 비고 |
|---|---|---|
| 실시간 시계, 계절, 날짜 이벤트 | ✅ | 이벤트 날짜표를 정적 JSON으로 넣어 둔다 |
| 오프라인 동안 자라기·쌓이기 | ✅ | 다시 들어왔을 때 `지금 − 마지막 접속 시각`으로 한 번에 계산 |
| 시계 조작 막기 | △ | 완벽하게는 못 막는다. 시간이 거꾸로 가면 무시하고, 한 번에 앞으로 갈 수 있는 시간에 상한을 두는 정도. 혼자 하는 게임이니 크게 막지 않는 것도 방법 |
| 마을 사진 공유 | ✅ | canvas를 이미지로 만들고 ([MDN – toBlob](https://developer.mozilla.org/docs/Web/API/HTMLCanvasElement/toBlob)) 공유 시트로 보낸다 ([MDN – navigator.share](https://developer.mozilla.org/docs/Web/API/Navigator/share)). Web Share는 HTTPS와 사용자 동작(탭)이 있어야 하고 모든 브라우저에서 되지는 않으므로 `canShare()`로 먼저 확인하고, 안 되면 이미지 내려받기로 대신한다 ([MDN – canShare](https://developer.mozilla.org/en-US/docs/Web/API/Navigator/canShare)) |
| 친구 마을 "구경" 링크 | ✅ (보기 전용) | 마을 배치를 압축해 URL `#` 뒤에 넣는다. 서버에 아무것도 저장하지 않는다. 링크가 길어지는 것이 단점 |
| 친구 마을에 선물 두고 오기 | △ | 답장 링크로 주고받는 방식이라면 서버 없이 가능(받은 쪽이 링크를 열면 선물이 들어온다). 복제 악용은 "링크 하나에 한 번" 정도로만 막는다 |
| 실시간 친구 방문, 채팅, 랭킹 | ❌ | 서버(예: Firebase) 필요. 채팅은 아이들 보호와 신고 대응까지 필요해서 MVP에서 뺀다 |
| 기기 사이 저장 동기화 | ❌ | 로그인 + 서버 필요. MVP에서는 "마을 열쇠"로 대신한다 |
| 푸시 알림 ("감이 다 익었어요") | △ | iOS 16.4부터 **홈 화면에 추가한 웹앱만** 웹 푸시를 받을 수 있고, 사용자가 버튼을 누른 뒤에 권한을 물어야 한다 ([WebKit – Web Push for Web Apps on iOS and iPadOS](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/)). 푸시를 보내는 서버가 필요하므로 MVP에서는 뺀다 |
| 결제(광고 제거, 꾸미기 팩) | ❌ | 결제 대행사(PG)와 영수증 확인 서버가 필요하다. MVP에서는 **후원 링크 + 보상형 광고**로 시작하고, 유료 상품은 2단계로 미룬다 |
| 광고 | ✅ (외부 SDK) | 광고 SDK는 외부 스크립트다. 서버를 직접 만들 필요는 없다 |

> 참고: 현재 저장소는 Firebase Hosting으로 배포하는 구조다(`firebase.json`). 나중에 서버 기능이 필요해지면 같은 Firebase 안에서 붙이는 것이 가장 짧은 길이다(이것은 이 저장소 구조를 보고 한 판단이다).

---

## 4. 짧은 접속(하루 5~10분) 설계 원칙

출처가 있는 설계 사례(Cozy Grove의 하루 분량 제한, GDC의 "불편함 + 즉시 보상" 균형, Neko Atsume의 "다시 와서 확인")를 바탕으로 정리한 StarRoad 기준이다. 아래 시간 배분은 **설계 목표(예시)**이고 측정한 값이 아니다.

1. **들어오자마자 보상**: 첫 화면에 "어제 이후 생긴 일"을 바로 보여 준다(편지 도착, 열매 다 익음, 새 손님). 시간과 상관없이 바로 받는 보상(GDC 요약)을 첫 10초 안에 준다.
2. **하루 할 일 3~5개를 정해 둔다**: 끝내면 "오늘은 다 했어요, 내일 또 만나요"라고 분명히 말해 준다(Cozy Grove 방식). 끝없는 할 일 목록을 두지 않는다.
3. **남는 시간은 꾸미기**: 할 일을 다 끝낸 뒤에도 꾸미기·구경에는 시간 제한을 두지 않는다.
4. **놓쳐도 벌을 주지 않는다**: 며칠 안 와도 마을이 망가지지 않는다(잡초가 덮이거나 주민이 떠나지 않는다). 대신 "보고 싶었어요" 같은 반가운 반응을 준다. 연속 출석 보상은 끊겨도 처음부터 다시 시작하지 않는 방식(누적형)으로 한다.
5. **한 손 세로 화면, 한 번 탭으로 끝나는 행동**: 지하철에서 한 손으로 할 수 있게 한다.
6. **현실 시간대 이벤트는 넓게 잡는다**: "아침(5~11시)" 정도로 몇 시간씩 열어 두어, 특정 시각에 꼭 들어와야 하는 부담을 없앤다.
7. **저장은 행동할 때마다 바로**: 탭을 닫아도 잃는 것이 없게 한다.
