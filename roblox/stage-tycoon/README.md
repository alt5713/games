# 스타 무대 타이쿤 (Stage Tycoon)

> **바로 보기**: [진행 요약](#진행-요약) · [테스트 결과](#테스트-결과) · [Open questions](#open-questions) · [사람이 해야 할 일](#사람이-해야-할-일) · [출시 체크리스트](#출시-체크리스트) · [가격표](#가격표-예시-데이터)

> 이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.
> 모든 캐릭터·곡명·아트는 오리지널이며, 실존 인물·그룹·로고·가사를 사용하지 않습니다.

빈 공터에서 연습실 → 소극장 → 돔 공연장까지 무대를 짓는 Roblox 타이쿤/증분 시뮬레이션.
오리지널 연습생 NPC를 모아 공연을 열면 팬(재화)이 쌓이고, 리버스(재데뷔)로 배수를 올린다.

## 개발 환경

| 도구 | 버전(`rokit.toml`) | 용도 |
| --- | --- | --- |
| Rojo | 7.7.1 | 파일 ↔ Studio 동기화, `.rbxl` 빌드 |
| Wally | 0.3.2 | 패키지(TestEZ — Studio 실행용 dev 의존성) |
| Selene | 0.31.0 | 린트 |
| StyLua | 2.3.0 | 포맷 |
| Lune | 0.11.1 | 헤드리스 테스트 실행 |

```bash
rokit install            # 도구 설치
wally install            # (선택) Studio 에서 TestEZ 를 쓸 때
./scripts/ci.sh          # 포맷 검사 + 린트 + 테스트 + 빌드
./scripts/ci.sh --fix    # 포맷 자동 수정 후 같은 검사
lune run tests/run_tests.luau [이름패턴]   # 테스트만
rojo build default.project.json -o build/stage-tycoon.rbxl   # 빌드만 (build/ 는 커밋 제외)
rojo serve               # Studio Rojo 플러그인과 연결
```

업로드·publish 명령은 이 저장소의 스크립트에 없다(의도적으로 금지).

### 폴더 구조

```
src/shared  → ReplicatedStorage.Shared      순수 로직(경제·계산식·확률·검증), 설정, 문자열
src/server  → ServerScriptService.Server    Main.server.luau + Services/(Roblox API) + Lib/(주입식, 테스트됨)
src/client  → StarterPlayerScripts.Client   HUD·상점 등 UI
tests/specs                                 TestEZ 스펙 (*.spec.luau)
tests/mocks                                 DataStore·Marketplace 등 Roblox API 목
tests/lib/VirtualGame.luau                  Lune 용 가상 DataModel (instance require 지원)
tests/vendor/testez                         TestEZ 0.4.1 사본 (Roblox/testez@26a5247, Apache-2.0, LICENSE 포함)
```

### 헤드리스 테스트 방식

`tests/run_tests.luau` 는 `test.project.json` 을 Rojo 와 같은 규칙으로 읽어 **가상 DataModel** 을 만든다.
모든 모듈은 `script` 와 instance 방식 `require` 가 주입된 환경에서 로드되므로, 게임 코드는 Studio 와 똑같이
`require(script.Parent.Foo)` / `require(ReplicatedStorage.Shared.X)` 를 쓰고, 스펙도 그대로 Studio 에서 돌릴 수 있다.
러너는 실제 TestEZ(`TestBootstrap:run`)를 쓰며, 실패가 있으면 종료 코드 1 을 낸다.

## 진행 현황

- [x] Phase 1 — 툴체인·CI 스크립트·빈 플롯 배정 (`PlotAllocator`, `PlotService`)
- [x] Phase 2 — 플롯 시스템(서버 권위), 건설 버튼·드로퍼·컨베이어 경제 모델
- [x] Phase 3 — 세션 락 저장(`SessionStore`), 마이그레이션, 리버스·오프라인 계산식
- [x] Phase 4 — 수익화: 게임 패스 캐시, ProcessReceipt 중복 방지, Premium 혜택·멤버십 변경
- [x] Phase 5 — 연습생 NPC 수집·확률표(공개)·공연 이벤트
- [x] Phase 6 — 클라이언트 UI: HUD·상점·연습생·출석·리버스·정보, 모바일 버튼, 세션 목표
- [x] Phase 7 — 소셜: 합동 공연 보너스, 리더보드(OrderedDataStore), leaderstats
- [x] Phase 8 — 보안: RemoteEvent 검증·레이트 리밋(RemoteGuard), 익스플로잇 체크리스트
- [x] Phase 9 — 셀프 리뷰·개선, README 마무리

## 게임 구조

### 경제 모델 (Phase 2)

`src/shared/Config/Buildings.luau` 의 카탈로그(**예시 데이터**)를 순서대로 짓는다. 연습실 → 소극장 → 콘서트홀 → 아레나 → 돔 공연장의 5단계.

| 종류 | 동작 |
| --- | --- |
| `stage` 무대 | `buildSeconds` 동안 건설(동시에 1개). 다음 단계 아이템의 선행 조건 |
| `dropper` 드로퍼 | `interval` 초마다 `value` 짜리 팬 티켓 1장 |
| `conveyor` 컨베이어 | 레일 위 티켓 가치 × `multiplier` |
| `upgrade` 업그레이드 | 수집기 배수 × `multiplier` |

- 초당 팬 = Σ(드로퍼 value / interval) × Π(컨베이어·업그레이드 배수) × 외부 배수(리버스·패스·Premium·합동 공연)
- 서버가 1초마다 `Income.step` 으로 이산 시뮬레이션 → 수집기(`pending`)에 적립. 수집기 상한은 15분치(최소 100).
- 플레이어는 플롯의 수집기 패드(ProximityPrompt) 또는 HUD 버튼으로 수집한다. 자동 수집 패스는 바로 입금.
- 건설 버튼은 플롯 앞쪽에 다음 3개까지 ProximityPrompt 패드로 표시된다(모바일·콘솔 동일 조작).
- 모든 판정은 `BuildRules`(서버). 클라이언트는 `StateSync` 스냅샷만 받는다.

### 데이터 저장 (Phase 3)

ProfileStore 의존성 대신 같은 원리의 최소 구현 `src/server/Lib/SessionStore.luau` 를 쓴다(주입식, 목으로 테스트).

- 레코드: `{ data, meta = { lock = { jobId, time }, createdAt, updatedAt, saveCount } }` — DataStore `PlayerData_v1`, 키 `player_<UserId>`
- 로드: `UpdateAsync` 로 락 획득. 다른 서버의 락이 30분 이내면 재시도(최대 6회, 점증 대기), 30분이 지난 락(크래시)은 가져온다. 실패 시 킥.
- 저장: 락이 우리 것일 때만 기록. 다른 서버가 가져갔다면 `lost` 처리 후 킥(덮어쓰기 방지). 60초 자동 저장, 퇴장·`BindToClose` 시 저장+해제.
- `Migrations.run`: 버전 단계 변환 + 템플릿 기본값 보정 + 숫자 필드 방어(NaN·음수).

### 리버스·오프라인 (예시 데이터)

| 항목 | 계산식 |
| --- | --- |
| 리버스 필요 팬 | 1,000,000 × 5^리버스횟수 |
| 리버스 배수 | 1 + 0.5 × 리버스횟수 |
| 리버스 시 초기화 | 팬, 수집기, 건물, 건설 (연습생·누적 팬·출석·영수증 유지) |
| 오프라인 보상 | min(비운 시간, 8시간) × 초당 팬 × 0.25 (1분 미만 제외) |

### 수익화 (Phase 4)

설정은 `src/shared/Monetization/Config.luau`. ID 는 모두 `0`(미설정) + `-- TODO(제환): ID 입력`. 0 인 상품은 상점 버튼이 비활성화되고 서버도 처리하지 않는다.

- **게임 패스**: `GamePassCache` 가 입장 시 `UserOwnsGamePassAsync` 결과를 캐시(실패는 캐시하지 않고 30초 간격 재시도). 틱 루프는 캐시만 읽어 양보하지 않는다. `PromptGamePassPurchaseFinished` 에서 즉시 반영.
- **개발자 상품**: `MarketplaceService.ProcessReceipt` 는 `MonetizationService.start` 에서 **한 번만** 대입(중복 시 assert). 본체는 `Lib/ReceiptProcessor`:
  1. 플레이어/프로필 없음 → `NotProcessedYet`
  2. `PurchaseId` 가 프로필 `receipts`(최근 100개)에 있으면 이미 지급 → 저장 확인 후 `PurchaseGranted`
  3. 프로필 **사본**에 지급 → 성공 시 원본에 반영 + `PurchaseId` 기록 (같은 DataStore 레코드라 지급과 기록이 함께 저장됨)
  4. 즉시 저장 실패 → `NotProcessedYet` (재시도 때 2번 경로라 이중 지급 없음)
  5. 같은 `PurchaseId` 동시 처리 차단, 지급 함수 오류/거절 시 프로필 변경 없음
- **Premium**: Premium 회원 +10% 팬(편의 보너스). `Players.PlayerMembershipChanged` 시 즉시 반영. 클라이언트 상점에 `PromptPremiumPurchase` 버튼.
- **Premium Payouts 대비 체류 설계**: 오프라인 보상(재방문 유도), 일일 출석(Phase 6), 공연 쿨다운·건설 시간(세션 목표), 리버스 루프.

### 연습생·공연 (Phase 5)

오리지널 연습생 11명(`src/shared/Trainees/Catalog.luau`). 이름은 일반 명사로 만든 창작 캐릭터이고, 외형은 서버가 도형으로 만든다.

**뽑기 확률 (예시 데이터 — 게임 안 확률표에 그대로 공개)**

| 등급 | 파워 | 팬 뽑기 | 행운 뽑기(유료) | 연습생 |
| --- | --- | --- | --- | --- |
| 일반 | 1 | 70% (각 17.5%) | 0% | 도토리, 말랑, 보리, 콩이 |
| 희귀 | 3 | 24% (각 8%) | 70% (각 23.33%) | 새벽별, 파랑새, 햇살 |
| 영웅 | 8 | 5% (각 2.5%) | 25% (각 12.5%) | 별똥별, 노을빛 |
| 전설 | 20 | 1% (각 0.5%) | 5% (각 2.5%) | 오로라, 혜성 |

- 팬 뽑기 가격: 현재 초당 팬 × 120초 (최소 200 팬). 중복은 레벨 업 재료(최대 Lv.5, 레벨당 파워 +50%).
- 확률표 뷰 모델 `Trainees/OddsView` 를 상점·연습생 창이 그대로 그린다. 통계 테스트(2만 회)로 공개 확률과 실제 뽑기 분포가 일치하는지 검증.
- 공연: 라인업 최대 5명, 쿨다운 60초. 보상 = (초당 팬 × 30 + 50) × (1 + 0.1 × 라인업 파워) × 무대 단계 × 외부 보너스(합동 공연).

### UI (Phase 6)

모든 UI 는 `src/client` 에서 코드로 만든다(외부 에셋 없음). 문자열은 `Locale/Strings` (ko/en, `LocalizationService.RobloxLocaleId` 로 선택).

| 화면 | 내용 |
| --- | --- |
| HUD(상단) | 팬, 초당 팬, 배수, 리버스 횟수, 수집기 게이지 + 수집 버튼, 건설 타이머 |
| 하단 버튼 바 | 상점 · 연습생 · 공연(쿨다운 표시) · 출석 · 리버스 · 정보 |
| 상점 | 게임 패스 3, 개발자 상품 4, Premium 버튼, **행운 뽑기 확률표** |
| 연습생 | 팬 뽑기(가격 표시), 보유 연습생 + 라인업 토글(최대 5), **팬 뽑기 확률표** |
| 출석 | 7일 보상 미리보기 + 받기 |
| 정보 | 비제휴 고지·안내 (입장 시 8초간 배너로도 표시) |

- 모바일: 버튼 최소 64px(UIScale 하한 0.75 → 실제 48px 이상), `ScreenInsets = DeviceSafeInsets`, 건설·수집은 ProximityPrompt 라 터치·게임패드·키보드 모두 동작.
- 접근성: 고대비 색, 등급은 색 + 글자 병기, 큰 글씨(`UITextSizeConstraint` 최소 12).
- 뷰 모델(`UI/HudModel`, `Trainees/OddsView`)은 공유 모듈로 분리해 헤드리스 테스트.
- 출석: UTC 자정 기준, 연속 출석 7일 주기(7일차 ×3). 세션 목표: 접속 후 5/15/30/60분에 자동 보너스 — Premium Payouts 체류 시간 확대용.

### 소셜 (Phase 7)

- **합동 공연**: 같은 서버의 친구가 30초 안에 공연했다면 친구 1명당 +10%(최대 3명, +30%). 친구 여부는 입장 시 `IsFriendsWith` 로 한 번 조회해 캐시. 친구가 공연하면 "30초 안에 공연하면 보너스" 알림, HUD 에 현재 보너스 표시.
- **리더보드**: `LeaderboardTotalFans_v1` OrderedDataStore 에 누적 팬(`lifetimeFans`)을 2분마다·퇴장 시 기록(값이 바뀐 경우만). OrderedDataStore 는 정수만 받으므로 `floor(log10(팬) × 1e9) + 1` 로 인코딩(순서 보존, 1e308 까지). 플롯 사이 통로의 양면 보드에 상위 10명 표시.
- **leaderstats**: 플레이어 목록에 팬(축약 문자열)·리버스 횟수.

### 보안 (Phase 8)

모든 클라이언트 → 서버 요청은 `NetService.on` → `Lib/RemoteGuard` 를 거친다.

1. **레이트 리밋**: 원격별 토큰 버킷(`Security/RateLimiter`). 규칙은 `Net/Remotes.Rules` (예: Purchase 순간 5회·초당 2회, Rebirth 순간 2회·5초당 1회).
2. **인자 검증**: `Security/Validate` — 허용 목록(건물 id·연습생 id), 문자열 길이, 연속 배열·최대 길이, 남는 인자 거부. 통과한 **정리된 값**만 핸들러에 전달.
3. **오류 격리**: 핸들러 예외는 pcall 로 잡아 기록.
4. **남용 차단**: 60초 안에 위반 60회면 킥. 레이트 리밋 알림은 3초에 한 번만.
5. 규칙이 없는 원격은 등록 자체가 실패(assert). 서버 → 클라이언트 원격을 클라이언트가 쏘면 위반으로 기록.

## 밸런스 (Phase 3 시뮬레이션, 예시 데이터)

`lune run scripts/balance.luau [초]` 가 `tests/sim/BalanceSim.luau` 로 신규 유저의 첫 세션을 1초 단위로 재생해 아래 표를 만든다.
같은 목표를 `tests/specs/Balance.spec.luau` 가 CI 에서 검사한다(목표를 벗어나면 실패).

**가정한 신규 유저**: 10초마다 수집, 살 수 있는 가장 싼 건물을 바로 구매, 첫 연습생(무료) 뽑기 후 쿨다운마다 공연, 1일차 출석 수령, 세션 목표 자동 지급. 게임 패스·Premium·리버스·합동 공연 없음(배수 1).

**첫 10분 목표 (`BalanceSim.TARGETS`)**: 첫 구매 20초 이내 · 10분 안 구매 8회 이상 · 구매 간격 최대 90초 · 소극장 완공 3~6분 · 첫 공연 3분 이내 · 드로퍼/배수 건물 회수 시간 10분 이하.

**Phase 3 에서 바꾼 수치**

| 항목 | 이전 | 이후 | 이유 |
| --- | --- | --- | --- |
| 스피커/거울/댄스/소극장 비용 | 60/150/300/1,000 | 75/200/450/1,200 | 첫 2분에 구매가 몰리던 것 완화 |
| 소극장 건설 시간 | 30초 | 20초 | 소극장 직후 구매 공백 축소 |
| 응원봉/LED/티켓/음향 비용 | 2.5K/6K/15K/40K | 1.5K/3.5K/7K/18K | 6~10분 구매 공백(최대 150초) 해소 |
| 응원 현수막(신규, 2단계 드로퍼) | — | 32K, 2초당 150 | 8~12분 사이 목표 추가 |
| 공연 무대 배수 | 단계 그대로(×1~×5) | 1 + 0.25×(단계−1) (×1~×2) | 후반 공연 수입이 생산의 2.5배였음 |
| 공연 기본 보너스 | 50 | 20 | 초반 공연이 생산을 압도 |
| 첫 연습생 뽑기 | 200 팬 | 무료 | 첫 공연이 5분 → 즉시 (튜토리얼 3단계와 연결) |
| 콘서트홀 비용 | 120K | 80K | 튜토리얼 보상(Phase 4) 반영 후 9~10분 공백 해소 |

#### 첫 10분 진행 곡선 (분 단위)

| 분 | 초당 팬 | 누적 팬 | 구매 수 | 무대 단계 |
| --- | --- | --- | --- | --- |
| 1 | 3.7 | 346 | 3 | 1 |
| 2 | 11.2 | 766 | 4 | 1 |
| 3 | 11.2 | 1.83K | 4 | 1 |
| 4 | 11.2 | 2.9K | 5 | 2 |
| 5 | 52 | 9.4K | 7 | 2 |
| 6 | 150 | 15.6K | 8 | 2 |
| 7 | 150 | 30.9K | 8 | 2 |
| 8 | 263 | 52.7K | 9 | 2 |
| 9 | 632 | 97.8K | 10 | 2 |
| 10 | 632 | 161K | 11 | 2 |

#### 구매 타임라인 (첫 10분)

| 시각 | 건물 | 비용 | 구매 후 초당 팬 |
| --- | --- | --- | --- |
| 0:01 | `conveyor_basic` | 25 | 0.6 |
| 0:01 | `dropper_speaker` | 75 | 2.5 |
| 0:50 | `upgrade_mirror` | 200 | 3.7 |
| 2:00 | `dropper_dance` | 450 | 11.2 |
| 3:02 | `stage_small_theater` | 1.2K | 11.2 |
| 4:10 | `dropper_lightstick` | 1.5K | 34.6 |
| 5:00 | `conveyor_led` | 3.5K | 52 |
| 5:50 | `dropper_ticket` | 7K | 150 |
| 7:02 | `upgrade_sound` | 18K | 263 |
| 8:10 | `dropper_banner` | 32K | 632 |
| 9:40 | `stage_concert_hall` | 80K | 632 |

#### 수익/업그레이드 비용 표 (배수 1 기준)

| 단계 | 건물 | 종류 | 비용 | 구매 후 초당 팬 | 증가분 | 회수 시간 | 모으는 시간 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `conveyor_basic` | conveyor | 25 | 0.6 | 0.1 | 3:20 | 0:50 |
| 1 | `dropper_speaker` | dropper | 75 | 2.5 | 1.8 | 0:40 | 2:00 |
| 1 | `upgrade_mirror` | upgrade | 200 | 3.7 | 1.2 | 2:40 | 1:20 |
| 1 | `dropper_dance` | dropper | 450 | 11.2 | 7.5 | 1:00 | 2:00 |
| 2 | `stage_small_theater` | stage | 1.2K | 11.2 | 0 | - | 1:46 |
| 2 | `dropper_lightstick` | dropper | 1.5K | 34.6 | 23.4 | 1:04 | 2:13 |
| 2 | `conveyor_led` | conveyor | 3.5K | 52 | 17.3 | 3:21 | 1:40 |
| 2 | `dropper_ticket` | dropper | 7K | 150 | 98.4 | 1:11 | 2:14 |
| 2 | `upgrade_sound` | upgrade | 18K | 263 | 112 | 2:39 | 1:59 |
| 2 | `dropper_banner` | dropper | 32K | 632 | 369 | 1:26 | 2:01 |
| 3 | `stage_concert_hall` | stage | 80K | 632 | 0 | - | 2:06 |
| 3 | `dropper_fanclub` | dropper | 300K | 2.1K | 1.47K | 3:23 | 7:54 |
| 3 | `conveyor_moving` | conveyor | 750K | 3.69K | 1.58K | 7:54 | 5:55 |
| 3 | `dropper_broadcast` | dropper | 2M | 14.4K | 10.7K | 3:05 | 9:01 |
| 3 | `upgrade_hologram` | upgrade | 5M | 28.9K | 14.4K | 5:45 | 5:45 |
| 4 | `stage_arena` | stage | 15M | 28.9K | 0 | - | 8:38 |
| 4 | `dropper_goods` | dropper | 40M | 287K | 258K | 2:34 | 23:03 |
| 4 | `conveyor_skyway` | conveyor | 100M | 574K | 287K | 5:48 | 5:48 |
| 4 | `dropper_worldtour` | dropper | 300M | 3.15M | 2.58M | 1:56 | 8:42 |
| 4 | `upgrade_fireworks` | upgrade | 800M | 7.89M | 4.73M | 2:48 | 4:13 |
| 5 | `stage_dome` | stage | 2.5B | 7.89M | 0 | - | 5:16 |
| 5 | `dropper_dome_screen` | dropper | 6B | 94M | 86.1M | 1:09 | 12:39 |
| 5 | `upgrade_encore` | upgrade | 20B | 282M | 188M | 1:46 | 3:32 |

무대 완공 시각(10800초 시뮬레이션): 2단계 3:22, 3단계 11:40, 4단계 33:02, 5단계 58:02
첫 구매 0:01 · 첫 연습생 0:01 · 첫 공연 0:01 · 10분 수입 비중: 생산 104K / 공연 53.1K / 세션 목표 4.16K / 출석 100 / 튜토리얼 100

## 익스플로잇 체크리스트

| 위협 | 대응 | 상태 |
| --- | --- | --- |
| 클라이언트가 재화·건물·연습생 값을 바꿈 | 모든 상태는 서버 프로필에만 존재, 클라이언트는 스냅샷 수신만 | ✅ |
| 원격 인자 조작(없는 건물 id, 거대한 테이블, NaN) | 허용 목록·타입·길이 검증, 남는 인자 거부 | ✅ |
| 원격 스팸(자동 클릭) | 원격별 토큰 버킷 + 위반 누적 킥 | ✅ |
| 다른 사람 플롯의 버튼 누르기 | 프롬프트 핸들러가 플롯 주인·서버 거리(20 스터드) 확인 | ✅ |
| 개발자 상품 중복 지급 / 지급 누락 | PurchaseId 기록, 사본 지급 후 커밋, 저장 실패 시 NotProcessedYet | ✅ |
| ProcessReceipt 덮어쓰기 | 한 곳에서 한 번만 대입(assert) | ✅ |
| 여러 서버 동시 접속으로 아이템 복제 | 세션 락(UpdateAsync), 락 상실 시 쓰기 중단·킥 | ✅ |
| 게임 패스 위조 | 보유 여부는 서버가 `UserOwnsGamePassAsync` 로만 판단 | ✅ |
| 뽑기 결과 조작 | 서버 `Random` 으로만 뽑기, 클라이언트는 결과 표시만 | ✅ |
| 리더보드 조작 | 서버가 프로필 값만 기록 | ✅ |
| 쿨다운 우회(공연·출석) | 서버 시간(`os.time`) 기준 판정 | ✅ |
| 서버가 클라이언트 응답 대기(RemoteFunction 악용) | RemoteFunction 미사용 | ✅ |
| 이동 속도·텔레포트 핵 | Roblox 기본(클라이언트 이동 권한). 경제가 위치에 의존하지 않아 영향 작음 | ⚠️ 범위 밖 |
| 재화 오버플로·NaN 저장 | `bank()` 가 NaN·무한·음수 무시, 로드 시 숫자 필드 정리 | ✅ |

## 수익 구조 (예시 데이터 — Phase 5 정리)

원칙: **편의·외형만 판매**. 팬(재화) 판매·생산 배수·능력치·유료(로벅스) 뽑기는 없다. 가격이 정해지지 않은 상품은 상점에 `(예시)` 라벨로 표시되고, ID 가 `0` 이면 구매 버튼이 비활성화된다.

| 구분 | 키 | 이름 | 분류 | 가격(예시) | 효과 |
| --- | --- | --- | --- | --- | --- |
| 게임 패스 | `auto_collect` | 자동 수집 | 편의 | 149 R$ | 수집기에 들르지 않아도 바로 입금 (생산량 동일) |
| 게임 패스 | `vip_lights` | VIP 골드 조명 | 외형 | 99 R$ | 무대 배경 골드 조명 꾸미기 |
| 게임 패스 | `neon_pack` | 네온 조명 팩 | 외형 | 129 R$ | 네온 조명 3종(블루·그린·바이올렛) |
| 개발자 상품 | `build_boost` | 즉시 건설 | 편의 | 25 R$ | 건설 중인 무대 즉시 완공. 건설 중이 아니면 즉시 건설권으로 보관 → 다음 무대에 자동 사용 |
| 개발자 상품 | `cheer_fireworks` | 응원 불꽃놀이 | 외형 | 15 R$ | 내 무대 위 불꽃놀이 연출 1회(모두에게 보임) |
| Premium | — | Roblox Premium | 편의·외형 | Roblox 가격 | 수집기 보관 한도 2배 + 오로라 조명 꾸미기 |
| 무료 | — | 친구 초대 보너스 | 외형 | — | 초대한 사람·초대받은 사람 모두 우정 응원봉 조명 |

**Phase 5 에서 없앤 것**: 팬 2배 패스(`double_fans`, 생산 배수), 팬 묶음 소/대(`fans_small`·`fans_large`, 재화 판매), 행운 연습생 뽑기(`lucky_draw`, 유료 뽑기), Premium +10% 팬(생산 배수). 연습생 뽑기는 게임 안에서 번 팬으로만 하며 확률은 연습생 창에 공개한다.

**ProcessReceipt 멱등 처리**: `Lib/ReceiptProcessor` + 순수 지급 함수 `Monetization/Grants`. 같은 `PurchaseId` 반복·저장 실패 후 재시도·동시 처리·지급 함수 양보·알 수 없는 상품 모두 테스트(`ReceiptProcessor.spec`, `MonetizationPolicy.spec`, `DataSafety.spec`).

## 출시 체크리스트

코드는 업로드·publish 를 하지 않는다. 아래는 제환이 Studio·Creator Hub 에서 직접 할 일이다.

1. **계정·도구**: Roblox 계정 이메일 인증 → Roblox Studio 설치 → Studio 에 Rojo 플러그인 설치 → 이 폴더에서 `rokit install` 후 `rojo serve`, Studio 플러그인에서 Connect.
2. **Place 생성·게시**: 새 Place(Baseplate 의 기본 파트는 삭제해도 됨) → File > Publish to Roblox. 공개 범위 설정, **연령 등급 설문(Maturity / Content Maturity)** 작성.
3. **수익화 상품 생성**: Creator Hub > 해당 경험 > Monetization 에서
   - 게임 패스 3개(`double_fans`, `auto_collect`, `vip_skin`) 생성·판매 활성화
   - 개발자 상품 4개(`fans_small`, `fans_large`, `build_boost`, `lucky_draw`) 생성
   - 발급된 ID 를 `src/shared/Monetization/Config.luau` 의 `id = 0` 자리에 입력(`TODO(제환)` 검색). 가격은 위 가격표(예시)를 참고해 확정.
4. **Game Settings**
   - Security: **Enable Studio Access to API Services** 켜기(DataStore — Studio 테스트용)
   - Avatar: **R15 전용** (DevEx 상향 환율 자격 대비)
   - Places: 서버 최대 인원 **8명** (`PlotLayout.SLOT_COUNT` 와 일치)
5. **아이콘·썸네일**: 오리지널 아트로 제작해 업로드(실존 인물·로고·타 IP 금지). 설명에 비제휴 고지 문구 포함.
6. **DevEx 준비**: 만 13세 이상, Earned Robux 30,000 이상, 인증된 이메일, 실명, 세금 서류(W-8BEN 등), DevEx 포털 초대 수락. 신분증 인증은 Settings > Account Info.
   - 미국 18+ 상향 환율(0.0054) 자격 대비: Avatar R15 전용 설정 확인.
7. **출시 전 점검**: Studio Play(Start Server + 2 Players)로 플롯 배정·구매·수집·뽑기·공연·출석 확인, Test Purchase 로 게임 패스·상품 지급 확인(중복 지급 없는지), 모바일 에뮬레이터로 버튼 크기 확인.

## Open questions

판단이 필요했던 부분은 아래처럼 가정하고 진행했다. 바꾸고 싶으면 알려 주면 된다.

1. **브랜치**: 브리프는 `feat/roblox-stage-tycoon` 을 지정했지만, 이 작업 세션은 `claude/roblox-stage-tycoon-4ya5wj` 브랜치로만 push 하도록 설정되어 있어 그 브랜치에 커밋·push 했다. 필요하면 같은 커밋을 `feat/roblox-stage-tycoon` 로 옮기면 된다.
2. **ProfileStore 대신 자체 `SessionStore`**: 같은 원리(세션 락·락 상실 감지)를 최소 구현하고 목으로 테스트했다. Wally 의존성을 줄이기 위한 선택. ProfileStore 로 바꿀 경우 `PlayerDataService` 만 교체하면 된다.
3. **TestEZ 실행**: 실제 TestEZ 0.4.1 을 `tests/vendor/testez` 에 그대로 두고, Lune 에서 가상 DataModel(`tests/lib/VirtualGame.luau`)로 instance 방식 `require` 를 흉내 내 실행한다. Studio 에서는 `test.project.json` + Wally 의 TestEZ 로도 같은 스펙을 돌릴 수 있다.
4. **Selene std**: 이 작업 환경에서는 Roblox API 덤프를 받을 수 없어 `selene generate-roblox-std` 대신 `roblox_lite.yml`(selene 기본 roblox_base + `game`/`Enum` 등 any 처리)을 저장소에 넣었다. 네트워크가 되는 곳에서는 `std = "roblox+testez"` 로 바꾸면 더 엄격한 검사가 된다.
5. **타입 검사**: `luau-lsp`/`luau-analyze` 를 이 환경에 설치할 수 없어 `--!strict` 타입 검사는 CI 에 넣지 못했다. Studio 스크립트 분석 창 또는 luau-lsp 로 한 번 확인 필요.
6. **Roblox 런타임 코드 검증 범위**: Services·클라이언트 UI 는 헤드리스로 실행할 수 없어 코드 리뷰와 빌드(`rojo build`)까지만 확인했다. Studio 플레이 테스트가 필요하다.
7. **밸런스 수치**: 건물 가격·리버스·뽑기 확률·보상 계산식은 모두 예시 데이터. 탐욕적 구매 시뮬레이션 기준 소극장 ≈7분, 콘서트홀 ≈32분, 아레나 ≈87분, 돔 ≈2시간 20분(배수 없이, 계속 수집할 때).
8. **서버 정원 8명**: 플롯 8칸. 늘리려면 `PlotLayout.SLOT_COUNT` 와 Studio 의 Max Players 를 같이 바꾼다.
9. **즉시 건설 상품을 건설 중이 아닐 때 산 경우**: 손해가 없도록 팬 묶음(소)로 대체 지급한다. 상점 버튼은 항상 활성(가격 표시)이라 이 경로가 필요했다.
10. **Premium 혜택 +10%**: 브리프 예시 그대로. 페이투윈을 피하려고 게임 패스(2배)와 곱해지는 정도만 둔다.
11. **합동 공연 판정**: "같은 서버의 Roblox 친구가 30초 안에 공연" 으로 정의했다(파티/그룹 기능 없이 구현 가능한 최소 규칙).
12. **오프라인 보상**: 최대 8시간 × 25%. 재방문 동기와 인플레이션 사이의 임의 값.
13. **firebase.json**: 저장소 루트가 Firebase Hosting `public: "."` 이라 다음 배포 때 게임 소스가 웹에 올라가지 않도록 `ignore` 에 `roblox/**` 를 추가했다(배포는 하지 않음).
14. **CI**: GitHub Actions 워크플로는 추가하지 않고 `scripts/ci.sh` 만 두었다(기존 배포 워크플로와 섞이지 않게). 필요하면 Rokit 설치 후 이 스크립트를 부르는 잡을 추가하면 된다.
15. **알림 중복 제거**: 공연·뽑기 결과는 서버가 결과 이벤트 하나만 보내고 클라이언트가 문구를 한 번 만든다.

## 진행 요약

Phase 1~9(MVP) 완료. 브랜치 `claude/roblox-stage-tycoon-4ya5wj` 에 Phase 별 커밋.

| Phase | 결과 |
| --- | --- |
| 1 | Rokit/Rojo/Wally/Selene/StyLua/Lune 셋업, Lune 에서 실제 TestEZ 헤드리스 실행, `scripts/ci.sh`, 플롯 배정 |
| 2 | 건물 카탈로그(5단계 무대), 드로퍼→컨베이어→수집기 경제, 건설 규칙, 프로시저럴 플롯 렌더 |
| 3 | 세션 락 저장(`SessionStore`), 마이그레이션, 리버스·오프라인 보상 |
| 4 | 게임 패스 캐시, ProcessReceipt 중복 방지(단일 등록), Premium 혜택·멤버십 변경 |
| 5 | 오리지널 연습생 11명, 공개 확률표, 팬/행운 뽑기, 공연 이벤트 |
| 6 | 클라이언트 UI(HUD·상점·연습생·출석·리버스·정보), 모바일 버튼, 출석·세션 목표 |
| 7 | 합동 공연 보너스, OrderedDataStore 리더보드, leaderstats |
| 8 | 원격 인자 검증·레이트 리밋·남용 킥, 익스플로잇 체크리스트 |
| 9 | 셀프 리뷰(아래) 반영, README 마무리 |

**Phase 9 셀프 리뷰에서 고친 것**

- 같은 서버 빠른 재접속 시 이전 세션의 해제 저장과 경합해 데이터가 유실·킥될 수 있던 문제 → 락 주인을 `jobId` 대신 로드마다 새로 발급하는 `sessionId`(GUID)로 판단.
- 마이그레이션 오류 시 락만 잡고 멈추던 문제 → `prepare` 오류를 잡아 락 해제 후 실패 반환, 서비스에서 킥.
- 플레이어가 나간 플롯에 이전 주인의 수집기·버튼·라인업이 남아 다음 주인의 수집 프롬프트가 동작하지 않던 문제 → 해제 시 정리.
- 서비스 시작 전에 이미 들어와 있던 플레이어(Studio 단독 플레이)의 플롯이 렌더되지 않던 문제 → `onPlotClaimed` 가 기존 배정에도 호출.
- 오프라인 보상이 입장 직후 자동 저장과 겹치면 0 이 되던 문제 → 보상 처리 전에는 `lastSeen` 을 덮어쓰지 않음.
- Studio 에서 API 접근이 꺼져 있을 때 45초 재시도 후 킥되던 문제 → 시작 시 읽기 시험 후 메모리 모드.
- 공연·뽑기 알림이 두 번 뜨던 문제, 비활성 버튼(`Interactable=false`)으로 ID 0 상품 구매창 차단, `--!strict` 경고가 날 멤버 접근 정리.
- 초당 팬 0.5 가 "0" 으로 보이던 표시(`Format.rate`), 플롯 사이 공백 낙하(바닥·로비 스폰), 리더보드 1 팬 인코딩 경계.

## 테스트 결과

`./scripts/ci.sh` (2026-10-27 기준)

| 단계 | 결과 |
| --- | --- |
| StyLua 포맷 검사 | 통과 |
| 금지어 검사 | 통과 |
| Selene 린트 (`roblox_lite+testez`) | 0 errors, 0 warnings |
| Lune + TestEZ | **103 passed, 0 failed** (스펙 17개) |
| `rojo build default.project.json` | 성공 (`build/stage-tycoon.rbxl`, 커밋 제외) |

테스트 대상: 플롯 배정, 건물 카탈로그 무결성, 경제(이산/연속 일치, 수집기 상한), 건설 규칙, 숫자 포맷, 문자열 테이블(ko/en 키 일치·금지어), 세션 락(락 충돌·오래된 락 회수·락 상실·재접속·재시도·마이그레이션 오류), 리버스·오프라인·마이그레이션, ProcessReceipt(중복·동시·저장 실패·지급 실패·기록 상한), 게임 패스 캐시, 혜택, 연습생·뽑기(공개 확률 합 100%, 2만 회 분포), 확률표 뷰, 공연, 출석·세션 목표, HUD 뷰 모델, 합동 공연·리더보드, 레이트 리밋·인자 검증·원격 가드.

헤드리스로 실행할 수 없는 부분(Services·클라이언트 UI)은 코드 리뷰와 빌드까지만 확인했다 → Studio 플레이 테스트 필요.

## 사람이 해야 할 일

1. [출시 체크리스트](#출시-체크리스트) 1~7 단계 (계정·Studio·Rojo 연결, Place 게시와 연령 설문, 게임 패스·개발자 상품 생성 후 `Config.luau` ID 입력, API 접근·R15 전용·최대 인원 8, 오리지널 아이콘·썸네일, DevEx 서류).
2. Studio 에서 `Start Server + 2 Players` 플레이 테스트: 플롯 배정, 구매·수집, 뽑기·라인업·공연, 친구 합동 보너스, 출석, 리버스, 재접속 시 데이터 유지·오프라인 보상, Test Purchase 지급(중복 없음).
3. Studio 스크립트 분석(또는 luau-lsp)으로 `--!strict` 타입 경고 확인.
4. 밸런스 수치(가격·확률·보상, 모두 예시 데이터) 확정 후 README 가격표·확률표 갱신.
5. [Open questions](#open-questions) 검토(특히 브랜치 이름, ProfileStore 사용 여부).
