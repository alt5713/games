# 별가루 청소단(가칭) 품질 계획 — QUALITY_PLAN

> StarRoad 게임개발센터 · 브랜치 `feat/roblox-space-collector-quality` (기준: `from-hwani-hq/feat-roblox-space-collector` `d5fd48f`)
> 수치·가격은 모두 **예시 데이터**입니다. 게임 패스·개발자 상품 id 는 계속 `0` 입니다.

## 1. 감사 방법

- 코드 전체(`src/**` 90개 파일)와 테스트(`tests/**`, `scripts/**`)를 끝까지 읽었습니다.
- README 의 이전 폴리싱 요약(Phase 1~7), 밸런스·수익 구조, 결정 목록, Open questions 를 기준으로 "이미 있는 것"과 "비어 있는 것"을 나눴습니다.
- 도구는 `rokit.toml` 과 같은 버전(rojo 7.7.1, selene 0.31.0, stylua 2.3.0, lune 0.11.1, luau-lsp 1.70.0)을 릴리스 파일로 받아 `./scripts/ci.sh` 를 그대로 돌렸습니다.

## 2. BEFORE 스냅샷 (기준 커밋 `d5fd48f`)

| 항목 | 값 |
|---|---|
| 단위 테스트(Lune + TestEZ) | **264개** 통과 / 실패 0 |
| 스펙 파일 | **22개** (`tests/specs/*.spec.luau`) |
| 스모크 검사 | 12개 |
| Luau 스크립트 (src) | **90개 / 10,806줄** (shared/Engine 34·2,953 · server/Engine 8·1,114 · shared/Game 17·2,174 · server/Services 15·2,642 · client 14·1,850) |
| Luau 스크립트 (tests·scripts, vendor 제외) | 31개 / 5,377줄 |
| 원격(RemoteEvent) | **21개** = 클라이언트→서버 16 + 서버→클라이언트 5 (RemoteFunction 0) |
| 프로필 버전 | v2 |
| 밸런스 시뮬레이션 범위 | 첫 15분, "살 것이 없는 가장 긴 공백" 보통 **3:46** / 느림 2:31 (목표 4:00) |
| 빌드 결과 검사 | 90개 인스턴스 기대, 누락 0 |

### CI 각 단계 결과 (`./scripts/ci.sh`, 약 13초)

| 단계 | 결과 |
|---|---|
| StyLua 포맷 검사 | ✅ 통과 |
| 금지어 검사(코드·문서 전체) | ✅ 0건 |
| 비밀값 검사 | ✅ 0건 |
| Selene 린트 | ✅ 오류·경고 0 |
| luau-lsp `--!strict` 타입 검사 | ✅ 타입 오류 0 |
| Luau 컴파일 검사 | ✅ 실패 0 |
| Lune + TestEZ | ✅ 264 통과 |
| 밸런스 시뮬레이션 | ✅ 토끼호 구입 10:16 (목표 9~12분) |
| Lune 스모크 | ✅ 12개 |
| Rojo build | ✅ `build/space-collector.rbxl` |
| 빌드 결과 검사 | ✅ 누락 0 |

### 이미 있는 기능 (새로 만들지 않고 점검·보강 대상)

| 영역 | 기능 | 위치 |
|---|---|---|
| 저장 | 세션 락(UpdateAsync)·재시도·잠금 인계·요청 예산 대기·저장 순간 복사 | `server/Engine/SessionStore`, `SessionRegistry` |
| 저장 | 버전 스키마 v0→v1→v2 마이그레이션, 손상 필드 복구, 새 버전 데이터 거부 | `Game/Data/ProfileMigrations`, `Engine/Data/Migrations` |
| 결제 | 멱등 ProcessReceipt(PurchaseId 기록), 패스 캐시, id 0 = 준비 중 | `server/Engine/ReceiptProcessor`, `MonetizationService` |
| 보안 | 모든 원격 레이트 리밋 → 허용 목록 인자 검증 → pcall, 위반 누적 킥 | `Remotes.Rules`, `RemoteGuard` |
| 보안 | 이동 검사(순간이동·속도), 신뢰 위치로 판매·흡입 판정 | `MovementGuard`, `ShipService` |
| 온보딩 | 튜토리얼 7단계 = 3묶음, 묶음 보상, 건너뛰기, 월드 표시(▼·Highlight), 메뉴 깜빡임 | `StepFlow`, `Config/Tutorial`, `client/Controllers/Tutorial` |
| 리텐션 | 7일 출석, 오늘의 의뢰 3개, 10분 비행 상자, 별똥별 행성 +25%, 친구 초대 꼬리 빛 | `Rewards/*`, `Config/Daily`, `Menus.daily` |
| 분석 | 온보딩 퍼널 8단계, 세션 길이 퍼널, 경제 이벤트 | `MetricsService`, `MetricsLogger`, `Funnel` |
| 수익화 | 패스 3·상품 3(예시 가격), 정책 테스트(능력치·확률 판매 금지), 2단계 확인 | `Config/Monetization`, `Benefits` |
| UI | 한국어+영어 표(키·자리표시 동기화 테스트), 터치 44pt, 폰 가로 2줄 메뉴 | `Locale/Strings`, `UI/Layout` |
| 확률 | 유료 확률 상품 없음(정책 테스트). 무료 물체 출현 가중치는 README 표에 공개 | `Config/Items`, README 3-3 |

## 3. 감사에서 찾은 빈틈

| # | 영역 | 빈틈 | 근거 |
|---|---|---|---|
| G1 | 손맛 | 사운드 id 가 전부 빈 문자열 → **무음**. 동작 순간 UI 펀치·숫자 팝업 없음(토스트만) | `Config/Audio`, `Effects.play` |
| G2 | 손맛 | 파티클마다 `Part`+`ParticleEmitter` 를 새로 만들고 지움(흡입 1개마다) | `Effects.burst` |
| G3 | 버튼 | "부족" 버튼이 회색+가격만 → 왜 못 사는지(얼마 모자란지)·쿨다운이 안 보임. 상태 판정이 클라이언트 렌더러 안에 흩어짐(테스트 없음) | `Menus.renderers.*` |
| G4 | UI | 대부분 Offset 크기 + UIScale. 터치 기준 44pt(요구 48px), 글자 최소 크기 없음(TextScaled 가 작은 화면에서 아주 작아질 수 있음) | `UI/Layout`, `UI/Make` |
| G5 | 문구 | 코드에서 쓰는 문자열 키가 표에 있는지 검사 없음(오타면 키가 그대로 화면에 나옴) | `Strings.get` 폴백 |
| G6 | 온보딩 | 화면 버튼(흡입·판매·업그레이드 행)을 가리키는 화살표가 없고, 안내 문장이 길다(아이 기준) | `Tutorial.update`, `tut.*` |
| G7 | 밸런스 | 곡선 값이 Upgrades·Ships·Zones·Boss·Daily 에 흩어짐. 시뮬레이션이 15분까지만, "할 일 공백"은 구매만 셈(3:46) — 요구는 15~30분, **90초** | `tests/balance/BalanceSim` |
| G8 | 리텐션 | 출석·의뢰가 "오늘" 창 안에만 있음(HUD 에 안 보임), 복귀 안내 창 없음, 다음 목표가 튜토리얼 뒤엔 의뢰 한 줄뿐 | `Hud.objectiveText` |
| G9 | 리텐션 | 언어 선택이 저장되지 않음(README 질문 8) | `Locale.detect` |
| G10 | 수익화 | 편의 패스는 자동 판매뿐, Premium 대응 없음, 애매한 상품(크레딧 팩·탱크 2배)이 켜진 상태 | `Config/Monetization`, README 질문 3·4 |
| G11 | 저장 | 새 필드(복귀 시각·언어 설정 등)를 넣으려면 v3 마이그레이션·손상 테스트가 필요 | `ProfileTemplate` |
| G12 | 보안 | 새 원격이 생기면 규칙·검증·스펙이 같이 늘어야 함. 규칙 값의 상한(폭주 방지) 검사 없음 | `Remotes.Rules` |
| G13 | 월드 | 재질이 Grass·Glacier·Basalt·Slate·Metal·ForceField 섞임(요구: Neon·SmoothPlastic 원시 도형만), 장식이 언덕·경계등뿐 | `WorldService`, `BossService` |
| G14 | 문서 | Studio 연결 순서(rokit install → rojo serve → Connect), 아이 테스터용 안내 없음 | README 1-3 |

## 4. Phase 별 개선 목록

| Phase | 할 일 | 새 스펙 |
|---|---|---|
| 2 손맛 | `Config/Juice`(펀치·팝업·파티클·사운드 파라미터), Roblox 기본 사운드(`rbxasset://sounds/…`)+피치 변화, `Game/Ui/ButtonState`(가능/부족/쿨다운/최고/잠김 판정 → 색+글자), `Game/Ui/Feedback`(이벤트별 연출·팝업 글자), HUD 크레딧 펀치·"+N" 팝업, 버튼 누름 펀치, 파티클 풀(G1~G3) | `Feel.spec` |
| 3 UI | `Game/Ui/UiRules`(터치 48px·글자 최소 14·Scale 레이아웃 판정, 순수), HUD·메뉴 Scale 기반 UDim2 + 크기 제한, `tests/check_strings.luau`(코드가 쓰는 키 = ko/en 표), `Game/Ui/Onboarding`(단계 → 짧은 문장·가리킬 버튼) + 화면 화살표·하이라이트(G4~G6) | `UiRules.spec`, `Onboarding.spec` |
| 4 밸런스 | `Config/Progression` 에 비용·수입·난이도 곡선 모음, 시뮬 30분 + "할 일" 이벤트(구매·의뢰·묶음 보상·발견·이정표) 공백 ≤ 90초·벽 검사, 값 조정(G7) | `Progression.spec`(곡선), `Balance.spec` 확장 |
| 5 리텐션 | HUD 일일 패널(출석 + 의뢰 3개 진행 막대), 복귀 안내 창(며칠 만에 왔는지·받을 것·다음 목표), `Game/NextGoal`(다음 목표 항상 표시)(G8·G9) | `Retention2.spec` |
| 6 수익화 | 편의 패스(완료 보상 자동 받기), VIP 도색, Premium 전용 꼬리 빛·편의(출석 자동 받기), `enabled` 플래그(애매한 상품 기본 끔), 결정 목록(G10) | `Monetization.spec` 확장 |
| 7 저장 | v3 마이그레이션(`sessions.previousAt`, `settings.language`, `welcome.lastDay`, `stats.goals`), 손상 데이터·v0/v1/v2→v3 테스트, 재시도 점검(G11) | `Persistence.spec`·`Robustness.spec` 확장 |
| 8 성능·보안 | 새 원격(SetLanguage, AckWelcome) 규칙·검증, 규칙 상한 검사, 루프 주기 점검, 파티클·팝업 풀, `Shared/Engine/Util/Pool`(G2·G12) | `Security.spec` 확장 |
| 9 월드 | 원시 도형(Part·Wedge·Cylinder, Neon·SmoothPlastic)만으로 행성 장식·조명 보강, `Game/WorldLayout`(배치 순수 계산), 스모크에서 재질·모양 검사(G13) | `World.spec`, 스모크 +1 |
| 10 마무리 | 전체 CI, README(Rojo 빌드·Studio 연결 순서), `TEST_GUIDE_KO.md`, 이 문서 AFTER 표(G14) | — |

## 5. 원칙(모든 Phase 공통)

- 순수 로직은 `src/shared` (Lune 헤드리스 테스트), 서비스·클라이언트는 얇게.
- 공통 엔진(`src/shared/Engine`, `src/server/Engine`)은 **추가만**: 기존 함수 이름·인자·결과를 바꾸지 않고, 바꾸면 README 엔진 영향 절에 적습니다.
- 페이투윈·유료 가챠 금지, 결제 id 0 + "예시 데이터" 표시 유지, publish·PR·main push 없음.
- 금지어 검사·strict 타입·기존 테스트는 Phase 마다 전부 통과시킵니다.

---

## 6. AFTER (Quality Phase 10, 2026-10-31)

### 6-1. 전후 숫자 비교

| 항목 | BEFORE (`d5fd48f`) | AFTER | 차이 |
|---|---|---|---|
| 단위 테스트 | 264 | **373** | +109 |
| 스펙 파일 | 22 | **30** | +8 (Feel·UiOnboarding·Curves·Return·Shop·SaveSafety·Hardening·World) |
| 스모크 검사 | 12 | **15** | +3 (연출 풀·화면 4개 터치/글자/Scale·재질/모양) |
| CI 단계 | 11 | **13** | +2 (문자열 키 검사, 원격 등록 검사) |
| Luau 스크립트 (src) | 90개 / 10,806줄 | **100개 / 13,799줄** | +10개 / +2,993줄 |
| 　shared/Engine (공통) | 34 / 2,953 | 34 / 2,953 | 0 (바꾸지 않음) |
| 　server/Engine (공통) | 8 / 1,114 | 8 / 1,132 | +18 (SessionStore 선택 jitter) |
| 　shared/Game | 17 / 2,174 | 27 / 4,081 | +10 / +1,907 |
| 　server/Services | 15 / 2,642 | 15 / 2,907 | +265 |
| 　client | 14 / 1,850 | 14 / 2,653 | +803 |
| Luau 스크립트 (tests·scripts, vendor 제외) | 31개 / 5,377줄 | **41개 / 7,650줄** | +10개 / +2,273줄 |
| 원격(RemoteEvent) | 21 (서버행 16 + 클라행 5) | **23** (18 + 5) | +2 (AckWelcome, SetLanguage — 둘 다 레이트 리밋 + 허용 목록) |
| 문자열 표 줄(ko + en) | 320 | **442** | +122 (ko·en 같은 키, 코드가 쓰는 163개 키 모두 존재) |
| 프로필 버전 | v2 | **v3** | milestones·stats.sales·sessions.previousAt·welcome·settings |
| 밸런스 시뮬레이션 범위 | 첫 15분 | **첫 30분** | 행성 이동·반복 거대 잔해·할 일 기록 |
| 가장 긴 공백 지표 | "살 것 없음" 3:46 / 2:31 (목표 4:00) | **"할 일 없음" 0:59 / 1:18 (목표 1:30)** | 더 엄격한 지표로 통과 |
| 다음 구매까지 가장 긴 기다림(30분) | (측정 안 함) | 4:06 / 5:15 (목표 4:30 / 5:30) | 신규 |
| 벽 배수(30분) | (측정 안 함) | 2.45 / 2.10 (목표 3배) | 신규 |
| 첫 15분 이정표(첫 판매·튜토리얼·토끼호) | 0:43 · 0:48 · 10:16 | 0:43 · 0:48 · 10:16 | 그대로(배지는 첫 배 단계에서 크레딧 없음) |
| 사운드 | 무음(id 전부 빈칸) | Roblox 기본 내장 소리 13종 이벤트, 화음·아르페지오 | 외부 음원 0 |
| 이펙트 Instance 생성 | 이펙트마다 Part+Emitter 생성·삭제 | 풀 6개 재사용 | — |
| 메뉴 다시 그리기(흡입 중, 창 열림) | 상태마다(최대 초당 4번) | 그릴 내용이 바뀔 때만 | — |
| 터치·글자 기준 | 44pt, 글자 하한 없음 | **48px, 글자 14px**(화면 4종 자동 검사) | — |
| 월드 재질 | Grass·Glacier·Basalt·Slate·Metal·ForceField·Glass 섞임 | **Neon·SmoothPlastic 만**(스모크 검사), 행성당 장식 30~60개 | — |
| 결제 상품 | 패스 3·상품 3, 모두 켜짐(id 0) | 패스 4·상품 3 + Premium 혜택, **애매한 3개 기본 끔**, 모두 id 0·예시 데이터 | — |

### 6-2. CI 각 단계 결과 (AFTER, `./scripts/ci.sh`, 약 34초)

| 단계 | 결과 |
|---|---|
| StyLua 포맷 검사 | ✅ |
| 금지어 검사(코드·문서 전체, 이 문서·README·TEST_GUIDE 포함) | ✅ 0건 |
| 비밀값 검사 | ✅ 0건 |
| Selene 린트 | ✅ 오류·경고 0 |
| luau-lsp `--!strict` 타입 검사 | ✅ 타입 오류 0 |
| Luau 컴파일 검사 | ✅ 130개 파일, 실패 0 |
| ★문자열 키 검사 | ✅ 99개 파일, 163개 키, 빠진 키 0 |
| ★원격 등록 검사 | ✅ 서버행 원격 18개, 문제 0 |
| Lune + TestEZ | ✅ 373 통과 |
| 밸런스 시뮬레이션(30분) | ✅ 토끼호 10:16, 할 일 공백 0:59 / 1:18 |
| Lune 스모크 | ✅ 15개 |
| Rojo build | ✅ |
| 빌드 결과 검사 | ✅ 100개 인스턴스, 누락 0 |

### 6-3. Phase 별 결과

| Phase | 커밋 | 결과 |
|---|---|---|
| 1 감사 | `40b8ab9` | 이 문서(BEFORE·빈틈 G1~G14·계획) |
| 2 손맛 | `cd4ce0e` | G1·G2·G3 해결 |
| 3 UI | `0072d81` | G4·G5·G6 해결 |
| 4 밸런스 | `8a9a342` | G7 해결(곡선 한곳 모음, 30분 목표 테스트) |
| 5 리텐션 | `9b22f7e` | G8·G9 해결 |
| 6 수익화 | `a45bf64` | G10 해결(결정 대기 플래그, 편의 패스, VIP 도색, Premium) |
| 7 저장 | `b557363` | G11 해결(v3, 손상 복구, 지터) |
| 8 성능·보안 | `09626a6` | G12 해결(원격 검사, 퍼징, 메뉴 다시 그리기) |
| 9 월드 | `9adbe88` | G13 해결 |
| 10 마무리 | (마지막 커밋) | G14 해결(README Rojo/Studio, TEST_GUIDE_KO.md, 이 표) |

### 6-4. 남은 한계(정직하게)

- **Studio·실기기에서 돌려 보지 못했습니다.** 소리(기본 내장 파일 이름), 팝업·펀치 느낌, 화살표 위치, 화면 겹침, 복귀 창, Premium 판정은 README 8-1 과 `TEST_GUIDE_KO.md` 로 사람이 확인해야 합니다.
- C "별광맥 항로" 폴더가 이 브랜치에 없어 `WITH_STAR_ROUTE=1` 검사를 못 했습니다(README 13절: 엔진은 선택 옵션만, 공유 서비스는 새 필드가 없어도 동작).
- 느린 아이의 토끼호 → 서리 항로 기다림(5:15)이 가장 깁니다(README 결정 D8).
- 밸런스 시뮬레이터는 단순 모형입니다. 실제 아이 기록으로 보정이 필요합니다.
