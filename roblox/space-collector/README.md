# 우주 수집 공통 엔진 + 별가루 청소단(가칭) MVP

> StarRoad 게임개발센터 · Roblox · Luau `--!strict` · 서버 권한 · 작성일 2026-10-27
> 이 폴더 하나에 두 가지가 들어 있습니다.
> 1. **우주 수집 공통 엔진** (`src/shared/Engine`, `src/server/Engine`): A "별가루 청소단"과 C "별광맥 항로"가 같이 쓰는 엔진
> 2. **A "별가루 청소단" 플레이 가능한 MVP** (`src/shared/Game`, `src/server/Services`, `src/client`): 우주선으로 행성 3곳을 돌며 별가루와 잔해를 빨아들여 크레딧을 버는 게임
>
> 가격, 수치, 시간은 모두 **예시 데이터**입니다. 근거 문서: 브랜치 `feat/roblox-research-3`의 `roblox/research/concept-space-vacuum.md`, `concept-space-miner.md`, `concept-ranking.md`, `game-dev-procedure.md`.

---

## 0. 현재 상태 한눈에

| 항목 | 상태 |
|---|---|
| `rojo build` | ✅ 성공 (`build/space-collector.rbxl`) |
| Lune + TestEZ 헤드리스 테스트 | ✅ **184개 통과** (A 게임 152 + C 를 위해 추가한 엔진 확장 32: 시세·압력 채굴·워프·계약·연타 킥 완화) |
| Lune 스모크(실제 Roblox API 덤프로 월드·배 5종·수집물 14종·거대 잔해·UI 조립) | ✅ 7개 검사 통과 (원격 전송 Net 회귀, 순간이동 반복 이동 검사 회귀 포함) |
| Selene / StyLua / 컴파일 검사 | ✅ 오류·경고 0 |
| **Roblox Studio 실제 플레이** | ⚠️ **아직 못 해 봄.** 이 작업 환경에 Studio가 없습니다. 물리 조종감, 네트워크, DataStore, 결제 창은 아래 4절 체크리스트로 직접 확인해야 합니다. |
| 게임 패스·개발자 상품 id | ⚠️ 전부 `0`(아직 없음). Creator Hub에서 만든 뒤 `src/shared/Game/Config/Monetization.luau`에 넣어야 구매 버튼이 열립니다. |
| 사운드·아트 | 자리표시만 있습니다(소리 id 빈칸, 기본 파티클·단순 도형 모델). |

---

## 1. 실행법

### 1-1. 도구 설치 (Rokit)

```bash
cd roblox/space-collector
rokit install          # rokit.toml: rojo 7.7.1, wally 0.3.2, selene 0.31.0, stylua 2.3.0, lune 0.11.1
wally install          # (선택) Studio 안에서 TestEZ를 쓸 때만. 헤드리스 테스트는 tests/vendor 사본을 씀
```

> 이 작업 환경에서는 Rokit/Wally가 GitHub API·wally 저장소에 접속하지 못해(프록시 차단) 같은 버전의 릴리스 파일을 직접 받아 썼습니다. 일반 PC에서는 위 명령으로 충분합니다.

### 1-2. 검사 한 번에 돌리기

```bash
./scripts/ci.sh          # 포맷 검사 → 금지어·비밀값 검사 → Selene → 컴파일 → 테스트 → 스모크 → rojo build
./scripts/ci.sh --fix    # StyLua로 포맷을 먼저 고침
```

개별 실행:

```bash
lune run tests/run_tests.luau            # 단위 테스트 전체
lune run tests/run_tests.luau Receipt    # 이름에 Receipt가 들어간 테스트만
lune run tests/smoke.luau                # Roblox 인스턴스 조립 스모크
rojo build default.project.json -o build/space-collector.rbxl
```

### 1-3. Studio에서 플레이

1. `rojo build default.project.json -o build/space-collector.rbxl` 후 파일을 Studio로 열거나, `rojo serve` + Studio Rojo 플러그인으로 연결합니다.
2. **게임 설정 → 보안 → "Studio에서 API 서비스 사용"**을 켜면 실제 DataStore로 저장됩니다. 꺼져 있으면 서버가 자동으로 **메모리 저장소**로 바꾸고 출력창에 경고를 남깁니다(저장되지 않음).
3. 플레이(F5). 맵은 코드가 만듭니다(`WorldService`). 따로 맵을 만들 필요가 없습니다.
4. 테스트용 명령(Studio 명령줄, 서버 쪽):
   - 패스 시험: `workspace:SetAttribute("DebugPasses", "auto_sell,double_tank,vip")` → 상태가 바뀌면(아무거나 하나 빨아들이면) 적용. **Studio에서만 동작**합니다.
   - 거대 잔해 바로 소환: `require(game.ServerScriptService.Server.Services.BossService).spawn("meadow")`

### 1-4. 조작

| 입력 | PC | 모바일 | 게임패드 |
|---|---|---|---|
| 비행 | WASD / 방향키 (카메라 기준) | 왼쪽 조이스틱 | 왼쪽 스틱 |
| 흡입 | E 누르고 있기 또는 화면 "흡입" 버튼 | "흡입" 버튼 누르고 있기 | R2 |
| 판매 | 정거장 패드 위에서 "판매" 버튼 | 같음 | — |
| 내리기 / 타기 | Space(점프)로 내림, "탑승" 버튼 | 같음 | — |

---

## 2. 폴더 구조

```
roblox/space-collector/
├─ default.project.json        Rojo 7 프로젝트 (게임)
├─ test.project.json           헤드리스 테스트용 가상 DataModel
├─ rokit.toml / wally.toml     도구·패키지 버전
├─ selene.toml, roblox_lite.yml, testez.yml, stylua.toml
├─ scripts/ci.sh               검사 스크립트
├─ src/
│  ├─ shared/
│  │  ├─ Engine/               ★ 공통 엔진 (게임을 모름, Roblox API 안 씀 → Lune에서 테스트)
│  │  │  ├─ Types.luau         ItemDef / ShipDef / UpgradeAxis / ZoneDef / ShipStats / Modifiers
│  │  │  ├─ Cargo/Cargo        화물칸(용량·추가·비우기·무결성 보정)
│  │  │  ├─ Economy/           Wallet(크레딧), PriceModel(가격 인터페이스+고정가), Seller(판매소)
│  │  │  ├─ Ships/             ShipStats(능력치 계산), Shipyard(구매·교체·트리)
│  │  │  ├─ Upgrades/          UpgradeTree(3축·비용 곡선·배 등급 상한)
│  │  │  ├─ Zones/ZoneRules    행성 해금·워프·PvE 전용 검사
│  │  │  ├─ Collect/           Suction(서버 흡입 판정), Discovery(수집 노트)
│  │  │  ├─ Movement/          MovementGuard(속도 검증·되돌리기)
│  │  │  ├─ Rewards/           DailyReward(출석), DailyQuests(오늘의 의뢰), Playtime(오늘의 비행 10분)
│  │  │  ├─ Monetization/      Benefits(패스→배율, 금지 효과 검사), Boosts(시간제 부스트)
│  │  │  ├─ Events/GroupTarget 여럿이 깎는 대형 목표(보스 잔해 / C의 거대 소행성)
│  │  │  ├─ Tutorial/StepFlow  튜토리얼 단계 진행기
│  │  │  ├─ Data/Migrations    프로필 버전 이전
│  │  │  ├─ Security/          RateLimiter, Validate
│  │  │  ├─ Util/              Table, Day(UTC 날짜), Hash(결정적 난수)
│  │  │  └─ Extensions/        ★ C 확장 포인트(인터페이스만): MiningNode, TradeMarket, RaidHooks
│  │  └─ Game/                 A "별가루 청소단" 전용
│  │     ├─ Config/            Items(14종), Ships(5종), Upgrades(3축), Zones(3행성), Monetization,
│  │     │                     Daily, Tutorial, Boss, Tuning, Audio(사운드 자리표시)
│  │     ├─ Data/              ProfileTemplate, ProfileMigrations
│  │     ├─ Locale/            Strings(한국어 문구), Text(알림 문구 조립)
│  │     ├─ Net/Remotes        원격 이름 + 인자 검증 + 레이트 리밋 규칙
│  │     ├─ Actions.luau       ★ 프로필을 바꾸는 모든 게임 규칙(순수 함수, 테스트됨)
│  │     └─ Snapshot.luau      클라이언트로 보내는 상태 요약
│  ├─ server/
│  │  ├─ Engine/               SessionStore(세션 잠금·재시도), ReceiptProcessor(PurchaseId 중복 방지),
│  │  │                        GamePassCache, Leaderboard(OrderedDataStore), RemoteGuard, MemoryDataStore
│  │  ├─ Bus.luau              서비스 간 이벤트(dirty / profileLoaded / playerLeaving)
│  │  ├─ Services/             Net, World, Data, Monetization, Friend, Ship, PlayerContext, State,
│  │  │                        Collect, Boss, Game(요청 처리), Leaderboard
│  │  └─ Main.server.luau      init → start
│  └─ client/                  Main, Net, Store, UI(Theme, Make),
│                              Controllers(Flight, Suction, Hud, Menus, Tutorial, Effects, Toast)
└─ tests/
   ├─ run_tests.luau           Lune + TestEZ 진입점
   ├─ smoke.luau               @lune/roblox 로 서버 월드·배·UI 조립 검사
   ├─ check_compile.luau       전체 소스 컴파일 검사
   ├─ lib/VirtualGame.luau     Rojo 규칙으로 가상 DataModel 마운트
   ├─ mocks/                   MockDataStore, MockMarketplace
   ├─ specs/                   *.spec.luau (15개 파일, 184개 테스트)
   └─ vendor/testez            TestEZ 0.4.1 사본 (Apache-2.0, LICENSE 포함)
```

**의존 방향:** `Game → Engine`. 엔진은 `Game/`을 require하지 않습니다. 엔진은 Roblox API를 쓰지 않아 모두 헤드리스로 테스트됩니다. Roblox API는 `src/server/Services`와 `src/client`에만 있습니다.

---

## 3. 게임 내용 (A "별가루 청소단" MVP)

### 3-1. 핵심 루프

```
정거장 패드에서 출발 → 행성 위 낮게 날며 흡입(별가루·잔해) → 탱크 가득 → 패드에서 판매 → 크레딧
   ↑                                                                                  ↓
새 행성 항로 열기 ← 더 큰 배 구매 ← 업그레이드(반경·용량·힘) ← 오늘의 의뢰·출석·비행 상자
```

- **평면 호버 비행:** 지면 위 일정 높이를 자동 유지(모바일 멀미·조작 부담 줄이기, 컨셉 문서 권장).
- **흡입 손맛:** 큰 물체일수록 오래 버티다가 "뽁" 들어옵니다(`pullTime`). 흡입 힘이 모자라면 "너무 커요" 안내.
- **실패 없음:** 화물은 저장되고 잃지 않습니다. 전투 없음(콘텐츠 성숙도 "최소" 목표).

### 3-2. 콘텐츠 (전부 예시 데이터)

| 구분 | 내용 |
|---|---|
| 행성 3개 | 풀빛 행성(시작) → 서리 행성(항로 개척 2,500, 배 등급 2) → 노을 행성(20,000, 배 등급 3). 모두 PvE 안전 구역 |
| 우주선 5종 | 참새호(무료) → 토끼호 1,500 → 곰돌이호 9,000(서리 행성 필요) → 고래호 40,000(노을 행성 필요) → 혜성호 150,000 |
| 업그레이드 3축 | 흡입 반경(+1/단계), 탱크 용량(+6/단계), 흡입 힘(+0.2/단계). 비용 = 기본가 × 성장률^단계. **단계 상한 = 배 등급별 upgradeCap**(5/10/15/20/25) → "더 큰 배를 사야 더 올릴 수 있다" |
| 수집 대상 14종 | 별가루, 반짝 별가루, 깡통 잔해, 볼트 뭉치, 길 잃은 꼬마 로봇(희귀) / 서리 결정, 눈송이 조약돌, 부서진 안테나, 혜성 씨앗(희귀) / 노을 수정, 용암 구슬, 고장 난 태양판, 별고래 비늘(희귀) / 거대 잔해 조각(이벤트 전용) |
| 수집 노트 | 처음 빨아들이면 "새 발견!" + 기본가 × 5 보너스 |
| 보스급 이벤트 | **떠돌이 거대 잔해**: 3분 뒤 첫 등장, 이후 8분마다 플레이어가 있는 행성에 등장. 120초 안에 다 같이 흡입으로 깎으면 조각 14개가 쏟아지고 1,500 크레딧을 기여 비율로 나눔. 실패해도 참가 보상 100 |
| 첫 5분 튜토리얼 | 7단계: 출발 → 별가루 5개 → 탱크 가득 → 판매 → **흡입 힘 무료 업그레이드** → 깡통 잔해(큰 물체) 흡입 → 성계 지도 열기. 화면 표시(▼ 마커·하이라이트·버튼 깜빡임) + 건너뛰기 |
| 사운드·이펙트 | `Config/Audio.luau`에 이름만 있는 자리표시. id가 비어 있으면 소리 없이 기본 파티클 + 색, 화면 번쩍임으로 대신함 |

### 3-3. 재방문 루프 (Creator Rewards 대응)

Creator Rewards 일일 참여 보상은 "활성 지출자가 그날 처음 연 게임 3개 안에서 우리 게임을 10분 이상 플레이"할 때 지급됩니다(근거: `game-dev-procedure.md` 7-2절). 그래서 **아침에 켤 이유 + 10분 머물 이유**를 넣었습니다.

| 장치 | 내용 |
|---|---|
| 7일 연속 출석 | 100 → 200 → 300 → 400(+부스트 10분) → 600 → 800 → 1,500(+부스트 30분). 하루 빠지면 1일차부터 |
| 오늘의 의뢰 3개 | 8개 풀에서 날짜 시드로 3개(모든 서버가 같은 의뢰) |
| 오늘의 비행 10분 상자 | 그날 10분 플레이하면 500 크레딧 |
| 오늘의 별똥별 행성 | 매일 바뀌는 한 행성의 판매소에서 팔면 +25% |
| 친구 보너스 | 같은 서버에 친구가 있으면 판매 +10%, 메뉴에 "친구 초대" 버튼(사용자 확장 보상 연결) |

### 3-4. 수익화 (가격은 예시 데이터)

| 종류 | 이름 | 예시 가격 | 효과 |
|---|---|---|---|
| 게임 패스 | 자동 판매 | R$ 149 | 탱크가 차면 어디서든 자동 판매(편의) |
| 게임 패스 | 탱크 2배 | R$ 199 | 탱크 용량 ×2(시간 절약) |
| 게임 패스 | VIP 꾸미기 | R$ 99 | 꼬리 빛 3색 + VIP 이름표. **능력치 변화 없음**(테스트로 확인) |
| 개발자 상품 | 흡입 부스트 30분 | R$ 39 | 흡입 속도 ×2, 최대 6시간까지 쌓임 |
| 개발자 상품 | 크레딧 팩 (소) | R$ 25 | 1,000 크레딧 |
| 개발자 상품 | 크레딧 팩 (대) | R$ 99 | 5,000 크레딧 |

**원칙과 장치**
- **유료 가챠 없음.** 결제 상품은 모두 고정 효과입니다(테스트로 확인). 게임 안 랜덤은 무료 보상(물체 생성)뿐입니다.
- **페이투윈 방지:** 배·업그레이드·행성은 로벅스로 팔지 않습니다. 크레딧 팩은 `Wallet.grant`로 지급해 **누적 획득(리더보드)에 들어가지 않고**, 배 트리(앞 배·행성 해금)와 업그레이드 상한(배 등급)은 그대로라 단계를 건너뛸 수 없습니다(테스트로 확인). 패스 효과에 판매가 배율을 넣으면 `Benefits.validateEffects`가 거부합니다.
- **결제 UX:** 탐험 HUD에는 결제 버튼이 없습니다. 상점 창에서만, 다른 색(보라) 버튼, **두 번 눌러야** Roblox 결제 창이 열립니다. "가격은 예시 데이터" 안내 문구가 표시됩니다.
- **ProcessReceipt 단일 콜백:** `MonetizationService.start()` 한 곳에서만 지정합니다. `ReceiptProcessor`가 지급을 프로필 사본에 먼저 적용하고 성공해야 원본에 반영하며 **PurchaseId를 같은 프로필에 기록**합니다. 그래서 지급과 기록이 같은 DataStore 레코드로 함께 저장됩니다. 저장에 실패하면 `NotProcessedYet` → Roblox가 다시 호출 → 기록된 PurchaseId 덕분에 **다시 지급하지 않음**(테스트로 확인).

### 3-5. 서버 권한·보안

| 위협 | 대응 |
|---|---|
| 순간이동·속도 해킹 | 배 물리는 조종감을 위해 클라이언트가 소유하지만, 서버가 0.5초마다 위치를 검사합니다(`MovementGuard`). 3번 연속 위반하면 마지막 정상 위치로 되돌리고, 행성 밖이나 지면 아래로 나가면 패드로 돌려보냅니다 |
| 원격으로 흡입 결과 조작 | 클라이언트는 "흡입 켜기/끄기"만 보냅니다. 무엇을 얼마나 빨아들였는지는 서버가 배 위치·반경·힘·용량으로 판정합니다 |
| 어디서든 판매 | 판매는 서버가 보는 배 위치가 패드 반경 안이고 탑승 중일 때만 됩니다(자동 판매 패스 예외) |
| 요청 폭주·이상한 인자 | 모든 원격은 레이트 리밋 → 인자 검증(허용 목록) → pcall을 거칩니다. 위반이 60회 쌓이면 킥합니다 |
| 크레딧 복제·마이너스 | `Wallet`이 정수·0 이상·상한만 허용합니다. 판매는 화물을 먼저 비운 뒤 지급합니다(두 번 팔기 불가) |
| 서버 두 곳 동시 접속 | 세션 잠금. 다른 서버가 잠금을 가져가면 이 서버는 저장을 멈추고 킥합니다 |
| 롤백된 서버가 새 데이터 덮어쓰기 | 저장된 버전이 코드보다 새로우면 로드를 거부하고 잠금을 풉니다(테스트로 확인) |
| 키·비밀값 | 코드에 없습니다. `.env.example`만 있고 `.env`는 커밋하지 않습니다. CI가 비밀값 패턴을 검사합니다 |

---

## 4. Studio 플레이 테스트 체크리스트

> 헤드리스 테스트로 확인할 수 없는 것 위주입니다. 모바일 에뮬레이터(Studio "기기" 메뉴)와 PC 둘 다 해 주세요.

**시작·튜토리얼 (첫 5분)**
- [ ] 접속하면 풀빛 행성 정거장 근처에 서고, 큰 "출발" 버튼만 강조된다
- [ ] "출발" → 참새호에 앉는다. 카메라가 배를 따라간다
- [ ] 상단 안내가 단계마다 바뀐다: 별가루 5개(진행 숫자) → 탱크 가득 → 판매 → 업그레이드 → 큰 물체 → 성계 지도
- [ ] ▼ 마커와 노란 하이라이트가 가까운 별가루 → 정거장 패드를 가리킨다
- [ ] 업그레이드 단계에서 메뉴 버튼이 깜빡이고, "흡입 힘"이 **무료**로 표시되며 실제로 0 크레딧이 든다
- [ ] 흡입 힘을 올린 뒤 깡통 잔해(회색 원기둥)가 빨려 온다
- [ ] 성계 지도를 열면 튜토리얼이 끝나고 "견습 수료" 알림이 뜬다
- [ ] "튜토리얼 건너뛰기"가 바로 동작한다
- [ ] 첫 판매까지 걸린 시간을 재 본다(목표 3분 이내, 예시 데이터)

**비행·흡입**
- [ ] WASD/조이스틱으로 카메라 기준 방향으로 부드럽게 날고, 언덕을 넘을 때 높이를 자동으로 유지한다
- [ ] 모바일: 조이스틱을 움직이면서 "흡입" 버튼을 누르고 있어도 흡입이 꺼지지 않는다(멀티 터치)
- [ ] 흡입 중에 발밑 원판(반경)이 보이고, 반경 안 물체가 배 쪽으로 끌려오다 "뽁" 하고 사라진다
- [ ] 너무 큰 물체는 안 빨리고 "흡입 힘을 올려야 해요"가 나온다
- [ ] 탱크가 차면 게이지가 빨개지고 "정거장 패드에서 팔아요"가 나온다
- [ ] 행성 가장자리 밖으로 나가면 패드로 돌아온다
- [ ] Space로 내리면 배가 그 자리에 멈추고 "탑승" 버튼이 보인다 → 누르면 다시 탄다
- [ ] (치트 시험) Studio 명령줄에서 서버 쪽 배 위치를 순간 이동시키면 되돌아온다

**경제·진행**
- [ ] 패드 위에서만 "판매 +금액" 버튼이 보이고, 판매 후 크레딧·순위표(머리 위 leaderstats) 반영
- [ ] 업그레이드 3축 가격이 오르고, 참새호에서 5단계 이후 "더 큰 배가 있어야" 표시
- [ ] 조선소: 토끼호 구매 → 바로 바뀌어 탑승, 참새호로 다시 "타기" 가능, 업그레이드 단계 유지
- [ ] 성계 지도: 서리 행성 "필요한 배 등급 2" → 토끼호 후 "항로 열기" → "워프" → 서리 행성 도착(화면 번쩍임)
- [ ] 정거장 뒤 워프 게이트(보라 고리)에 가까이 가면 성계 지도가 열린다
- [ ] 수집 노트: 처음 본 물체는 ???, 수집하면 이름과 개수

**거대 잔해 이벤트**
- [ ] 명령줄로 소환 → 전체 알림, 상단 보라 막대(체력·남은 초)
- [ ] 근처에서 흡입하면 막대가 줄어든다. 두 명(Studio "서버+클라이언트 2")이 같이 하면 더 빨리 줄어든다
- [ ] 깨지면 조각이 쏟아지고 보상 알림. 시간 초과면 참가 보상만

**재방문 루프**
- [ ] "오늘" 창: 출석 받기 → 다시 못 받음, 의뢰 3개 진행률, 다 채우면 "받기", 비행 10분 진행
- [ ] 받을 보상이 있으면 "오늘" 버튼에 빨간 점
- [ ] 친구 두 계정이 같은 서버면 우상단에 "친구 보너스 +10%"

**저장**
- [ ] API 서비스 켜고 크레딧·배·업그레이드·화물·수집 노트를 바꾼 뒤 나갔다 들어오면 그대로
- [ ] 같은 계정으로 두 Studio 세션 → 두 번째는 잠시 기다리거나 "데이터를 불러오지 못했어요"로 킥(첫 세션 저장 보호)
- [ ] 서버 종료(BindToClose) 때 저장 로그 확인

**결제 (패스·상품 id를 넣은 뒤, Studio 테스트 구매)**
- [ ] 상점: 버튼이 보라색, 한 번 누르면 "한 번 더 누르면" 안내, 두 번째에 결제 창
- [ ] 자동 판매 패스: 탱크가 차는 순간 어디서든 판매
- [ ] 탱크 2배: 용량이 2배로 표시
- [ ] VIP: 이름표가 금색 "VIP · 이름", 꼬리 빛 선택 가능, 능력치 동일
- [ ] 부스트: 좌상단 남은 시간, 흡입이 빨라짐
- [ ] 크레딧 팩: 크레딧은 늘고 누적 순위 값은 그대로
- [ ] 같은 상품 연속 구매·결제 창 닫기·구매 직후 퇴장에서 중복 지급 없음

**성능 (모바일 에뮬레이터)**
- [ ] 3행성 × 70개 물체, 플레이어 10명 기준 프레임 확인(MicroProfiler)

---

## 5. 출시 체크리스트

**결정·설정**
- [ ] 7절 질문에 대한 제환님 결정 반영(정식 이름, 가격, 크레딧 팩 유지 여부 등)
- [ ] Creator Hub에서 게임 패스 3개, 개발자 상품 3개 생성 → id를 `Config/Monetization.luau`에 입력. 가격의 "예시 가격" 문구 정리
- [ ] 게임 설정: API 서비스 사용 켜기, 장르, 최대 인원(예: 12), 기기(PC·모바일·태블릿·콘솔)
- [ ] 콘텐츠 성숙도 설문 작성(목표 "최소": 전투 없음, 무서운 장면 없음)
- [ ] 개인정보·연령: 채팅 기본 설정 확인, 게임 안 자유 텍스트 입력 없음

**콘텐츠·아트**
- [ ] 자리표시 도형 → 자체 제작 모델(배 5종, 수집물 14종, 행성 3개, 거대 잔해). **다른 회사의 IP·이름·로고, 돌기 있는 블록 모양, 사람 모양 블록 인형 형태 금지**
- [ ] 사운드 `Config/Audio.luau` 채우기(자체 제작 또는 라이선스 확인한 에셋)
- [ ] 아이콘·썸네일·설명문: 흡입 장면 중심, 레퍼런스 게임 이름·화면 사용 금지, `scripts/ci.sh` 금지어 목록의 표현 금지
- [ ] 회사 표기 StarRoad 확인

**품질**
- [ ] `./scripts/ci.sh` 통과
- [ ] 4절 체크리스트 전체 통과(PC + 모바일 실기기 1대 이상)
- [ ] 가족·지인 테스트(초등학생 포함): 첫 판매까지 시간, 5분 안 이탈 단계, "한 번 더!" 반응 기록
- [ ] DataStore 키 이름 확정(`StardustProfiles_v1`, `TotalCreditsBoard_v1`). 출시 후에는 바꾸지 않기

**운영**
- [ ] 분석: 커스텀 이벤트 퍼널(출발 → 첫 흡입 → 첫 판매 → 첫 업그레이드 → 성계 지도) 추가 여부 결정(아직 코드에 없음)
- [ ] 비공개 테스트 → 소규모 공개 → D1/D7 리텐션 확인 후 광고 판단(연구 문서 5-1절)
- [ ] 버그 신고 창구, 데이터 복구 정책(와이프하지 않음)

---

## 6. C "별광맥 항로"로 확장하는 방법

> **구현됨(2026-10-27):** `roblox/star-route/` (브랜치 `feat/roblox-star-route`). 이 폴더의 엔진·서비스 일부를 Rojo 경로로 그대로 재사용하고,
> 엔진에 `Economy/DynamicMarket`, `Mining/PressureBreaker`·`NodeField`, `Travel/WarpRoute`, `Contracts/ContractBook` 등을 하위호환으로 추가했습니다.
> 엔진을 고칠 때는 `roblox/star-route/scripts/ci.sh`도 함께 돌려 C 가 깨지지 않았는지 확인하세요. 아래는 처음 세운 계획입니다.

C는 A와 같은 "우주 + 모으고 팔고 강화" 뼈대입니다(`concept-ranking.md` 5절). 엔진은 그대로 쓰고 `src/shared/Game` 자리에 C용 설정·규칙을 새로 만듭니다.

### 6-1. 그대로 재사용하는 것

| 엔진 모듈 | C에서의 쓰임 |
|---|---|
| Cargo, Wallet, Seller | 광석 화물칸, 크레딧, 정거장 판매 |
| Shipyard, ShipStats, UpgradeTree | 채굴선·화물선·요격선 구매/교체, 레이저·화물칸·엔진 업그레이드(`power`를 레이저 단계로 사용) |
| ZoneRules | 성계 구역(초록·노랑). 이동은 같은 Place 안 워프 또는 Place별 TeleportService |
| Suction | 파쇄 후 흩어진 **광석 조각 수거**에 그대로 사용 |
| GroupTarget | 주간 "광맥 폭풍"의 거대 소행성(여럿이 함께 파쇄) |
| DailyReward, DailyQuests, Playtime | 오늘의 광맥·의뢰·10분 상자 |
| SessionStore, ReceiptProcessor, GamePassCache, Leaderboard, RemoteGuard | 저장·결제·순위·보안 그대로 |

### 6-2. 확장 포인트 (인터페이스만 만들어 둠)

1. **채굴 노드** — `Engine/Extensions/MiningNode.luau`
   - `NodeDef`(단단함, 압력 게이지 초록 칸, 산출 조각, 재생성 시간)와 `Breaker`(파쇄 판정기) 타입, 등록·검증 함수가 있습니다.
   - C에서 할 일: 노드 정의를 `MiningNode.register`로 등록 → `Breaker.tryBreak` 구현(서버가 압력 값을 받은 시각으로 판정) → 성공하면 `CollectService.spawnItem`처럼 조각을 뿌리고 Suction으로 수거.
2. **교역 시세** — `Engine/Extensions/TradeMarket.luau`
   - `TradeMarket`(quote / recordSale / tick)를 구현하고 `TradeMarket.toPriceModel(market)`으로 감싸 `Seller.sellAll`에 넘기면 됩니다. 판매 코드는 바꿀 필요가 없습니다(`PriceContext.marketId` = 정거장 id).
3. **동의 구역 약탈 훅** — `Engine/Extensions/RaidHooks.luau` (**기능은 넣지 않음, PvE 전용**)
   - 기본 정책 `DISABLED`가 모든 약탈 요청을 거부합니다. 정책을 바꿔도 **양쪽 동의가 없으면 항상 거부**하고, `maxLossRatio`가 0.3(화물 30%)을 넘는 정책은 등록 자체가 실패합니다.
   - `ZoneRules.validateCatalog`는 `pvp = true` 구역을 오류로 봅니다. 붉은 항로를 열 때는 이 검사를 C 전용 규칙으로 바꾸는 **별도 승인 작업**이 필요합니다.

### 6-3. C 시작 순서 (제안)

1. 이 폴더를 복사하지 말고, **엔진을 공용 위치로 옮길지** 먼저 결정(7절 질문 3). 옮긴다면 `src/shared/Engine`, `src/server/Engine`을 Wally 패키지(`starroad/space-engine`)나 Rojo 공유 경로로 분리합니다.
2. `src/shared/Game` 대신 `Game/`(C용)을 만들어 `Config/Items`(광석), `Ships`(채굴선 3종), `Zones`(초록·노랑), `Actions`(채굴·판매·의뢰)를 작성합니다. A의 `Actions.luau`와 테스트가 본보기입니다.
3. 서버 서비스는 A의 `CollectService`를 `MiningService`(노드 생성·파쇄 판정 + Suction 수거)로 바꾸고 나머지(Data/Monetization/Ship/State/Leaderboard)는 재사용합니다.
4. C의 수익화는 컨셉 문서 6-2절대로 **크레딧 판매·성능 판매 금지**(PvP 예정 게임이므로). 현재 A의 크레딧 팩을 그대로 가져가면 안 됩니다.
5. PvP(붉은 항로)는 PvE 리텐션 확인 후 별도 기획·안전 검토를 거쳐서만 진행합니다.

---

## 7. 제환님 결정이 필요한 질문

1. **정식 게임 이름:** "별가루 청소단"(가칭)을 그대로 쓸까요? 배 이름(참새·토끼·곰돌이·고래·혜성호)과 행성 이름도 확정이 필요합니다.
2. **크레딧 팩 유지 여부:** 요청대로 넣었지만 "시간을 돈으로 산다"는 비판이 있을 수 있습니다. 순위표에서 빼고 트리 단계를 못 건너뛰게 막아 두었습니다. ① 유지 ② 꾸미기 재화로 바꾸기 ③ 빼기 중 무엇으로 할까요? (C에는 넣지 않는 것을 권장)
3. **엔진 공용화 방식:** C를 만들 때 엔진을 ① 이 폴더에 두고 C가 복사 ② Wally 패키지로 분리 ③ 저장소 안 공용 폴더(`roblox/engine/`)로 옮기기 중 어느 쪽이 좋을까요? (권장: ③ → 나중에 ②)
4. **가격(예시 데이터) 확정:** 자동 판매 149, 탱크 2배 199, VIP 99, 부스트 39, 크레딧 팩 25/99 로벅스. 비슷한 게임과 비교한 실제 가격이 필요합니다.
5. **탱크 2배 패스:** PvE에서는 편의지만, 처음부터 2배라 무료 플레이어와 체감 차이가 큽니다. 2배 대신 1.5배로 낮출까요?
6. **경제 속도:** 참새호 → 토끼호(1,500)까지 약 15~20분, 노을 행성까지 수 시간(예시 데이터)입니다. 첫 테스트 전에 목표 시간(예: 첫 세션 30분에 서리 행성 도착)을 정해 주시면 수치를 맞추겠습니다.
7. **친구 초대 보상:** 지금은 "같은 서버 친구 +10% 판매"뿐입니다. 초대 링크로 들어온 신규 친구에게 추가 보상을 줄까요? (Creator Rewards 사용자 확장 보상과 연결)
8. **도감 → 기지 꾸미기:** 컨셉 문서의 "모은 물체를 내 기지에 꺼내 놓기"는 MVP에서 뺐습니다. 다음 업데이트 1순위로 할까요?
9. **흡입한 친구 로봇이 동료 드론이 되는 기능**(컨셉 차별점 4)도 MVP 밖입니다. 우선순위를 정해 주세요.
10. **최대 인원·서버 크기:** 거대 잔해 이벤트가 재미있으려면 서버당 8~12명이 적당해 보입니다. 몇 명으로 할까요?
11. **연령·채팅:** 게임 안 소통을 이모트만으로 제한할지, Roblox 기본 채팅을 그대로 둘지 결정이 필요합니다.
12. **브랜치 정리:** 이번 작업은 지시대로 `feat/roblox-space-collector`에만 push했습니다(세션 기본 브랜치 `claude/intelligent-curie-xxknoz`에는 push하지 않음). PR은 만들지 않았습니다. PR을 열까요?

---

## 8. 셀프 리뷰

**잘 된 점**
- 게임 규칙 전체(`Engine` + `Game/Actions`)가 Roblox API 없이 동작해 152개 헤드리스 테스트로 경제·업그레이드·저장·영수증·보상·튜토리얼·보스 흐름을 검증합니다. 튜토리얼 7단계를 실제 게임 동작으로 끝까지 진행하는 통합 테스트도 있습니다.
- 서버 권한: 흡입·판매·구매·보상 판정은 모두 서버가 합니다. 클라이언트는 입력과 연출만 맡습니다.
- 결제: 단일 ProcessReceipt, PurchaseId 기록, 저장 실패 시 재시도해도 중복 지급이 없습니다. 크레딧 팩은 순위에 반영되지 않습니다.
- C 확장 포인트는 인터페이스와 안전장치(동의 필수, 손실 30% 상한, PvP 구역 거부)만 두었고 약탈 기능은 없습니다.
- 금지어(다른 회사 IP 이름, 금지 표현)와 비밀값 패턴을 CI가 검사합니다.

**한계·위험 (정직하게)**
- **Studio에서 실제로 돌려 보지 못했습니다.** 컴파일, 단위 테스트, 인스턴스 조립 스모크(속성·열거형 이름 검사)까지는 확인했지만 물리 조종감(LinearVelocity·AlignOrientation 호버), VehicleSeat 탑승·네트워크 소유권, 모바일 멀티 터치, 결제 창은 4절 체크리스트로 확인해야 합니다. 조종감 수치(`Flight.luau`의 4·5·6 계수, `Tuning.HOVER_HEIGHT`)는 첫 플레이 후 조정이 필요할 가능성이 큽니다.
- **Luau 타입 검사기(luau-lsp) 미실행:** 이 환경에서 설치가 막혀 `--!strict` 타입 오류는 확인하지 못했습니다. 첫 Studio 열기 때 Script Analysis 창의 경고를 확인해 주세요.
- 배 물리를 클라이언트가 소유하므로 속도 검증은 "되돌리기" 방식입니다. 반경 안에서 조금씩 빠르게 움직이는 수준의 핵은 허용 여유(1.6배 + 12) 안에서 통과할 수 있습니다(대신 흡입 결과는 서버가 정하므로 경제 피해는 제한적).
- 수집물은 서버의 앵커된 Part이고 행성당 최대 70개입니다. 연출(끌려오기)은 클라이언트만 합니다. 플레이어가 많을 때 서버 흡입 루프(0.15초)는 행성 폴더 전체를 훑는 O(플레이어×70)입니다. 지금 규모에서는 충분하지만, 행성·물체가 늘면 공간 분할이 필요합니다.
- 오늘의 의뢰 진행은 서버 틱마다 프로필을 바꾸지만 저장은 자동 저장(90초)·퇴장 때만 합니다. 서버 크래시 시 최대 90초 진행이 사라질 수 있습니다(결제는 즉시 저장).
- 분석 이벤트(퍼널)는 아직 코드에 없습니다.
- 아트·사운드는 자리표시입니다. 돌기 없는 단순 도형만 써서 IP 위험은 낮지만 매력도도 낮습니다.

---

## 9. 참고

- 컨셉·조사 문서: 브랜치 `feat/roblox-research-3` → `roblox/research/` (`concept-space-vacuum.md`, `concept-space-miner.md`, `concept-ranking.md`, `game-dev-procedure.md`, 와이어프레임 `demo/sv-*.svg`, `demo/sp-*.svg`)
- 기존 코드 구조 참고: 브랜치 `claude/roblox-stage-tycoon-4ya5wj`(`roblox/stage-tycoon`의 SessionStore·ReceiptProcessor·RemoteGuard·VirtualGame 패턴을 가져와 경로만 바꿈), `claude/adoring-wright-of1vct`(`roblox/neon-beat-td`)
- TestEZ 0.4.1 사본: Roblox/testez, Apache-2.0 (`tests/vendor/testez/LICENSE`)
