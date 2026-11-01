# 별광맥 항로(가칭) 품질 계획 — QUALITY_PLAN

> StarRoad 게임개발센터 · 브랜치 `feat/roblox-star-route-quality` (기준: `from-hwani-hq/feat-roblox-star-route` `eaa8e65`)
> 공통 엔진 품질판: `feat/roblox-space-collector-quality` `5a4d3b1` 을 Phase 1 에서 **머지**.
> 수치·가격은 모두 **예시 데이터**입니다. 게임 패스·개발자 상품 id 는 계속 `0` 입니다.

## 1. 감사 방법

- C 게임 코드 전체(`src/**` 42개 파일)와 테스트(`tests/**`, `scripts/**`), 공통 엔진에서 C 가 쓰는 파일(Rojo 경로 마운트 26개)을 읽었습니다.
- README 의 이전 폴리싱 요약(Phase 1~7), 밸런스·수익 구조, 결정 목록(13절), Open questions 를 기준으로 "이미 있는 것"과 "비어 있는 것"을 나눴습니다.
- 도구는 `rokit.toml` 과 같은 버전(rojo 7.7.1, selene 0.31.0, stylua 2.3.0, lune 0.11.1, luau-lsp 1.70.0)을 릴리스 파일로 받아 `./scripts/ci.sh` 를 그대로 돌렸습니다.
- 엔진 품질판(A 쪽 Quality Phase 1~10)이 이미 같은 방향(손맛·UI·밸런스·리텐션·수익화·저장·보안·월드)으로 A 를 끌어올렸으므로, **같은 설계(순수 판정 모듈 + 얇은 클라이언트)를 C 에 맞게 옮기는 것**을 기본 방침으로 삼았습니다.

## 2. BEFORE 스냅샷 (기준 커밋 `eaa8e65`, 엔진 머지 전)

| 항목 | 값 |
|---|---|
| C 단위 테스트(Lune + TestEZ) | **181개** 통과 / 실패 0 |
| C 스펙 파일 | **16개** (`tests/specs/*.spec.luau`, Helpers 제외) |
| 스모크 검사 | 13개 |
| 공통 엔진 회귀(A 게임 + 엔진) | 264개 통과 |
| Luau 스크립트 (C src) | **42개 / 8,900줄** (shared/Game 25·4,117 · server 9·2,703 · client 8·2,080) |
| Luau 스크립트 (C tests·scripts) | 22개 / 4,390줄 |
| 공통 엔진 (C 가 함께 씀) | shared/Engine 34개·2,953줄 · server/Engine 8개·1,114줄 |
| 원격(RemoteEvent) | **29개** = 클라이언트→서버 23 + 서버→클라이언트 6 (RemoteFunction 0) |
| 문자열 표 | 552줄(ko + en 같은 키) |
| 프로필 버전 | v3 |
| 밸런스 시뮬레이션 범위 | 첫 15분, "살 것 없음" 가장 긴 구간 보통 4:36 / 느림 3:58 |
| 빌드 결과 검사 | 98개 인스턴스 기대, 누락 0 |

### CI 각 단계 결과 (`./scripts/ci.sh`, 약 19초)

| 단계 | 결과 |
|---|---|
| StyLua 포맷 검사 | ✅ 통과 |
| 금지어 검사(코드·문서 전체, 한·영) | ✅ 0건 |
| 비밀값 검사 | ✅ 0건 |
| Selene 린트 | ✅ 오류·경고 0 |
| luau-lsp `--!strict` 타입 검사 | ✅ 타입 오류 0 |
| Luau 컴파일 검사 | ✅ 실패 0 |
| Lune + TestEZ (C) | ✅ 181 통과 |
| 밸런스 시뮬레이션 | ✅ 두더지호 10:53 (목표 9~12분) |
| 공통 엔진 회귀 (A CI 전체) | ✅ 264 통과 |
| Lune 스모크 | ✅ 13개 |
| Rojo build | ✅ `build/star-route.rbxl` |
| 빌드 결과 검사 | ✅ 누락 0 |

### Phase 1 엔진 머지 직후 (이 브랜치 첫 커밋)

| 항목 | 값 |
|---|---|
| 머지 대상 | `feat/roblox-space-collector-quality` `5a4d3b1` (`git merge --no-ff`, 공통 조상 `d5fd48f`) |
| 텍스트 충돌 | 0건 (C 쪽은 이전 머지 이후 space-collector 를 고치지 않았음) |
| 의미 충돌(머지 후 C 타입 검사 실패) | 2건 → **엔진 쪽을 그대로 두고 C 를 맞춤** (4절) |
| C 테스트 / A 테스트 / 스모크 | ✅ 181 / ✅ 373 / ✅ 13 |
| 빌드 결과 검사 | 99개 인스턴스(`Game/Ui/UiRules` +1), 누락 0 |

### 이미 있는 기능 (새로 만들지 않고 점검·보강 대상)

| 영역 | 기능 | 위치 |
|---|---|---|
| 저장 | 세션 락(UpdateAsync)·재시도·잠금 인계·요청 예산 대기·저장 순간 복사(+ 이번 머지로 재시도 지터) | 엔진 `SessionStore`, `SessionRegistry`, `DataService` |
| 저장 | 버전 스키마 v0→v1→v2→v3 마이그레이션, 손상 필드 복구, 새 버전 데이터 거부 | `Game/Data/ProfileMigrations`, 엔진 `Migrations` |
| 결제 | 멱등 ProcessReceipt(PurchaseId 기록, 끝단 테스트 8개), 패스 캐시, id 0 = 준비 중, 두 번 눌러 결제 | 엔진 `ReceiptProcessor`, `MonetizationService`, `Monetization.spec` |
| 보안 | 모든 원격 레이트 리밋 → 허용 목록 인자 검증 → pcall, 위반 누적 킥, 시세 확인값 | `Remotes.Rules`, 엔진 `RemoteGuard` |
| 보안 | 이동 검사(observeStrict), 신뢰 위치로 정박·채굴·수거·해적 판정 | 엔진 `MovementGuard`, `ShipService` |
| 교역 | 1개마다 시세 이동(차익 차단), 동시 거래 경합 처리 | `Actions.sellItem/buyGood` |
| 해적 | 약탈 상한·신규 보호·안전 구역·반환·보상 상한 | `RaidRules`, `RaidService` |
| 온보딩 | 튜토리얼 7걸음 = 3묶음, 묶음 보상, 건너뛰기, 월드 ▼ 표시, 메뉴 버튼 깜빡임 | 엔진 `StepFlow`, `Config/Tutorial`, `client/Controllers/Tutorial` |
| 리텐션 | 7일 출석(+내일 예고), 오늘의 의뢰 3개, 10분 비행 상자, 오늘의 광맥·수요, 친구 초대 꼬리 빛 | `Config/Daily`, `Menus.daily` |
| 분석 | 온보딩 퍼널 8단계, 세션 길이 퍼널, 경제 이벤트 | 엔진 `MetricsService`, `MetricsLogger` |
| 수익화 | 패스 3·상품 3(예시 가격), 정책 테스트(능력치·확률 판매 금지), 분류 표시 | `Config/Monetization` |
| UI | 한국어+영어 표(키 짝 테스트), 터치 56px 기준, 폰 가로 2줄 메뉴 | `Locale/Strings`, 엔진 `UI/Layout` |
| 확률 | 유료 확률 상품 없음(정책 테스트). 무료 바위 출현 가중치·조각 기대치는 README 6-2 공개 | `Config/Sites`, `Config/Nodes` |

## 3. 감사에서 찾은 빈틈

| # | 영역 | 빈틈 | 근거 |
|---|---|---|---|
| G1 | 손맛 | 사운드 id 16개 전부 빈 문자열 → **무음**. 동작 순간 UI 펀치·숫자 팝업 없음(토스트만) | `Config/Audio`, `Effects.playSound` |
| G2 | 손맛 | 이펙트마다 `Part`+`ParticleEmitter` 생성·삭제(조각 수거 1개마다), 번쩍임마다 `ColorCorrectionEffect` 생성 | `Effects.burst`, `flash` |
| G3 | 버튼 | 못 사는 버튼이 회색+가격만 → 얼마 모자란지·쿨다운·잠김 이유가 안 보임. 상태 판정이 `Menus` 렌더러 안에 흩어짐(테스트 없음) | `Menus.renderers.*` |
| G4 | UI | 대부분 Offset 크기(Hud 25·Menus 17·Laser 12 곳) + UIScale. 터치 기준은 엔진 머지로 48px 가 되었지만 C 화면은 검사 대상이 아님 | `client/Controllers/*` |
| G5 | 문구 | 코드에서 쓰는 문자열 키가 표에 있는지 검사 없음(오타면 키가 그대로 화면에) | `Strings.get` 폴백 |
| G6 | 온보딩 | 화면 버튼(출항·레이저·교역소·업그레이드)을 가리키는 화살표가 없고 안내 문장이 길다(아이 기준 2줄 이상) | `Tutorial.update`, `tut.*` |
| G7 | 밸런스 | 곡선 값이 Upgrades·Ships·Systems·Contracts·Daily 에 흩어짐. 시뮬레이션 15분, "살 것 없음" 4:36 만 측정 — 요구는 15~30분 **할 일 공백 90초**·벽 검사 | `tests/balance/BalanceSim` |
| G8 | 리텐션 | 출석·의뢰가 "오늘" 창 안에만 있음(HUD 에 안 보임), 복귀 안내 창 없음, 튜토리얼 뒤 다음 목표가 사라짐 | `Hud.objectiveText` |
| G9 | 리텐션 | 언어 선택이 저장되지 않음, 공유 `Progress.after` 의 진행 배지(claimMilestones)가 C 에서는 빈 함수(머지로 생김) | `Locale.detect`, `Actions.claimMilestones` |
| G10 | 수익화 | 편의 패스는 자동 항로뿐, Premium 대응 없음, 애매한 상품(크레딧 팩·시세 정보·화물칸 1.5배 — README 13절 2~4번)이 켜진 상태 | `Config/Monetization` |
| G11 | 저장 | 새 필드(복귀 안내·언어·배지 등)를 넣으려면 v4 마이그레이션·손상 데이터 테스트 필요 | `ProfileTemplate` |
| G12 | 보안 | 원격 등록 검사(규칙 없는 원격·죽은 원격) 없음, 규칙 값 상한 검사·퍼징 없음 | `Remotes.Rules` |
| G13 | 월드 | 재질에 Metal·ForceField·Sand·Slate·Ice·Basalt·Glass 섞임(요구: Neon·SmoothPlastic 원시 도형), 정거장·성계 장식이 적음 | `WorldService`, `ShipService`, `MiningService`, `RaidService` |
| G14 | 문서 | Studio 연결 순서(rokit install → rojo serve → Connect) 설명 보강, 아이 테스터용 안내 없음 | README 1-3 |

## 4. Phase 1 엔진 머지 기록

- 방법: `git merge --no-ff origin/feat/roblox-space-collector-quality`(이력 유지). space-collector 브랜치에는 push 하지 않았습니다.
- 텍스트 충돌 0건. 머지 결과의 `roblox/space-collector/` 는 `5a4d3b1` 과 **바이트 단위로 같습니다**.
- 의미 충돌 2건(C 가 공유하는 파일이 A 의 새 Game 모듈을 기대) — 지시대로 **엔진 쪽 기준**, C 를 맞춤:
  1. 공유 `Server/Services/Progress.luau` 가 `Actions.claimMilestones(profile)` 를 부름 → C `Actions` 에 같은 모양의 함수 추가(Phase 1 은 빈 목록, Phase 5 에서 C 배지로 채움).
  2. 공유 `Client/UI/Layout.luau` 가 `Shared.Game.Ui.UiRules` 를 require → C 에 `src/shared/Game/Ui/UiRules.luau`(같은 규칙, 터치 48px·글자 14px) 추가.
- 공유 `MonetizationService` 의 새 알림 키 `shop.disabled` 를 C 문자열 표(ko/en)에 추가.
- 엔진 동작 변화가 C 에 주는 영향: SessionStore 재시도 **지터**(선택 옵션, DataService 가 켬), 공유 UI 의 **글자 최소 14px**·터치 48px(최소 배율 0.86), 토스트 위치 Scale(화면 42%). 모두 C 테스트 181·스모크 13 그대로 통과.

## 5. Phase 별 개선 목록

| Phase | 할 일 | 새 스펙 |
|---|---|---|
| 2 손맛 | `Config/Juice`(펀치·팝업·파티클·사운드), Roblox 기본 내장 소리(`rbxasset://sounds/…`)+피치 화음, `Game/Ui/ButtonState`(가능/부족/쿨다운/최고/잠김 → 색+글자), `Game/Ui/Feedback`(크레딧 팝업·채굴 판정 팝업·펀치 곡선), 파티클·팝업 풀(G1~G3) | `Feel.spec` |
| 3 UI | `UiRules` 로 C 화면 검사(터치 48·글자 14·화면 4종), HUD·메뉴 Scale 기반 UDim2, `tests/check_strings.luau`(코드 키 = ko/en 표), `Game/Ui/Onboarding`(걸음 → 짧은 문장·가리킬 버튼) + 화면 화살표·하이라이트(G4~G6) | `UiOnboarding.spec`, 스모크 +1 |
| 4 밸런스 | `Config/Progression`(비용·수입·난이도 곡선 모음), 시뮬 30분 + "할 일" 공백 ≤ 90초·벽 배수 검사, 값 조정(G7) | `Curves.spec`, `Balance.spec` 확장 |
| 5 리텐션 | HUD 오늘 패널(출석 + 의뢰 3개), 복귀 안내 창, `Game/NextGoal`(다음 목표 항상 표시), C 진행 배지(G8·G9) | `Return.spec` |
| 6 수익화 | 편의 패스(자동 판매 정거장 도착), VIP 도색, Premium 전용 외형·편의, `enabled` 플래그(애매한 상품 기본 끔), 결정 목록(G10) | `Shop.spec` |
| 7 저장 | v4 마이그레이션(새 필드), 손상 데이터·v0~v3→v4 테스트, 재시도·락 재점검(G11) | `SaveSafety.spec` |
| 8 성능·보안 | 새 원격 규칙·검증, `tests/check_remotes.luau`, 규칙 상한·퍼징, 루프 비용 점검, 인스턴스 재사용(G2·G12) | `Hardening.spec` |
| 9 월드 | 원시 도형(Part·Wedge·Cylinder, Neon·SmoothPlastic)만으로 정거장·성계 장식·조명 보강, `Game/WorldLayout`(배치 순수 계산), 스모크 재질·모양 검사(G13) | `World.spec`, 스모크 +1 |
| 10 마무리 | 전체 CI, README(Rojo 빌드·Studio 연결 순서), `TEST_GUIDE_KO.md`, 이 문서 AFTER 표(G14) | — |

## 6. 원칙(모든 Phase 공통)

- 순수 로직은 `src/shared` (Lune 헤드리스 테스트), 서비스·클라이언트는 얇게.
- 공통 엔진(`space-collector/src/shared/Engine`, `src/server/Engine`, C 가 마운트하는 공유 파일)은 **추가만**: 기존 함수 이름·인자·결과를 바꾸지 않고, 바꾸면 README 엔진 영향 절에 두 게임 테스트 결과와 함께 적습니다.
- 이 브랜치에서는 `roblox/star-route/` 와 공통 엔진 파일만 고칩니다(A 의 Game 규칙·A 화면은 건드리지 않음).
- 페이투윈·유료 가챠 금지, 결제 id 0 + "예시 데이터" 표시 유지, publish·PR·main push 없음.
- 금지어 검사·strict 타입·기존 테스트는 Phase 마다 전부 통과시킵니다.

---

## 7. AFTER (Quality Phase 10, 2026-11-01)

### 7-1. 전후 숫자 비교

| 항목 | BEFORE (`eaa8e65`) | AFTER | 차이 |
|---|---|---|---|
| C 단위 테스트 | 181 | **298** | +117 |
| C 스펙 파일 | 16 | **24** | +8 (Feel·UiOnboarding·Curves·Return·Shop·SaveSafety·Hardening·World) |
| 스모크 검사 | 13 | **17** | +4 (화면 4종 터치/글자/Scale·코치 화살표·연출 풀·재질/모양) |
| 공통 엔진 회귀(A + 엔진) | 264 | **373** | 엔진 품질판 머지 |
| CI 단계 | 12 | **14** | +2 (문자열 키·이펙트 이름 검사, 원격 등록 검사) |
| Luau 스크립트 (C src) | 42개 / 8,900줄 | **53개 / 12,377줄** | +11개 / +3,477줄 |
| 　shared/Game | 25 / 4,117 | 35 / 6,494 | +10 / +2,377 (Juice·Progression·Milestones·NextGoal·Retention·WorldLayout·Ui 5개) |
| 　server | 9 / 2,703 | 9 / 2,803 | +100 (얇게 유지) |
| 　client | 8 / 2,080 | 9 / 3,080 | +1 / +1,000 (Today, 연출·코치·다음 목표) |
| Luau 스크립트 (C tests·scripts) | 22개 / 4,390줄 | **32개 / 6,898줄** | +10개 / +2,508줄 |
| 공통 엔진 (shared/Engine · server/Engine) | 34·2,953 / 8·1,114 | 34·2,953 / 8·1,132 | 머지로 +18(지터). 이 브랜치에서 직접 고친 엔진 파일은 DataService 문구 1개 |
| 원격(RemoteEvent) | 29 (서버행 23 + 클라행 6) | **31** (25 + 6) | +2 (AckWelcome, SetLanguage — 레이트 리밋 + 허용 목록) |
| 문자열 표 줄(ko + en) | 552 | **738** | +186 (코드·공유 엔진이 쓰는 310개 키 모두 존재) |
| 프로필 버전 | v3 | **v4** | milestones·welcome·settings·sessions.previousAt |
| 밸런스 시뮬레이션 범위 | 첫 15분 | **첫 30분**(노을 성계 워프 포함) | — |
| 가장 긴 공백 지표 | "살 것 없음" 4:36 / 3:58 (15분) | **"할 일 없음" 1:04 / 1:18 (30분, 최대 1:15 / 1:28, 목표 1:30)** | 더 엄격한 지표로 통과 |
| 다음 구매까지 가장 긴 기다림(30분) | (측정 안 함, 조정 전 30분 시뮬 8분 넘음) | 4:56 / 6:19 (목표 5:00 / 6:30) | 신규 |
| 벽 배수(30분) | (측정 안 함) | 2.08 / 2.11 (목표 3배, 어느 시드도 3.5 이하) | 신규 |
| 첫 15분 이정표(첫 판매·튜토리얼·두더지호) | 0:56 · 1:00 · 10:53 | 0:56 · 1:00 · **11:42** | 목표 9~12분 안 |
| 노을 성계 도착(보통) | (15분 안에 못 감) | **15:44** | 신규 목표 20분 |
| 사운드 | 무음(id 16개 전부 빈칸) | Roblox 기본 내장 소리 5개로 23개 이벤트, 화음·압력 따라 오르는 레이저 충전음 | 외부 음원 0 |
| 이펙트 Instance 생성 | 이펙트마다 Part+Emitter·ColorCorrection 생성·삭제 | 풀 재사용(파티클 6·팝업 6·소리 3/종) | 스모크 검사 |
| 메뉴 다시 그리기 | 상태가 올 때마다 전체 | 창 내용이 바뀔 때만(StateDigest) | — |
| 터치·글자 기준 | 56px(44pt 목표), 글자 하한 없음 | **48px, 글자 14px**(화면 4종 자동 검사) | — |
| 버튼 상태 | 회색 + 가격 | 색 + 글자(가능/모자람 N/쿨다운/최고/잠김 이유/받기) | — |
| 첫 3분 온보딩 | 목표 줄 + ▼ + 메뉴 깜빡임 | + 코치 화살표·말풍선(16자 이하)·버튼 금색 테두리 | — |
| 월드 재질 | Metal·ForceField·Sand·Slate·Basalt·Ice·Glass 섞임 | **Neon·SmoothPlastic 만**(스모크 검사), 성계당 장식 70~110개 | — |
| 결제 상품 | 패스 3·상품 3, 모두 켜짐(id 0) | 패스 4·상품 3 + Premium 혜택, **애매한 3개 기본 끔**, 모두 id 0·예시 데이터 | — |
| 리텐션 UI | "오늘" 창 안에만 | HUD 오늘 패널 · 복귀 안내 창 · 항상 보이는 다음 목표 · 언어 저장 | — |

### 7-2. CI 각 단계 결과 (AFTER, `./scripts/ci.sh`, 약 35초)

| 단계 | 결과 |
|---|---|
| StyLua 포맷 검사 | ✅ |
| 금지어 검사(코드·문서 전체, 이 문서·README·TEST_GUIDE 포함) | ✅ 0건 |
| 비밀값 검사 | ✅ 0건 |
| Selene 린트 | ✅ 오류·경고 0 |
| luau-lsp `--!strict` 타입 검사 | ✅ 타입 오류 0 |
| Luau 컴파일 검사 | ✅ 실패 0 |
| ★문자열 키·이펙트 이름 검사 | ✅ 110개 파일(공유 엔진 포함), 310개 키, 빠진 키 0 · 서버 이펙트 18개 모두 Juice |
| ★원격 등록 검사 | ✅ 서버행 원격 25개, 문제 0 |
| Lune + TestEZ (C) | ✅ 298 통과 |
| 밸런스 시뮬레이션(30분) | ✅ 두더지호 11:42, 할 일 공백 1:04 / 1:18 |
| 공통 엔진 회귀(A CI 전체) | ✅ 373 통과 |
| Lune 스모크 | ✅ 17개 |
| Rojo build | ✅ `build/star-route.rbxl` |
| 빌드 결과 검사 | ✅ 110개 인스턴스, 누락 0 |

### 7-3. Phase 별 결과

| Phase | 커밋 | 결과 |
|---|---|---|
| 1 감사·엔진 머지 | `598a26e` | 이 문서(BEFORE·빈틈 G1~G14·계획), 엔진 품질판 머지(의미 충돌 2건 엔진 기준) |
| 2 손맛 | `adcf9de` | G1·G2·G3 |
| 3 UI | `c6831ea` | G4·G5·G6 |
| 4 밸런스 | `fc79fe4` | G7 (곡선 한곳 모음, 항해 배지, 30분 목표 테스트, 값 조정) |
| 5 리텐션 | `819fbbc` | G8·G9 |
| 6 수익화 | `ebf26dd` | G10 |
| 7 저장 | `92c2af8` | G11 (+ 엔진 킥 문구 두 언어) |
| 8 성능·보안 | `f587f4e` | G12 |
| 9 월드 | `aa1dbcc` | G13 |
| 10 마무리 | (마지막 커밋) | G14 (README Rojo/Studio·결정 목록, TEST_GUIDE_KO.md, 이 표) |

### 7-4. 남은 한계(정직하게)

- **Studio·실기기에서 돌려 보지 못했습니다.** 소리(기본 내장 파일 이름), 팝업·펀치 느낌, 코치 화살표 위치, 화면 겹침(오늘 패널·레이저·게이지), 복귀 창, Premium 판정, Bloom 밝기는 README 9절과 `TEST_GUIDE_KO.md` 로 사람이 확인해야 합니다.
- 밸런스는 단순 모형(비행·채굴 시간 평균)입니다. 특히 "할 일" 공백은 판매를 할 일로 센 정의에 기대고 있고(Open questions 16), 노을 성계의 긴 비행은 바위 깨기 배지로 메웠습니다(배지 빈도 D18).
- 느린 아이의 구매 기다림 최댓값(약 7분)은 중앙값 목표(6:30) 밖의 시드가 있습니다.
- 해적 습격은 시뮬레이션에 넣지 않았습니다(서버마다 시각이 달라서). 신규 보호 20분 동안은 약탈이 없습니다.
- 영어 문구는 원어민 검수 전입니다.
