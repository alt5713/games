# 품질 향상 계획 — 네온 비트 타워디펜스 (StarRoad)

> 브랜치 `feat/roblox-neon-beat-td-quality` (기반: `from-hwani-hq/feat-roblox-neon-beat-td`).
> main push · PR · 머지 · Roblox 게시 · 공개 전환 · 실제 결제는 하지 않는다. 상품 ID 는 모두 `0`, 가격은 **예시 데이터**.
> 지표는 `./scripts/metrics.sh` 로 다시 만들 수 있다.

## 1. 감사 (Phase 1)

### BEFORE 스냅샷 (2026-10-31, 기반 커밋 그대로)

| 지표 | 값 |
| --- | --- |
| Luau 스크립트 (src) | 66 (shared 37 · server 14 · client 15), 모두 `--!strict` |
| src 줄 수 | 9,083 |
| 테스트·도구 줄 수 (tests+tools, vendor 제외) | 6,984 |
| 스펙 파일 | 27 |
| 테스트 | **282 passed**, 0 failed, 0 skipped (2.0초) |
| 원격 (클→서 / 서→클 / 함수) | 21 / 4 / 2 — 클→서 21개 모두 스키마 + 레이트 리밋 등록 |
| 문자열 키 (ko = en) | 161 |
| 게임 패스 / 개발자 상품 | 3 / 4 (ID 0 이 아닌 것 0개) |
| 프로필 스키마 | v4 (마이그레이션 v1→v2→v3→v4) |
| 서버 부하 (적 200 + 유닛 40, 고정 스텝 평균) | 0.158 ms (20Hz 예산 50 ms) |

| CI 단계 (`./scripts/check.sh`) | BEFORE |
| --- | --- |
| StyLua 포맷 | ✅ 통과 |
| Selene (src / tests) | ✅ 0 errors, 0 warnings |
| luau-lsp strict 타입 검사 | ✅ 0 errors (66 files) |
| Lune + TestEZ 0.4.1 | ✅ 282 passed |
| 밸런스 기준 (`--check`, 봇 8개) | ✅ 모두 통과 |
| Rojo 빌드 | ✅ 성공 |

### 이미 있는 기능 (새로 만들지 않고 점검·보강)

| 영역 | 있는 것 | 점검 결과 |
| --- | --- | --- |
| 저장 | DataService: UpdateAsync 세션 락(세션 ID), 지수 백오프+지터, 저장 직렬화, 자동 저장, BindToClose 병렬 저장, 새 버전 거부 | 양호. **손상 데이터(타입이 틀린 필드)** 는 `reconcile` 이 누락만 채우고 타입은 고치지 않음 → Phase 7 |
| 마이그레이션 | Profile v1→v4 | 새 필드(설정·복귀·가이드)가 생기면 v5 필요 → Phase 7 |
| 결제 | ReceiptProcessor 멱등(전역+프로필 기록, in-flight 차단), 편의·외형만 | 양호. 애매한 상품을 끌 수 있는 플래그 없음 → Phase 6 |
| 보안 | RemoteService: 레이트 리밋 → 스키마 → pcall, 정적 누락 검사 | 양호. 새 원격도 같은 경로로 등록 → Phase 8 |
| 튜토리얼 | 3단계(배치·업그레이드·웨이브 3), 안내 띠 1줄 | 글자 안내뿐, **어디를 눌러야 하는지 보이지 않음**(아이 기준 어려움) → Phase 3 |
| 출석·퀘스트 | 7일 출석, 일일 퀘스트 3개, 메뉴 탭 안에서만 보임 | 로비에서 바로 안 보임, 복귀 안내·다음 목표 없음 → Phase 5 |
| 확률 공개 | 소환 탭에 상시 표시, 2만 회 검증 | 양호 |
| 손맛 | 비트 펄스 링, 폭죽(외형) | **발사·처치·수집·업그레이드에 연출·소리 없음**, 숫자 팝업 없음, 버튼 상태는 색만(핫바) → Phase 2 |
| UI | UIScale 반응형, 버튼 60(터치 51px+), 대비 4.5:1 | 큰 패널이 고정 px(fromOffset) — 휴대폰 세로·좁은 화면 밖으로 나갈 수 있음, 최소 글자 12 → Phase 3 |
| 밸런스 | 봇 시뮬레이션, 수치는 ModeDefs/Waves/UnitDefs/Quests/Summon/Evolution 에 흩어짐 | 한곳에서 조정 불가, "할 일 공백" 지표 없음 → Phase 4 |
| 맵 | 기본 도형 프로시저럴, 경로 재질 Slate | Neon·SmoothPlastic 원칙과 다름(Slate), 장식·조명이 단조로움 → Phase 9 |

### 발견한 문제 (감사 중)

1. **연출 부재**: 서버는 `attack` 이벤트를 만들지만 클라이언트로 보내지 않아 유닛이 쏘는지 보이지 않는다. 처치 보상(볼트)도 숫자로만 바뀐다.
2. **버튼 상태 모호**: 유닛 패널 업그레이드는 볼트가 부족해도 같은 모양, 웨이브 버튼은 누를 수 없을 때도 같은 모양, 소환 버튼은 보석 부족을 알려 주지 않는다.
3. **업그레이드 시 유닛 모델 전체 재생성**(`UnitRenderer`): 인스턴스 7~9개를 지우고 다시 만든다.
4. **보스 HP 바**: 매 프레임 `FindFirstChild("Fill", true)` 재귀 탐색.
5. **튜토리얼 문장 길이**: 30자 이상, "길 옆" 같은 위치를 화면에서 가리키지 않음.
6. **손상 데이터**: `gems = "abc"`, `units = 5` 같은 값이 저장돼 있으면 `reconcile` 이 그대로 두어 이후 연산에서 오류 가능.
7. **밸런스 상수 분산**: 6개 모듈에 흩어져 있고 서로 참조(예: 출석 보상 표는 Quests 에, 소환 비용은 Summon 에).
8. **맵 경로 재질 `Slate`**: 이번 원칙(Neon · SmoothPlastic)과 다름.

## 2. Phase 별 개선 목록

| Phase | 개선 | 순수 로직 (src/shared, 스펙) | 얇은 층 (server/client) |
| --- | --- | --- | --- |
| 2 손맛 | 배치·발사·수집·처치·업그레이드·보상 순간 연출(트윈 펀치, 파티클, 기본 제공 사운드+피치 합성), 숫자 팝업, 버튼 상태(가능/부족/쿨다운/최대) 색+글자 | `UI/Juice`(연출 파라미터), `UI/ButtonState`(상태 판정), `UI/Popups`(팝업 문구·쌓기·상한), `Net/FxBatch`(발사·처치 묶음 전송·상한) | MatchService 가 스냅샷과 함께 fx 묶음 전송, 클라이언트 `Fx` 컨트롤러(풀링) |
| 3 UI | 한국어 우선 일관된 문구, Scale 기반 패널 배치, 최소 글자 크기, 아이용 첫 3분 가이드(화살표·하이라이트·짧은 문장) | `UI/Layout` 확장(resolve·최소 글자), `Meta/Guide`(지금 보여 줄 안내 판정) | 클라이언트 `Guide` 컨트롤러, 패널 Scale 화 |
| 4 밸런스 | 비용·수입·난이도 곡선 `Config/Balance` 로 모으기, 첫 15~30분 "할 일 공백 ≤ 90초"·난이도 벽 목표 | `Config/Balance`, `Sim/Pacing`(공백·벽 측정) | balance_sim 에 목표 추가 |
| 5 리텐션 | 로비 "오늘의 할 일" 패널(출석 + 퀘스트 3개), 복귀 안내 창, 항상 보이는 다음 목표 | `Meta/Retention`(패널 행·다음 목표·복귀 요약) | 프로필 공개 사본에 복귀 정보, 클라이언트 패널 3종 |
| 6 수익화 | 편의 패스 유지, VIP 외형 패스, Premium 전용 외형·편의 훅, 애매한 상품 비활성 플래그 | `Monetization/Config` 확장(enabled·flags) | MonetizationService 가 비활성 상품 거부 |
| 7 저장 | v5 마이그레이션(새 필드), 손상 데이터 정리(sanitize), 재시도·락 재점검 | `Meta/Profile` sanitize·v5 | — |
| 8 성능·보안 | 새 원격 검증 등록, fx 전송 상한, 유닛 모델 제자리 갱신, 보스 바 캐시, 보안 스펙 확장 | `Net/FxBatch` 상한 | UnitRenderer·EnemyRenderer |
| 9 월드 | 원시 도형(Part·Wedge·Cylinder, Neon·SmoothPlastic)만으로 맵 장식·조명, 금지어·브랜드 표현 없음 | `Maps/MapBuilder` 확장, `World/LightingConfig` | MapService(Wedge 지원), 서버 조명 적용 |
| 10 마무리 | 전 검사 통과, README 갱신(Rojo·Studio 여는 법), 아이 테스터 가이드, AFTER 표 | — | — |

## 3. 원칙

- 기존 테스트·밸런스 검사·금지어 검사·strict 타입 검사는 하나도 깨지 않는다. 새 로직에는 스펙을 붙인다.
- 순수 로직은 `src/shared` 에 두고 Lune 에서 헤드리스로 테스트한다. 서비스·클라이언트는 얇게.
- 외부 음원·외부 IP·실존 인물·조립 블록 장난감 모양(돌기 달린 블록) 금지. 사운드는 Roblox 엔진 기본 제공(`rbxasset://sounds/…`)만 쓰고 피치로 음을 만든다.
- 페이투윈·유료 가챠 금지(뽑기는 게임 재화만). 상품 ID 0 + 예시 데이터.
- Phase 마다 `./scripts/check.sh` 통과 후 `quality(neon-beat-td): phase N - 요약` 으로 커밋·push.

## 4. AFTER (Phase 10, 2026-10-31)

`./scripts/metrics.sh` + `./scripts/check.sh` 결과. 기능 코드는 순수 로직(`src/shared`)에 두고 서비스·클라이언트는 얇게 유지했다.

### 전후 숫자 비교

| 지표 | BEFORE | AFTER | 변화 |
| --- | --- | --- | --- |
| 테스트 (TestEZ) | 282 passed / 0 failed | **382 passed / 0 failed** | +100 |
| 스펙 파일 | 27 | **35** | +8 (GameFeel·UIPolish·Balance·Retention·MonetizationDesign·DataSafety·Hardening·WorldVisual) |
| Luau 스크립트 (src) | 66 (shared 37 · server 14 · client 15) | **81** (shared 47 · server 15 · client 19) | +15 |
| src 줄 수 | 9,083 | 12,883 | +3,800 |
| 테스트·도구 줄 수 | 6,984 | 9,220 | +2,236 |
| strict 타입 오류 | 0 | 0 | 유지 (파일 66 → 81 모두 `--!strict`) |
| 원격 (클→서 / 서→클 / 함수) | 21 / 4 / 2 | 21 / 4 / 2 | 새 원격 없음 — 연출·보상 알림은 기존 서→클 `MatchEvent` 로 |
| 원격 스키마 + 명시 레이트 리밋 | 23 / 23 | 23 / 23 | 전수 검사 스펙 추가 (`Hardening`) |
| 문자열 키 (ko = en) | 161 | **204** | +43 (모두 두 언어, 자리표시자 일치) |
| 게임 패스 / 개발자 상품 | 3 / 4 | 4 / 5 (그중 비활성 2) | VIP 외형 팩 + 결정 대기 상품 2개 (모두 ID 0, 예시 데이터) |
| 프로필 스키마 | v4 | **v5** | 마이그레이션 + 손상 데이터 정리 |
| 서버 부하 (적 200 + 유닛 40, 고정 스텝) | 0.158 ms | 0.138 ms | fx 이벤트를 넣고도 비슷 (측정 오차 범위) |
| 신규 유저 첫 30분 할 일 공백 최대 | (측정 없음 → 측정 시 75초) | **71초** | 기준 ≤ 90초 |
| 신규 유저 첫 30분 구매 공백 최대 | (측정 없음 → 측정 시 179초) | **110초** | 기준 ≤ 120초 |
| 휴대폰·태블릿·데스크톱 화면 겹침 검사 | 없음 | **6종 × 4장면 통과** | 레이아웃 계산으로 찾은 겹침·화면 밖 4건 수정 (유닛 패널·메뉴·비트 버튼·배치 버튼) |
| 금지어 검사 범위 | UI 문자열 표 | 문자열 표 + **src·tests·tools·README·문서 전체** | 걸린 5줄 수정 (README 3·주석 1·계획서 1) |

### CI 단계 (`./scripts/check.sh`)

| 단계 | BEFORE | AFTER |
| --- | --- | --- |
| StyLua 포맷 | ✅ | ✅ |
| 금지어 (`scripts/forbidden_words.sh`) | — (없음) | ✅ 0건 |
| Selene (src / tests) | ✅ 0 / 0 | ✅ 0 / 0 |
| luau-lsp strict 타입 검사 | ✅ 0 errors (66 files) | ✅ 0 errors (81 files) |
| Lune + TestEZ 0.4.1 | ✅ 282 | ✅ 382 |
| 밸런스 기준 (`--check`) | ✅ 봇 8개 | ✅ 봇 8개 + 첫 30분 페이싱 (전체 실행: 봇 24 + 페이싱 9) |
| Rojo 빌드 | ✅ | ✅ |

### 감사에서 찾은 문제 → 처리

| # | 문제 | 처리 | Phase |
| --- | --- | --- | --- |
| 1 | 발사·처치·수집에 연출 없음 | `FxBatch` + `Fx`/`MatchFx` (섬광·파티클·숫자 팝업·피치 합성 소리) | 2 |
| 2 | 버튼 상태가 색으로만/아예 안 보임 | `ButtonState` (기호+글자+대비 4.5:1 색) 핫바·업그레이드·웨이브·소환·퀘스트·출석·부활 | 2 |
| 3 | 업그레이드마다 유닛 모델 재생성 | 제자리 갱신 (스펙: 인스턴스 수 그대로) | 8 |
| 4 | 보스 HP 바 매 프레임 재귀 탐색 | 생성 때 캐시 | 8 |
| 5 | 튜토리얼이 글자뿐 | 화살표·하이라이트·16자 이하 문장 가이드 | 3 |
| 6 | 손상 데이터 타입 미정리 (+ `units` 손상 시 로드 오류) | `Profile.sanitize`, reconcile 버그 수정, 손상 레코드 복구 | 7 |
| 7 | 밸런스 상수 분산 | `Config/Balance` 한곳, 모듈은 읽기만 (스펙이 강제) | 4 |
| 8 | 경로 재질 Slate | SmoothPlastic (재질은 Neon·SmoothPlastic 만, 스펙) | 9 |
| + | 긴 맵에서 웨이브 내내 살 것이 없음 (페이싱 시뮬레이션으로 발견) | 웨이브 중간 보너스·보스 조각 볼트·초반 처치 볼트·첫 업그레이드 비용 | 4 |
| + | 휴대폰에서 유닛 패널·비트 버튼·가이드 띠·메뉴가 겹치거나 화면 밖 | 배치 재설계 + 화면 6종 검사 | 3 |

### 남은 위험 (엔진 밖에서 확인 못 한 것)

- 실제 Studio 렌더링·트윈·파티클·사운드 재생 (가짜 Instance 위에서는 호출과 개수만 검증).
- UIScale 해석 가정 (README Open questions).
- 아이 테스터 반응 → `TEST_GUIDE_KO.md` 로 확인.
