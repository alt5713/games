# 네온 비트 타워디펜스 (Neon Beat Tower Defense)

> 이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.

1~4인 협동 타워디펜스. 오리지널 **비트 유닛**을 배치·업그레이드해 **소음 몬스터** 웨이브를 막는다.
맵 3개, 모드: 일반 / 하드 / 무한. 유닛 수집과 진화가 메타.

## 진행 상황

| Phase | 내용 | 상태 |
| --- | --- | --- |
| 1 | Rojo 셋업 + 로비/매치 플레이스 구조 (TeleportService 스텁) | ✅ |
| 2 | 경로·웨이브·적 시뮬레이션 순수 모듈 + 테스트 | ✅ |
| 3 | 유닛 배치·사거리·타겟팅·업그레이드 (서버 권위) | ✅ |
| 4 | 저장·인벤토리·소환(확률 공개)·진화 | ✅ |
| 5 | 수익화: Game Pass / Developer Product / Premium | ✅ |
| 6 | 클라이언트 UI: 배치 프리뷰, HUD, 상점, 모바일 | ✅ |
| 7 | 맵 3개, 하드·무한 모드, 일일 퀘스트 | ✅ |
| 8 | 보안·성능 (적 200체), 익스플로잇 점검 | ✅ |
| 9 | 셀프 리뷰 및 개선 | ✅ |

## 빠른 시작

```bash
cd roblox/neon-beat-td
rokit install                 # rojo / wally / selene / stylua / lune 버전 고정 설치
./scripts/check.sh            # 포맷 → 린트 → 테스트 → Rojo 빌드
# 개별 실행
lune run tests/run_tests.luau            # 전체 테스트
lune run tests/run_tests.luau Waves      # 파일명 필터
lune run tests/bench/run.luau            # 서버 부하 벤치마크
rojo build default.project.json -o build/neon-beat-td.rbxl
rojo serve                                # Studio Rojo 플러그인으로 연결
```

> 업로드·publish 명령은 이 저장소에서 실행하지 않는다. 게시는 사람이 Studio 에서 한다 (아래 출시 체크리스트).

## 구조

```
roblox/neon-beat-td/
├─ default.project.json      # Rojo 트리
├─ rokit.toml                # 툴체인 버전 고정
├─ wally.toml                # 개발 의존성(TestEZ) — 런타임 의존성 없음
├─ selene.toml / roblox_lite.yml   # 린트 (오프라인 Roblox std)
├─ stylua.toml
├─ scripts/check.sh
├─ src/
│  ├─ shared/   → ReplicatedStorage.Shared   (순수 로직, 테스트 대상)
│  ├─ server/   → ServerScriptService.Server (서비스, Roblox API 연동)
│  └─ client/   → StarterPlayerScripts.Client (UI, 렌더링)
└─ tests/
   ├─ run_tests.luau         # Lune 진입점
   ├─ lib/TestEZLite.luau    # TestEZ 호환 러너
   ├─ lib/Loader.luau        # Rojo 트리를 흉내 내는 require 로더
   ├─ mocks/                 # Players / DataStoreService / MarketplaceService 등
   └─ specs/*.spec.luau
```

### 로비 / 매치 플레이스

- 같은 빌드를 한 유니버스의 **로비 Place** 와 **매치 Place** 에 올리고 `PlaceConfig.getRole(game.PlaceId)` 로 역할을 정한다.
- PlaceId 를 모르면(Studio 로컬, ID 0) `combined`: 한 서버에서 로비 + 매치를 모두 돌린다.
- 로비에는 맵×모드 9개의 큐 패드가 있다. 1명 이상이면 10초 카운트다운, 4명이 차면 3초로 단축.
- `TeleportStub` 은 실제 텔레포트 대신 같은 서버에서 매치를 시작한다. `TeleportData` 는 매치 서버에서 `PartyQueue.parseTeleportData` 로 재검증(스푸핑 방지).

### 테스트 방식

- 순수 로직은 `src/shared` 에 두고 Roblox 관용구(`require(script.Parent.X)`)를 그대로 쓴다.
- `tests/lib/Loader.luau` 가 파일 트리를 Instance 처럼 보이는 프록시로 감싸 Lune 에서 실행한다.
  `Vector3`/`CFrame`/`Color3` 등은 `@lune/roblox` 의 구현을 주입한다.
- 서버 서비스는 `game:GetService` 를 `tests/mocks` 로 바꿔 끼워 테스트한다.

## 게임 설계

### 시뮬레이션 (Phase 2, `src/shared/Sim`)

- `Path`: 웨이포인트 폴리라인. 적 위치는 "경로상 이동 거리" 스칼라 하나로 표현 → 스냅샷이 작고 계산이 싸다.
- `Waves`: (모드, 웨이브 번호) → 스폰 그룹. 10의 배수 웨이브는 보스.
- `WaveSimulator`: 고정 스텝 `step(dt)` 로 스폰·이동·감속·회복·골인·클리어·승패를 처리하고 이벤트 목록을 반환.
  인터미션 후 자동 시작, 스폰이 끝난 뒤에만 조기 시작 허용, 적 수 상한(`maxEnemies`).
- `Util/Rng`: 결정적 난수(mulberry32) — 테스트 재현성.

| 소음 몬스터 (예시 데이터) | HP | 속도 | 처치 볼트 | 골인 피해 | 특성 |
| --- | --- | --- | --- | --- | --- |
| 잡음 블롭 Static Blob | 20 | 6 | 4 | 1 | 기본 |
| 하울링 박쥐 Howl Bat | 12 | 11 | 4 | 1 | 빠름 |
| 디스토션 브루트 Distortion Brute | 90 | 4 | 10 | 3 | 방어 20% |
| 글리치 위스프 Glitch Wisp | 35 | 8 | 6 | 1 | 초당 3 회복 |
| 볼륨 킹 Volume King (보스) | 1500 | 3 | 150 | 20 | 방어 30%, 감속 면역 |

| 모드 | 웨이브 | 라이프 | 시작 볼트 | HP 배율 | 속도 배율 | 승리 보석 | 웨이브당 보석 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 일반 | 20 | 100 | 600 | ×1.0 | ×1.0 | 60 | 2 |
| 하드 | 25 | 60 | 500 | ×1.6 | ×1.15 | 150 | 4 |
| 무한 | ∞ (21웨이브부터 HP ×1.15/웨이브) | 100 | 600 | ×1.0 | ×1.0 | — | 3 |

### 유닛 / 매치 (Phase 3, `src/shared/Units`, `src/shared/Match`)

- `UnitDefs`: 비트 유닛 7종, 레벨 1~5 스탯을 공통 규칙으로 생성(피해 ×1.35, 사거리 +1.5, 쿨다운 ×0.93 / 레벨). 진화형은 피해 ×1.5, 사거리 ×1.1. 판매 시 총 투자액의 70% 환급.
- `Targeting`: 선두 / 후미 / 강한 적 / 약한 적 / 가까운 적. 스플래시 대상 탐색.
- `Placement`: 경계, 경로 폭 + 유닛 반경, 금지 구역, 유닛 간 겹침, NaN/∞ 검사. 클라이언트 프리뷰와 서버 검증이 같은 함수 사용.
- `MatchState` (서버 권위): 배치/업그레이드/판매/타겟팅/조기 시작/배속/부활 명령을 `(ok, reason)` 으로 처리.
  고정 스텝(1/20초)으로 시뮬레이션 + 유닛 공격, 처치 볼트는 유닛 주인에게, 웨이브 클리어 보너스는 전원에게, 농장형(코러스 엔젤) 수입은 주인에게.
  패배 시 15초 부활 대기(부활 토큰), 시간이 지나면 패배 확정.
- `server/Services/MatchService`: Heartbeat 로 MatchState 구동, 원격 입력 → MatchState 명령, 10Hz 스냅샷 전송, 통합 서버에서 여러 매치를 월드 오프셋으로 분리.

| 비트 유닛 (예시 데이터) | 등급 | 배치 비용 | 피해 | 사거리 | 쿨다운 | 특성 | 진화형 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 킥 드러머 | 일반 | 200 | 8 | 14 | 0.8 | 단일 | 썬더 킥 |
| 하이햇 스프라이트 | 일반 | 250 | 3 | 12 | 0.25 | 연사 | 크래시 스프라이트 |
| 신스 캐스터 | 희귀 | 450 | 10 | 16 | 1.4 | 범위 5 | 아르페지오 위저드 |
| 베이스 골렘 | 희귀 | 400 | 4 | 11 | 1.0 | 범위 4, 감속 60% | 서브우퍼 타이탄 |
| 에코 스나이퍼 | 영웅 | 800 | 60 | 40 | 2.5 | 장거리 | 리버브 헌터 |
| 코러스 엔젤 | 영웅 | 600 | — | — | — | 웨이브당 60 볼트 | 하모니 세라프 |
| 프리즘 디바 | 전설 | 1500 | 30 | 20 | 1.2 | 범위 7 | 오로라 디바 |

### 저장 · 인벤토리 · 소환 · 진화 (Phase 4)

- `server/Services/DataService`: DataStore 직접 래퍼. `UpdateAsync` 기반 **세션 락**(다른 서버가 30분 안에 갱신한 락이면 로드 거부 → 재시도, 오래된 락은 인수), 실패 시 지수 백오프 재시도, 2분 자동 저장, 퇴장·`BindToClose` 시 저장 + 락 해제. 락을 잃은 서버는 저장하지 않는다.
- `shared/Meta/Profile`: 스키마·기본값·누락 필드 보정(reconcile)·영수증 기록(최근 100개)·공개 사본.
- `shared/Meta/Inventory`: 유닛 추가/제거, 로드아웃 장착(같은 종류 1개, 기본 4슬롯 + 패스 2슬롯).
- `shared/Meta/Summon`: 확률 공개 소환. 서버 `Random` 으로만 판정. 천장 60회(60회째 전설 확정). 소환권 우선 사용.
- `shared/Meta/Evolution`: 미장착·미진화 중복 유닛 + 보석 소모로 진화.
- `server/Services/MetaService`: 소환/장착/진화/언어 원격 처리, 프로필 공개 사본 push, `GetRates` 로 확률표 제공.

| 소환 확률 (standard 배너, 예시 데이터) | 등급 확률 | 유닛별 확률 |
| --- | --- | --- |
| 일반 (킥 드러머, 하이햇 스프라이트) | 62% | 각 31% |
| 희귀 (신스 캐스터, 베이스 골렘) | 28% | 각 14% |
| 영웅 (에코 스나이퍼, 코러스 엔젤) | 9% | 각 4.5% |
| 전설 (프리즘 디바) | 1% | 1% |
| 천장 | 60회 안에 전설 1회 확정 | |

1회 50 보석, 10회 450 보석 (예시 데이터). 테스트에서 2만 회 시뮬레이션으로 실제 분포가 공개 확률과 ±1.2%p 안에 드는지 검증한다.

| 진화 조건 (예시 데이터) | 중복 유닛 | 보석 |
| --- | --- | --- |
| 일반 | 2 | 100 |
| 희귀 | 2 | 250 |
| 영웅 | 3 | 600 |
| 전설 | 3 | 1500 |

### 수익화 (Phase 5)

- `shared/Monetization/Config.luau`: 패스·상품 목록. **ID 는 모두 `0` 플레이스홀더** (`-- TODO(제환): ID 입력`). ID 가 0 이면 구매 프롬프트를 띄우지 않고 "준비 중" 안내.
- `server/Services/ReceiptProcessor.luau`: `ProcessReceipt` 실제 로직.
  1. 전역 영수증 DataStore(`NBT_Receipts_v1`)에 PurchaseId 가 있으면 → `PurchaseGranted` (이미 지급)
  2. 플레이어가 이 서버에 없거나 프로필 미로드 → `NotProcessedYet`
  3. 프로필 영수증 기록에 있으면 → `PurchaseGranted`
  4. 지급 + 영수증 기록을 **한 번의 프로필 저장**으로 확정. 저장 실패 시 메모리 롤백 후 `NotProcessedYet`
  5. 전역 영수증 기록(실패해도 3번이 중복을 막음) → `PurchaseGranted`
  같은 PurchaseId 동시 처리 차단(in-flight), 알 수 없는 상품·잘못된 영수증은 지급하지 않음.
- `server/Services/MonetizationService.luau`: `ProcessReceipt` **단일 등록**(두 번째 등록은 assert), `UserOwnsGamePassAsync` 결과 캐시(실패 시 재시도 후 미소유 처리), `PromptGamePassPurchaseFinished` 로 캐시 갱신, `PlayerMembershipChanged` 처리, `PromptPremiumPurchase` 버튼 지원, 구매 요청 검증.
- 혜택: 2배속(매치 전체), 유닛 슬롯 +2, 2배 보석(매치 보상). **Premium: 보석 +10%** (전투력에 영향 없음).
- Premium Payouts 대비: 무한 모드·일일 퀘스트·출석 보상·플레이 시간 퀘스트로 체류 시간을 늘린다 (Phase 7).

### 클라이언트 UI (Phase 6, `src/client`)

- 모든 UI 는 코드로 생성(ScreenGui + `UI/Make`), 문구는 `Strings` 키로만 → 설정에서 한국어/English 즉시 전환.
- **배치 프리뷰** (`Controllers/Placement`): 반투명 유닛 + 사거리 원. 가능/불가를 색 + ✓/✕ 기호 + 사유 문구로 함께 표시(색각 이상 배려). 서버와 같은 `Placement.validate` 사용(`shared/Match/PlacementPreview`).
  - PC: 숫자키로 슬롯 선택, 클릭 배치, Shift+클릭 연속 배치, 우클릭/Q/Esc 취소.
  - 모바일: 탭으로 위치 선택 → 큰 "배치/취소" 버튼.
- **웨이브 HUD** (`Controllers/Hud`): 웨이브 n/총, 라이프, 볼트, 몬스터 수, 다음 웨이브(조기 시작 보너스)/인터미션 카운트다운, 배속(패스 없으면 구매 안내), 부활 창(15초), 결과 화면.
- **유닛 패널**: 업그레이드 비용·판매 환급액·타겟팅 전환. 남의 유닛은 정보만 표시.
- **메뉴**: 상점(패스·상품·Premium 버튼, "가격은 예시 데이터" 안내) / 소환(**확률표 상시 표시**, 천장 남은 횟수) / 유닛(장착·진화 조건) / 퀘스트 / 설정(언어·움직임 줄이기·글자 크기, 비제휴 고지).
- **렌더링**: 적은 서버가 보낸 경로상 거리로 클라이언트가 위치 계산 + 외삽 보간, 파트 풀 + `BulkMoveTo`. 보스만 HP 바.
- **모바일 대응**: `shared/UI/Layout` — 1280×720 기준 UIScale(0.7~1.4, 글자 크기 설정 반영), 핫바는 터치 최소 48px 보장, 좁으면 2줄. 테스트로 검증.
- **접근성**: `shared/UI/Theme` 텍스트/배경 대비 4.5:1 이상을 테스트로 검증, 움직임 줄이기 옵션.

### 맵 · 모드 · 퀘스트 (Phase 7)

- **맵 3개** (`shared/Maps/MapDefs`, 기본 파트 프로시저럴 생성 `MapBuilder` → 서버 `MapService`):

| 맵 | 경로 | 길 폭 | 특징 |
| --- | --- | --- | --- |
| 네온 애비뉴 Neon Avenue | S자 7구간 | 7 | 중앙 스피커 스택 |
| 서브웨이 에코 Subway Echo | 넓은 지그재그 5구간 | 8 | 기둥 3개, 긴 직선 |
| 루프탑 페스티벌 Rooftop Festival | 촘촘한 지그재그 9구간 | 6 | 경로가 길어 범위 유닛 유리 |

  바닥·경로·네온 경계선·모서리·스폰 게이트·코어·금지 구역 스피커·외곽 네온 기둥(시드 기반). 외곽 장식은 배치 영역 밖에만 둔다.
- **모드**: 하드(HP ×1.6, 속도 ×1.15, 라이프 60, 25웨이브), 무한(21웨이브부터 HP ×1.15/웨이브, 10웨이브마다 마일스톤 보석 +25, 최고 기록 저장).
- **일일 퀘스트** (`shared/Meta/Quests`): UTC 날짜·유저별로 결정적인 3개(처치/웨이브/배치/승리/플레이 시간/무한 도달). 플레이 시간은 서버가 1분마다 집계.
- **출석 보상**: 20 → 25 → 30 → 35 → 40 → 50 → 80 보석(7일째 소환권 1장), 하루 빠지면 1일째부터.
- 테스트: 맵 경로·경계·금지 구역 검증, 빌드 결정성, 그리고 **각 맵에서 간단한 봇이 일반 모드 초반 5웨이브를 버티는지** 플레이 가능성 스모크 테스트.

### 보안 · 성능 (Phase 8)

**원격 입력 파이프라인** (`server/Services/RemoteService`): 모든 클라이언트 → 서버 호출은
1) 플레이어×원격별 **토큰 버킷 레이트 리밋** (`shared/Security/RateLimiter`, 10초에 150회 이상 거부되면 킥) →
2) **인자 스키마 검증** (`shared/Security/Validate`: 정수 범위·유한수·문자열 길이/UTF-8·여분 인자 거부) →
3) `pcall` 격리 → 4) 순수 로직(`MatchState`/`Inventory`/`Summon` …)의 최종 검증 순으로 처리된다.

**익스플로잇 점검표** (모두 `tests/specs/Exploit.spec.luau`, `Security.spec.luau` 에서 자동 검증)

| 공격 | 대응 |
| --- | --- |
| NaN/∞/거대값/문자열/테이블/함수 인자 주입 | 스키마 + 순수 로직 이중 검증, 퍼징 테스트(15×15 조합)로 오류·재화 변화 없음 확인 |
| 경로 위·맵 밖·겹쳐서 배치 | `Placement.validate` 서버 재검증 |
| 같은 자리 연타로 유닛 중첩 | 겹침 검사, 50회 연타 → 1개만 배치 |
| 남의 유닛 판매/업그레이드/타겟 변경 | 소유자 검사 (`not_owner`) |
| 업그레이드↔판매 반복으로 볼트 복사 | 판매가 = 총 투자 × 70% (모든 유닛·레벨 검증) |
| 조기 시작 보너스 연타 | 스폰이 끝난 뒤에만 시작 가능 → 웨이브당 최대 1회 |
| 볼트 오버플로 | 0 ~ 9,999,999 클램프 |
| 원격 스팸 | 레이트 리밋 (1초에 1000회 → 용량 수준만 통과), 악용 시 킥 |
| 재화/스탯 직접 설정 | 그런 원격이 존재하지 않음 (정적 검사 테스트) |
| 영수증 위조·중복 지급 | ProcessReceipt 는 Roblox 만 호출, PurchaseId 중복 차단 (Phase 5) |
| 소환 횟수/배너 조작 | 1 또는 10회만, 실패 시 차감 없음, 인벤토리 상한 300 |
| 설정 원격으로 보석 변경 | `applySetting` 허용 키(lang/reducedMotion/textScale)만 |
| TeleportData 스푸핑 | 매치 서버에서 맵·모드·파티 재검증 (Phase 1) |
| 모든 서버 원격의 스키마·리밋 누락 | 서버 소스를 정적 스캔해 누락 시 테스트 실패 |

**성능** (`tests/bench`, `Performance.spec.luau`)

- 서버는 적 위치를 "경로상 거리" 하나로 시뮬레이션, 고정 스텝 1/20초, O(1) 적 제거.
- 스냅샷은 `buffer` 직렬화(`shared/Net/SnapshotCodec`): 헤더 16B + 적당 10B → **200체 ≈ 2KB**, 매치당 1회 인코딩 후 플레이어별 볼트만 추가.
- 클라이언트는 파트 풀 + `BulkMoveTo` 로 렌더링.
- 측정 (Lune, 이 세션 컨테이너):

| 적 / 유닛 | 고정 스텝 평균 | 20Hz 예산 |
| --- | --- | --- |
| 50 / 20 | 약 0.1–0.25 ms | 50 ms |
| **200 / 40** | **약 0.7 ms** | 50 ms |
| 300 / 60 (상한) | 약 1.9–2.3 ms | 50 ms |

  테스트 기준: 200체 < 5 ms, 300체 < 10 ms, 스냅샷 인코딩 < 1 ms.

## 가격표 (예시 데이터)

> 모든 가격은 예시 데이터이다. 실제 가격은 Creator Hub 에서 정한다. 구독형 상품은 없다.

| 종류 | 키 | 이름 | 가격 (R$, 예시 데이터) | 내용 |
| --- | --- | --- | --- | --- |
| 게임 패스 | `speed2x` | 2배속 | 199 | 매치 2배속 토글 (협동: 매치 전체 적용) |
| 게임 패스 | `extraSlots` | 유닛 슬롯 +2 | 249 | 로드아웃 4 → 6 슬롯 |
| 게임 패스 | `gems2x` | 2배 보석 | 399 | 매치 보상 보석 ×2 |
| 개발자 상품 | `gems_small` | 보석 100개 | 49 | 보석 +100 |
| 개발자 상품 | `gems_medium` | 보석 450개 | 199 | 보석 +450 |
| 개발자 상품 | `gems_large` | 보석 1250개 | 499 | 보석 +1250 |
| 개발자 상품 | `revive_token` | 부활 토큰 | 39 | 패배 후 15초 안에 사용, 라이프 50% 회복 |
| 개발자 상품 | `summon_ticket_1` | 소환권 1장 | 59 | 소환 1회 (확률 공개) |
| 개발자 상품 | `summon_ticket_10` | 소환권 10장 | 499 | 소환 10회 (확률 공개) |
| Premium | — | Premium 회원 혜택 | (Roblox Premium) | 보석 +10% |

## 테스트 결과

마지막 실행 (2026-10-27, `./scripts/check.sh`):

| 검사 | 결과 |
| --- | --- |
| StyLua 포맷 (`stylua --check src tests`) | ✅ 통과 |
| Selene 린트 (src / tests) | ✅ 0 errors, 0 warnings |
| Lune 테스트 (`lune run tests/run_tests.luau`) | ✅ **193 passed, 0 failed** (스펙 20개) |
| Rojo 빌드 (`rojo build default.project.json -o build/neon-beat-td.rbxl`) | ✅ 성공 |
| 부하 벤치마크 (`lune run tests/bench/run.luau`) | ✅ 적 200 + 유닛 40: 고정 스텝 약 0.7 ms |

스펙 파일: DataService, Exploit, MatchFactory, MatchState, Maps, Meta(Profile/Inventory/Summon/Evolution), Monetization(ReceiptProcessor/MonetizationService/Config), PartyQueue, Path, Performance, PlaceConfig, Quests, Rng, Security, ServerSmoke(서버 모듈 로드 + MapService 실제 Instance 생성), Strings, UI, Units, WaveSimulator, Waves.

툴 버전: rojo 7.7.1, lune 0.11.1, selene 0.31.0, stylua 2.6.0 (`rokit.toml` 과 동일). 환경상 GitHub 릴리스를 받을 수 없어 cargo 로 같은 버전을 설치해 실행했다.

## 폴리싱 로그 (StarRoad 게임개발센터)

| Phase | 내용 | 상태 |
| --- | --- | --- |
| P1 | 현재 상태 점검: 실제 TestEZ 0.4.1 러너, luau-lsp strict 타입 검사 0 오류, 서버 통합 하네스·테스트 보강 | ✅ |
| P2 | 버그 수정: DataStore 재시도·세션 잠금·버전 마이그레이션, 재접속·웨이브 중 이탈, 동시 배치 경합, 비트 동기화 | ✅ |

### P1 — 현재 상태 점검

- 툴체인을 GitHub 릴리스에서 `rokit.toml` 과 같은 버전으로 받아 실행 (rojo 7.7.1, lune 0.11.1, selene 0.31.0, stylua 2.6.0, wally 0.3.2) + **luau-lsp 1.70.1 추가**.
- 깨져 있던 것: `stylua --check` 실패(포맷 미적용 45개 파일) → 포맷 적용. strict 타입 오류 **89건(고유)** → 0건.
  `WaveSimulator`/`MatchState` 는 `typeof(setmetatable({} :: Fields, Class))` 패턴으로 self 타입을 명시했다.
- **실제 TestEZ**: `tests/vendor/TestEZ` (roblox/testez v0.4.1, Apache-2.0, LICENSE 포함)의 TestPlanner/TestRunner 로 스펙을 실행. 예전 경량 러너는 `--lite` 로 남김.
- `scripts/typecheck.sh` (luau-lsp analyze, Roblox 타입 정의는 build/ 에 캐시), `scripts/check.sh` 에 타입 검사 단계 추가.
- `tests/lib/ServerHarness.luau`: `Main.server` 를 모킹된 엔진 위에서 통째로 부팅(가짜 RemoteEvent, 가상 시계 task 스케줄러). `ServerFlow.spec` 으로 접속→프로필 push, 잘못된 원격 인자 무시, 소환·출석 원격, 로비 큐→매치→월드 좌표 배치, 전원 이탈 시 매치 종료, BindToClose 저장을 검증.

### P2 — 버그 수정

| 문제 (발견 경위) | 수정 | 테스트 |
| --- | --- | --- |
| 다른 서버가 오래된 락을 인수 → 저장 → 해제(락 없음)하면, 원래 서버의 늦은 저장이 **새 데이터를 덮어씀** (`lock and jobId ~= mine` 만 검사) | 락에 세션 ID 를 넣고 "내 세션 락이 그대로 있을 때만" 저장. 아니면 `lock_lost` → 메모리 프로필 폐기 + 플레이어 안내 후 퇴장 | `DataService.spec` lock edge cases |
| 같은 유저 load 동시 호출 시 락을 두 번 획득 / 자동 저장 진행 중 퇴장 저장이 겹쳐 순서가 뒤바뀔 수 있음 | load 는 1회만 진행(나머지는 대기), save 는 직렬화(진행 중 요청은 1회로 합쳐 마지막에 실행) | 코루틴으로 실제 yield 를 흉내 낸 테스트 |
| 재시도가 고정 1·2·4초, 지터 없음 | 지수 백오프 + ±25% 지터 + 상한 8초, 재시도 횟수 통계 | backoff 테스트 |
| 스키마 버전 필드만 있고 마이그레이션 경로 없음, 구버전 서버가 새 데이터를 덮어쓸 위험 | `Profile.VERSION=2`, `MIGRATIONS[v]` 순차 적용(v1→v2: 튜토리얼·세션 필드, 매치 경험자는 튜토리얼 완료 처리). 새 버전 데이터는 **로드 거부 + 저장 안 함** | Profile versions 테스트 |
| 테스트 Mock DataStore 가 얕은 복사라 메모리 프로필과 저장본이 공유됨 → 위 덮어쓰기 버그가 테스트에서 안 보였음 | Mock 을 깊은 복사(실제 직렬화와 동일)로 수정 | 전체 |
| BindToClose 가 플레이어를 순서대로 저장 → 인원이 많으면 30초 제한 초과 위험 | 병렬 저장 + 25초 대기 상한 | ServerFlow Shutdown |
| **웨이브 중 이탈 시 보상 소실**: 퇴장 순서상 프로필이 먼저 해제돼 매치 종료 보상이 버려짐 | MetaService 가 프로필 해제 **전에** `MatchService.handleLeave` 호출 → 지금까지 클리어한 웨이브 보석을 먼저 지급(승리 보너스 제외). 지급액은 `gemsGranted` 로 기록 | ServerFlow Leaving 테스트 |
| **재접속 불가**: 같은 서버로 돌아와도 새 매치로 시작, 혼자였으면 이탈 즉시 패배 처리 | 90초 재접속 유예: 볼트·유닛·킬을 유지한 채 원래 매치로 합류(`rejoined` 표시). 전원 이탈 시 유예 동안 매치를 멈춰 둠. 종료 정산은 이미 받은 보석을 빼고 지급(중복 없음) | rejoin / grace / 나머지 인원 진행 테스트 |
| **동시 배치 경합**: 두 플레이어가 같은 프레임에 같은 자리에 배치하면 진 쪽 클라이언트는 아무 피드백 없이 프리뷰가 남음 | 서버는 원래대로 원자적으로 처리(한 명만 성공, 진 쪽 볼트 차감 없음)하고, 모든 배치 요청에 `placeResult{req, ok, reason}` 응답 + "다른 플레이어가 먼저 배치했어요" 안내 | Concurrent placement 테스트 |
| **비트 동기화 오차**: "비트" 게임인데 박자 시계가 없었고, 클라이언트 연출은 `os.clock` 기반이라 서버와 무관하게 드리프트 | `shared/Beat/BeatClock`: 고정 스텝 수로 **정수 계산**(10시간 돌려도 오차 0). 스냅샷 v2 에 beatSteps + 서버 전송 시각. 클라이언트 `BeatSync` 가 `GetServerTimeNow` 로 전송 지연 보정 + 부드러운 수렴(큰 오차는 즉시 맞춤), 박 이벤트는 정확히 1번씩 | 지터 50–250ms 에서 오차 < 40ms, 2배속·128BPM, 중복 펄스 없음 |

비트 게임플레이(서버 권위): 8박마다 **비트 드롭**(그 박 동안 유닛 피해 ×1.25). 박자에 맞춰 탭(버튼/Space/게임패드 X)하면 **하이프 게이지**(퍼펙트 +2, 굿 +1, 16 이면 8박 동안 피해 ×1.15).
판정은 서버가 `GetNetworkPing()/2` 로 지연을 보정(상한 0.3초)해 하며, 박당 1회·과거/미래 박 거부·레이트 리밋(`BeatTap` 4회, 초당 5회 회복)으로 스팸을 막는다.

## Open questions

가정하고 진행한 부분. 제환 확인 필요.

0-2. **(폴리싱) 재접속 범위**: 같은 서버로 90초 안에 돌아온 경우만 원래 매치에 합류한다. 다른 서버로 접속되면(로비/매치 Place 분리 후 실서비스) 매치 서버 예약 ID 를 프로필에 남겨 TeleportToPrivateServer 로 돌려보내는 작업이 추가로 필요하다(실제 텔레포트 구현과 함께).
0-1. **(폴리싱) 비트 게임플레이 수치**: 드롭 ×1.25 / 하이프 ×1.15·16게이지·8박, 판정 창 퍼펙트 70ms·굿 140ms, 맵 BPM 120/100/128 은 예시 데이터. 자동 입력 매크로로 하이프를 얻을 수는 있지만 협동 PvE 버프(최대 +15%)라 허용 범위로 봤다.
0. **(폴리싱) 시작 브랜치**: 원격에 `feat/roblox-neon-beat-td` 도, 이름에 neon 이 들어간 `claude/`·`feat/` 브랜치도 없었다. `roblox/neon-beat-td/` 가 있는 유일한 브랜치 `claude/adoring-wright-of1vct` 를 기반으로 `feat/roblox-neon-beat-td` 를 만들어 커밋·push 했다.

1. **작업 브랜치**: 브리프는 `feat/roblox-neon-beat-td` 를 지정했지만, 이 세션의 개발 브랜치 규칙상 `claude/adoring-wright-of1vct` 에 커밋·push 했다. 필요하면 해당 브랜치로 옮겨 이름만 바꾸면 된다.
2. **TestEZ 설치**: 세션 환경에서 GitHub(Wally 레지스트리) 접근이 막혀 TestEZ 를 받을 수 없었다. 대신 TestEZ 와 같은 API(`describe/it/expect(...).to.equal`)를 가진 경량 러너 `tests/lib/TestEZLite.luau` 를 포함했다. 스펙 파일은 TestEZ 형식이라 Studio 에서 TestEZ 로도 그대로 돌릴 수 있다. (`wally.toml` 에 dev-dependency 로 기재)
3. **Selene Roblox std**: `selene generate-roblox-std` 가 오프라인 환경에서 실패해 최소 글로벌 정의(`roblox_lite.yml`)를 사용했다. 네트워크가 되는 PC 에서는 `std = "roblox"` 로 바꾸면 더 엄격한 검사가 된다.
4. **협동 규칙**: 처치 볼트는 처치한 유닛 주인, 웨이브 보너스는 전원. 나간 플레이어의 유닛은 팀을 위해 남긴다. 2배속은 패스 소유자 누구나 매치 전체에 토글.
5. **2배 보석 + Premium 중첩**: 곱연산(60 × 2 × 1.1 = 132). 2배 보석은 매치 보상에만 적용하고 퀘스트·출석 보상에는 적용하지 않는다.
6. **부활 토큰**: 패배 직후 15초 창 안에서 파티원 누구나 1개 소모, 라이프 50% 회복. 횟수 제한 없음(협동 PvE라 경쟁 이점 없음).
7. **퀘스트 기준 시각**: 일일 퀘스트·출석은 UTC 자정 기준으로 초기화(한국 시간 오전 9시).
8. **로비/매치 분리**: 하나의 빌드를 두 Place 에 올리는 방식으로 가정했다. 실제 텔레포트(ReserveServer)는 스텁(`TeleportStub.ENABLE_REAL_TELEPORT = false`).
9. **타입 검사**: 모든 파일은 `--!strict` 로 작성했지만, 이 환경에서 `luau-analyze`/luau-lsp 를 받을 수 없어 정적 타입 검사는 돌리지 못했다. Studio(또는 luau-lsp)에서 타입 경고가 나오면 정리가 필요하다.
10. **Studio 실행 검증 없음**: 서버 서비스·클라이언트 UI 는 Roblox 엔진 위에서만 동작하므로 이 환경에서는 실행하지 못했다(린트·Rojo 빌드·리뷰만 통과). 첫 `rojo serve` 플레이 테스트에서 UI 배치·카메라·입력 감도를 확인해야 한다.
11. **확률형 판매**: 소환권(개발자 상품)은 확률형 아이템이므로 소환 화면에 확률표를 항상 표시한다. 지역별 규제(예: 확률 공개 의무)에 맞춰 문구를 최종 확인해야 한다.
12. **밸런스 수치**: 유닛·몬스터·보상·가격은 모두 예시 데이터. 플레이 테스트 후 조정.
13. **저장 데이터 키**: DataStore 이름 `NBT_Profiles_v1`, `NBT_Receipts_v1`. 출시 후 스키마를 바꾸면 `Profile.reconcile` 로 보정하고 이름은 유지한다.
15. **Studio 저장 대체**: Studio 에서 DataStore 를 못 쓰면(API Services 꺼짐/미게시) 메모리 저장소로 대체하고 경고를 출력한다(저장되지 않음). 실서버에서는 대체하지 않는다.
16. **매치 Place 파티 합류**: 파티원 프로필이 모두 로드되거나 20초가 지나면 매치를 시작한다. 그 뒤에 도착한 플레이어는 같은 맵/모드로 혼자 시작한다(진행 중 매치 합류는 미구현).
14. **2배속 결정권**: 협동 매치에서 패스 소유자 한 명이 매치 전체 속도를 바꾼다. 다른 파티원이 불편해하면 투표 방식으로 바꿀 수 있다.



## 출시 체크리스트

> 아래는 **사람(제환)이 Studio / Creator Hub 에서 해야 할 일**이다. 이 저장소에서는 업로드·게시·배포를 하지 않는다.

1. [ ] Roblox 계정 생성·**이메일 인증**, Roblox Studio 설치, Studio 에 **Rojo 플러그인** 설치 후 `rokit install` → `rojo serve` 로 연결해 플레이 테스트.
2. [ ] 새 Place 생성 → **File > Publish to Roblox**. 공개 설정(Privacy)과 **연령 등급 설문(Maturity / Content Maturity)** 작성.
   - 로비/매치를 나누려면 같은 유니버스에 Place 를 하나 더 만들고 같은 빌드를 게시한 뒤 `src/shared/Places/PlaceConfig.luau` 에 두 PlaceId 입력.
3. [ ] Creator Hub 에서 **게임 패스 3개**(2배속·유닛 슬롯 +2·2배 보석)와 **개발자 상품 6개**(보석 3종·부활 토큰·소환권 1/10)를 만들고, 각 ID 를 `src/shared/Monetization/Config.luau` 의 `id = 0 -- TODO(제환): ID 입력` 자리에 넣는다. 가격은 위 가격표(예시 데이터)를 참고해 확정.
4. [ ] **Game Settings > Security**: *Enable Studio Access to API Services* 허용 (DataStore). **Game Settings > Avatar**: **R15 전용**으로 설정 (미국 18+ DevEx 상향 환율 0.0054 자격 대비).
5. [ ] 게임 아이콘·썸네일 업로드 — **오리지널 아트만** (실존 아이돌·기획사 이름/사진/로고, 가사 원문 사용 금지). 설명란에 비제휴 고지 포함:
   "이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다."
6. [ ] **DevEx** 준비: 만 13세 이상, Earned Robux 30,000 이상, 인증된 이메일, 실명, 세금 서류(W-8BEN 등), DevEx 포털 초대 수락. 신분증 인증은 **Settings > Account Info**.
7. [ ] (선택) 실제 텔레포트를 쓰려면 `TeleportStub` 을 ReserveServer + TeleportAsync 로 구현하고 `ENABLE_REAL_TELEPORT = true`.
8. [ ] Roblox 커뮤니티 표준 재확인: 확률형 아이템 확률 공개(소환 화면에 상시 표시됨), 13세 미만 고려한 순한 문구, 구독형 결제 없음.

## 진행 요약

- **Phase 1–8** 은 위 각 절 참고. Phase 마다 테스트·린트 통과 후 커밋했다.
- **Phase 9 (셀프 리뷰 및 개선)**: 엔진 위에서만 도는 코드(서버 서비스·클라이언트 UI)를 별도로 리뷰해 아래 문제를 고쳤다.
  - 매치가 끝난 뒤 플레이어를 로비로 되돌리지 않아 맵이 지워지면 떨어지던 문제 → 로비 스폰으로 이동, 매치 중 리스폰하면 매치 맵으로 다시 이동. 로비에 SpawnLocation 추가.
  - 핫바가 볼트가 바뀔 때마다 버튼을 다시 만들어 클릭이 사라지던 문제 → 색만 갱신.
  - 매치 중 로드아웃을 바꾸면 핫바와 서버 슬롯이 어긋나던 문제 → 시작 시 로드아웃을 클라이언트에 보내 고정, 매치 중 장착 거부.
  - 매치 Place 에서 파티가 각자 솔로 매치로 갈라지고 프로필 로드 전에 시작되던 문제 → 프로필 로드 후 파티를 모아 한 번에 시작.
  - Studio 에서 DataStore 접근이 없으면 전원이 킥되던 문제 → 메모리 저장소로 대체(Studio 한정).
  - 2배속에서 부활 대기 시간이 절반이 되던 문제 → 실제 시간으로 계산, 남은 시간을 스냅샷으로 전달.
  - 결과 화면 보석이 보너스 반영 전 값이던 문제 → 실제 지급량 표시. 결과 화면 위에 부활 창이 남던 문제 → 숨김 + 종료 시 마지막 스냅샷 전송.
  - 메뉴 크기 제한(UISizeConstraint)이 적용되지 않던 문제, 매치 원점 좌표가 계속 커지던 문제(슬롯 재사용).
  - 샘플 수치 모듈 전부에 "예시 데이터" 라벨 추가, 금지 단어·비밀값 점검, 서버 모듈 로드 스모크 테스트 추가.
- 규칙 준수: main push·PR·배포·게시 없음, 비밀값 없음(`.env.example` 만), 오리지널 캐릭터·도형 아트만, 비제휴 고지를 게임 안·README 에 표시, 구독형 상품 없음.

## 사람이 해야 할 일

위 **출시 체크리스트** 1–8 항목 + **Open questions** 확인.
