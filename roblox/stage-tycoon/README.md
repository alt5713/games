# 스타 무대 타이쿤 (Stage Tycoon)

> 아이 테스터용 안내: [`TEST_GUIDE_KO.md`](TEST_GUIDE_KO.md) · 품질 계획·전후 비교: [`QUALITY_PLAN.md`](QUALITY_PLAN.md)

> **바로 보기**: [실행법](#실행법) · [Studio 에서 열기](#studio-에서-열기-rokit--rojo--connect) · [품질 향상 변경 요약](#품질-향상-변경-요약-quality-phase-110) · [폴리싱 변경 요약](#폴리싱-변경-요약) · [테스트 결과](#테스트-결과) · [밸런스](#밸런스-예시-데이터) · [수익 구조](#수익-구조-예시-데이터) · [출시 체크리스트](#비공개-테스트출시-체크리스트) · [사람이 해야 할 일](#사람이-해야-할-일) · [결정이 필요한 질문](#제환님-결정이-필요한-질문) · [Open questions](#open-questions)

> 이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.
> 모든 캐릭터·곡명·아트는 오리지널(코드로 만든 도형·색)이며, 실존 인물·그룹·로고·가사·타 게임 IP·브릭 모양 블록을 사용하지 않습니다.

StarRoad 게임개발센터의 Roblox 타이쿤/증분 시뮬레이션. 빈 공터에서 연습실 → 소극장 → 콘서트홀 → 아레나 → 돔 공연장까지 무대를 짓고,
오리지널 연습생 NPC를 모아 공연을 열면 팬(재화)이 쌓인다. 리버스(재데뷔)로 배수를 올린다.

## 실행법

### 도구

| 도구 | 버전(`rokit.toml`) | 용도 |
| --- | --- | --- |
| Rojo | 7.7.1 | 파일 ↔ Studio 동기화, `.rbxl` 빌드 |
| Wally | 0.3.2 | 패키지(TestEZ — Studio 실행용 dev 의존성) |
| Selene | 0.31.0 | 린트 (`roblox_lite+testez` std) |
| StyLua | 2.3.0 | 포맷 |
| Lune | 0.11.1 | 헤드리스 테스트·밸런스 시뮬레이션 |
| luau-lsp | 1.60.0 | `--!strict` 타입 검사 (폴리싱 Phase 1 추가) |

```bash
cd roblox/stage-tycoon
rokit install                       # 도구 설치
wally install                       # (선택) Studio 에서 TestEZ 를 쓸 때
./scripts/ci.sh                     # 포맷 → 금지어 → 문자열 키 → 린트 → 타입 → 테스트 → 밸런스 → 빌드
./scripts/ci.sh --fix               # StyLua 로 포맷을 고친 뒤 같은 검사
lune run tests/run_tests.luau [이름패턴]     # 테스트만
lune run scripts/balance.luau [초]          # 밸런스 리포트(마크다운 표), 목표 미달이면 종료 코드 1
lune run scripts/check_strings.luau         # 코드에서 쓰는 문자열 키가 ko/en 에 모두 있는지
./scripts/typecheck.sh                      # luau-lsp strict 타입 검사 (정의 파일은 build/ 에 캐시)
rojo build default.project.json -o build/stage-tycoon.rbxl   # 빌드만 (build/ 는 커밋 제외)
rojo serve                          # Studio Rojo 플러그인과 연결
```

### Studio 에서 열기 (Rokit → Rojo → Connect)

1. **도구 설치**: [Rokit](https://github.com/rojo-rbx/rokit) 을 설치한 뒤 이 폴더에서 `rokit install` (위 표의 버전이 그대로 설치된다).
2. **Studio 플러그인**: Roblox Studio 를 켜고 Rojo 플러그인을 설치한다(`rojo plugin install` 또는 Creator Store 의 Rojo 7.x 플러그인).
3. **동기화 서버**: 이 폴더에서 `rojo serve default.project.json` → `Rojo server listening on port 34872` 가 보이면 그대로 둔다.
4. **Studio 연결**: Studio 에서 빈 Baseplate 를 열고 플러그인 탭 → **Rojo** → **Connect**(localhost:34872). `ReplicatedStorage.Shared`·`ServerScriptService.Server`·`StarterPlayerScripts.Client` 가 생기면 성공.
5. **실행**: Studio 의 Test 탭 → *Start Server + 2 Players* 또는 Play. DataStore 를 쓰려면 Game Settings → Security → *Enable Studio Access to API Services* (꺼져 있으면 메모리 전용 모드로 돈다).
6. **파일로만 열기**(연결 없이): `rojo build default.project.json -o build/stage-tycoon.rbxl` 후 Studio 에서 `build/stage-tycoon.rbxl` 을 연다(`build/` 는 커밋하지 않음).

> Studio 테스트는 반드시 **비공개(Private)** Place 에서만 한다. 이 저장소에서는 게시·공개 전환을 하지 않는다.

업로드·publish 명령은 이 저장소의 스크립트에 없다(의도적으로 금지). 비밀값(API 키 등)은 커밋하지 않으며 `.env` 는 `.gitignore` 대상이다(`.env.example` 만 있음).

### 폴더 구조

```
src/shared  → ReplicatedStorage.Shared      순수 로직(경제·계산식·확률·검증·튜토리얼·지표·꾸미기), 설정, 문자열
src/server  → ServerScriptService.Server    Main.server.luau + Services/(Roblox API) + Lib/(주입식, 테스트됨)
src/client  → StarterPlayerScripts.Client   HUD·상점·연습생·출석·친구/꾸미기·튜토리얼 배너 등 UI
tests/specs                                 TestEZ 스펙 (*.spec.luau)
tests/mocks                                 DataStore·Marketplace 목
tests/sim/BalanceSim.luau                   밸런스 시뮬레이터 (Balance.spec·scripts/balance.luau 공용)
tests/lib/VirtualGame.luau                  Lune 용 가상 DataModel (instance require 지원)
tests/vendor/testez                         TestEZ 0.4.1 사본 (Roblox/testez@26a5247, Apache-2.0, LICENSE 포함)
scripts/                                    ci.sh · typecheck.sh · balance.luau · check_strings.luau
```

### 헤드리스 테스트 방식

`tests/run_tests.luau` 는 `test.project.json` 을 Rojo 와 같은 규칙으로 읽어 **가상 DataModel** 을 만든다.
모든 모듈은 `script` 와 instance 방식 `require` 가 주입된 환경에서 로드되므로 게임 코드는 Studio 와 똑같이
`require(script.Parent.Foo)` / `require(ReplicatedStorage.Shared.X)` 를 쓰고, 스펙도 그대로 Studio 에서 돌릴 수 있다.
`Vector2/Vector3/CFrame/Color3/UDim/UDim2/Enum` 은 Lune 의 `@lune/roblox` 구현을 주입한다. 러너는 실제 TestEZ(`TestBootstrap:run`)를 쓰며 실패가 있으면 종료 코드 1.

## 품질 향상 변경 요약 (Quality Phase 1~10)

기반: `from-hwani-hq/feat-roblox-stage-tycoon`(`48c17ba`). 커밋은 `feat/roblox-stage-tycoon-quality` 에만 push 했다(main·PR·머지·게시·공개 전환·실제 결제 없음). 전후 숫자는 [`QUALITY_PLAN.md`](QUALITY_PLAN.md) AFTER 표.

| Phase | 커밋 | 내용 |
| --- | --- | --- |
| 1 | `quality(stage-tycoon): phase 1` | 전체 감사, `QUALITY_PLAN.md`(BEFORE 스냅샷·문제 15개·Phase 계획) |
| 2 | `… phase 2` | **손맛**: 구매·완공·업그레이드 시 스케일 펀치 + 파티클 + Roblox 기본 사운드(`rbxasset://sounds/*`, 높낮이만 바꿈), 업그레이드 네온 고리, 수집 시 HUD·월드 `+N 팬` 팝업. 연출 수치는 `Config/Effects`, 판정은 스냅샷 차이 `UI/Feedback`(새 원격 없음). **버튼 상태**: 건설 패드·공연·수집·출석·뽑기·리버스를 색 + 글자로(살 수 있어요 / 팬 N 더 필요 / 무대 짓는 중 / M:SS 뒤에 다시), HUD "다음: 건물 · 상태" 진행 칩 (`HudModel.padState/actionState/nextBuild`) |
| 3 | `… phase 3` | `UI/Layout`: HUD·배너·패널 Scale 기반 UDim2 + 픽셀 상한, 최소 글자 12 → 14, 좁은 화면에서 알림을 HUD 아래로. **첫 3분 온보딩**: 튜토리얼 단계마다 월드 화살표(네온 쐐기)+하이라이트 / 하단 버튼 위 화살표 + 짧은 문장(`Tutorial.hint`), 튜토리얼 뒤 3분간 살 수 있는 패드 안내 |
| 4 | `… phase 4` | `Config/Economy` 로 경제 상수 통합(기존 필드 이름 유지). 리버스 1,000,000×5^n 은 그대로 두고 **3단계 곡선 재설계**(5 → 12개, 새 건물 7개, 콘서트홀 80K/120초 → 50K/30초), 15·30·60분 세션 보너스 5·10·20분치 → 3·4·6분치. 결과: 첫 리버스 17:02 → **20:50**, 10분 뒤 최대 구매 공백 262초 → **80초** (`Balance.spec` 목표 추가) |
| 5 | `… phase 5` | **일일 퀘스트 3개**(`Rewards/DailyQuests`, UTC 날짜+UserId 결정적 선택, 서버 기록·받기, `ClaimQuest` 원격), 퀘스트 창(오늘의 퀘스트 + 세션 목표 남은 시간), **복귀 안내 창**(쉬었던 시간·받은 팬·25%·최대 8시간·상한 도달 여부, `Offline.summary`, `OfflineReport` 원격) |
| 6 | `… phase 6` | 수익화 설계: 자동 수집(편의)·VIP 외형 유지 + **VIP·Premium·친구 이름표**(`Cosmetics/Titles`), **Premium Payouts 친화 훅**(`Monetization/Premium`: 편의·외형 혜택 목록, 튜토리얼 뒤·10분 뒤·세션 1회 상점 안 강조, 팝업 없음), 요청된 **팬 2배 패스는 `Config.ProposedPasses` + `FeatureFlags.doubleFansPass = false` + ID 0** 으로만 설계(`Monetization/Proposed`, 상점·서버 미연결). 모든 ID 옆 `예시 데이터` 주석 |
| 7 | `… phase 7` | 스키마 **v3**(퀘스트·설정), v2→v3 에서 새로 끼운 3단계 건물의 선행 조건 채우기, **`Migrations.sanitize`**(알 수 없는 건물·연습생 id, NaN·무한·음수, 라인업 중복, 영수증 타입, 꾸미기·퀘스트·설정 형식, 타입이 틀린 필드 복구), 자동 저장 0.5초 간격 분산 |
| 8 | `… phase 8` | **증분 렌더**(`Tycoon/RenderPlan`): 구매마다 모든 모델 재생성 → 바뀐 모델·패드만. `SetSetting` 원격(허용 키 + 불리언, 레이트 리밋) + 정보 창 효과음·움직임 줄이기 토글. 모든 ToServer 원격 규칙 존재·스팸·서버 재확인 테스트 |
| 9 | `… phase 9` | `World/Decor` + `WorldService`: 무대 양옆 조명 탑·트러스·스포트라이트, 가로등, 둘레 턱, 입구 경사로, 로비 원형 무대 + StarRoad 환영 아치, 저녁 조명. 모든 재질을 Neon·SmoothPlastic 로 통일(목재·유리·잔디·포장·ForceField 제거), 장식 파트 예산·겹침 검사 |
| 10 | `… phase 10` | README(Rojo 빌드·Studio 열기), `TEST_GUIDE_KO.md`(아이 테스터용), `QUALITY_PLAN.md` AFTER |

**새 원격**: ToServer `ClaimQuest`·`SetSetting`(둘 다 `Remotes.Rules` 레이트 리밋 + `Validate`), ToClient `OfflineReport`. 새 서비스: `QuestService`, `WorldService`. 새 클라이언트: `QuestController`.

## 폴리싱 변경 요약

기반: `claude/roblox-stage-tycoon-4ya5wj`(MVP Phase 1~9). 폴리싱 커밋은 `feat/roblox-stage-tycoon` 에만 push 했다(main·PR·머지·공개 전환·출시 없음).

| Phase | 커밋 | 내용 |
| --- | --- | --- |
| 1 | `polish(stage-tycoon): phase 1` | 상태 점검(기존 CI 103개 통과 확인). luau-lsp strict 타입 검사를 처음 돌려 드러난 **타입 오류(파일 13개)** 수정(카탈로그 리터럴 추론, 서비스 목록, `pcall` 반환, nil 가능 값, 원격 이름 루프 등), deprecated `IsFriendsWith` → `IsFriendsWithAsync`. `scripts/typecheck.sh` 를 CI 에 추가, Roblox 데이터 타입을 테스트 환경에 주입, `PlotLayout` 스펙 추가 |
| 2 | `polish(stage-tycoon): phase 2` | **저장**: 지수 백오프 재시도(1·2·4초), 시도마다 최신 데이터 복사, `seq`/`lastWrite` 로 늦게 도착한 옛 스냅샷이 새 데이터를 덮어쓰지 못하게 함. **세션 잠금**: 자동 저장(60초)을 하트비트로 보고 락 타임아웃 30분 → 10분, 해제 저장이 끝내 실패해도 같은 서버 재접속은 즉시 허용(다른 서버는 계속 대기). **마이그레이션**: v1 → v2(튜토리얼·지표·꾸미기 필드, 기존 진행 유저는 튜토리얼 완료로 이관), 서버보다 새 버전 데이터는 로드 거부(롤백 배포 시 덮어쓰기 방지). **리스폰·재접속**: `RespawnLocation` + `HumanoidRootPart` 대기 후 자기 플롯으로 이동. **동시 구매 경합**: 영수증 지급 함수가 양보하면 실패 처리(사본 커밋이 다른 변경을 덮어쓰지 않게) |
| 3 | `polish(stage-tycoon): phase 3` | Lune 밸런스 시뮬레이터 + `Balance.spec`(CI 에서 목표 검사) + `scripts/balance.luau` 리포트. 초반 비용·건설 시간 조정, 2단계 드로퍼 `응원 현수막` 추가, 공연 보상의 무대 배수 완화(후반 공연이 생산의 2.5배였음), 첫 연습생 무료 |
| 4 | `polish(stage-tycoon): phase 4` | Creator Rewards(일일 참여·신규 유저 유입) 대응: 튜토리얼 3단계(건설 → 수집 → 공연, 배너 + 단계 보상), 출석 창 세션당 1회 자동 안내, 친구 초대 보너스(외형 전용 `우정 응원봉` 조명), 세션 지표(세션 수·누적 시간·활동 일수) + `AnalyticsService` 온보딩 퍼널·커스텀 이벤트(세션 시작/길이/마일스톤, 출석, 튜토리얼 완료, 초대 입장) |
| 5 | `polish(stage-tycoon): phase 5` | 수익화 정리: **편의·외형만**. 팬 2배 패스·팬 묶음·행운(유료) 뽑기·Premium +10% 팬 제거. 자동 수집(편의)·VIP 골드/네온 조명(외형) 패스, 즉시 건설(편의, 건설 중이 아니면 건설권 보관)·응원 불꽃놀이(외형) 상품, Premium 은 수집기 보관 2배 + 오로라 조명. 가격은 전부 `(예시)` 표시. 실제 지급 함수로 ProcessReceipt 멱등 테스트 |
| 6 | `polish(stage-tycoon): phase 6` | 모바일: 모든 버튼에 최소 터치 크기 강제(`UISizeConstraint`, 0.75 배율에서도 48px 이상), HUD 수집 버튼 40px → 64px, 닫기·라인업·Premium 버튼 확대, 하단 7버튼 바 좁은 화면에서 두 줄로 접힘. 한국어+영어: 월드 문구(건설 패드·건물·연습생 이름표)를 플레이어 언어로 로컬 현지화(`Locale/WorldText`), 코드에서 쓰는 모든 문자열 키를 ko/en 양쪽에서 검사하는 `check_strings.luau` 를 CI 에 추가, 자리표시자 일치 검사 |
| 7 | `polish(stage-tycoon): phase 7` | 셀프 리뷰(독립 리뷰 포함) 반영 — 아래 목록 |

**Phase 7 셀프 리뷰에서 고친 것** (독립 코드 리뷰 결과 포함)

- 자동 수집 패스 보유자는 수집기가 늘 비어 있어 튜토리얼 2단계(수집)에 영원히 멈추던 문제 → 자동 입금도 튜토리얼 수집으로 인정.
- v1 → v2 이관 유저가 `firstJoinAt = 0` 이라 분석에서 **신규 유저**로 집계되던 문제 → 이관 때 첫 접속 시각을 채움.
- 로드가 아직 끝나지 않았을 때 같은 서버에서 재접속하면 새 세션이 락을 가져갈 수 있던 경합 → 락을 잡는 순간(UpdateAsync 변환 안) 살아 있는 세션으로 표시.
- 퇴장 저장과 `BindToClose`·자동 저장이 겹치면 이미 나간 플레이어를 "락 상실"로 기록·킥하던 문제 → 같은 세션이 먼저 해제한 경우는 정상 종료로 처리.
- 완공 시각이 지났지만 틱이 아직 반영하지 않은 건설에 즉시 건설이 쓰이던 문제 → 먼저 건설 상태를 갱신하고, 이미 끝났으면 건설권으로 보관.
- 남아 있던 "행운 뽑기"·"Premium Payouts" 주석 정리(Creator Rewards 기준으로).

## 테스트 결과

`./scripts/ci.sh` (2026-10-31, 품질 Phase 10 마지막 커밋 기준)

| 단계 | 결과 |
| --- | --- |
| StyLua 포맷 검사 | 통과 |
| 금지어 검사(브리프의 금지 단어 2개, 한·영) | 통과 |
| 문자열 키 검사 | 코드 사용 227곳, ko/en 각 192키 일치 |
| Selene 린트 | 0 errors, 0 warnings |
| luau-lsp `--!strict` 타입 검사 | 0 type errors (`src` 전체) |
| Lune + TestEZ | **236 passed, 0 failed, 0 skipped** (스펙 파일 28개) |
| 밸런스 시뮬레이션 | 첫 10분 + 첫 리버스(20~30분, 공백 90초 이하) 목표 모두 충족 |
| `rojo build default.project.json` | 성공 (`build/stage-tycoon.rbxl`, 커밋 제외) |

테스트 수 변화: 폴리싱 전 103개(스펙 17개) → 폴리싱 후 160개(스펙 23개) → 품질 향상 후 **236개(스펙 28개)**. 품질 단계 새 스펙: `Feedback`, `Economy`, `Quests`, `RenderPlan`, `Decor` (+ `HudModel`·`UiLayout`·`Engagement`·`Balance`·`MonetizationPolicy`·`DataSafety`·`Security` 확장). 폴리싱 단계 새 스펙: `PlotLayout`, `DataSafety`(저장 재시도·순서·락·재접속·마이그레이션·구매 경합·리뷰 수정), `Balance`, `Engagement`(튜토리얼·세션 지표·꾸미기·초대·분석), `MonetizationPolicy`(정책·지급·ProcessReceipt 멱등), `UiLayout`(터치 크기·배율·월드 문구 현지화).

헤드리스로 실행할 수 없는 부분(Services·클라이언트 UI)은 strict 타입 검사·코드 리뷰·빌드까지만 확인했다 → Studio 플레이 테스트 필요([체크리스트](#비공개-테스트출시-체크리스트)). 리뷰에서 나온 `RespawnLocation` 동작(비활성 SpawnLocation 에도 적용되는지)은 Studio 확인 항목이며, 적용되지 않아도 캐릭터 생성 후 자기 플롯으로 옮기는 보정이 있다.

## 게임 구조

### 경제

`src/shared/Config/Buildings.luau` 의 카탈로그(**예시 데이터**, 32개 — 품질 Phase 4 에서 3단계 7개 추가)를 순서대로 짓는다. 경제 상수(수집기·오프라인·리버스·공연·뽑기·출석)는 `src/shared/Config/Economy.luau` 한 곳에 있다. 연습실 → 소극장 → 콘서트홀 → 아레나 → 돔 공연장의 5단계.

| 종류 | 동작 |
| --- | --- |
| `stage` 무대 | `buildSeconds` 동안 건설(동시에 1개). 다음 단계 아이템의 선행 조건 |
| `dropper` 드로퍼 | `interval` 초마다 `value` 짜리 팬 티켓 1장 |
| `conveyor` 컨베이어 | 레일 위 티켓 가치 × `multiplier` |
| `upgrade` 업그레이드 | 수집기 배수 × `multiplier` |

- 초당 팬 = Σ(드로퍼 value / interval) × Π(컨베이어·업그레이드 배수) × 외부 배수(리버스·합동 공연). **유료 배수는 없다.**
- 서버가 1초마다 `Income.step` 으로 이산 시뮬레이션 → 수집기(`pending`)에 적립. 수집기 상한은 15분치(최소 100, Premium 은 보관 한도 2배).
- 건설 버튼은 플롯 앞쪽 ProximityPrompt 패드(다음 3개), 수집은 수집기 패드 또는 HUD 버튼. 모든 판정은 서버(`BuildRules`), 클라이언트는 `StateSync` 스냅샷만 받는다.
- 리버스: 필요 팬 1,000,000 × 5^횟수, 배수 1 + 0.5 × 횟수(품질 Phase 4 에서 검증 후 유지). 오프라인 보상: min(비운 시간, 8시간) × 초당 팬 × 0.25 — 복귀하면 안내 창에 쉬었던 시간·받은 팬·상한 도달 여부를 보여 준다.

### 데이터 저장 (`Lib/SessionStore`, 세션 락)

- 레코드 `{ data, meta = { lock = { jobId, sessionId, time }, lastWrite = { sessionId, seq }, createdAt, updatedAt, saveCount } }` — DataStore `PlayerData_v1`, 키 `player_<UserId>`.
- **로드**: `UpdateAsync` 로 락 획득. 다른 서버의 락이 10분 이내면 재시도(최대 6회, 3·6·9…초), 10분이 지난 락(죽은 서버)은 가져온다. 이 서버의 이전 세션이 이미 끝났다면(해제 실패 포함) 바로 넘겨받는다. 실패하면 친절한 문구로 킥.
- **저장**: 락이 우리 것일 때만 기록, 지수 백오프 4회. `seq` 로 옛 스냅샷 역전 방지. 다른 서버가 락을 가져갔다면 `lost` → 킥(복제 방지). 60초 자동 저장(락 하트비트), 퇴장·`BindToClose` 시 저장 + 해제.
- **마이그레이션**(`Data/Migrations`, 현재 v2): 단계 변환 → 템플릿 기본값 보정 → 숫자 필드 방어(NaN·음수·무한). 서버보다 새 버전이면 로드 거부.

### 연습생·공연

오리지널 연습생 11명(`Trainees/Catalog`, 일반 명사로 만든 창작 이름, 외형은 서버가 도형으로 생성).

| 등급 | 파워 | 팬 뽑기 확률(예시, 게임 안에 공개) | 연습생 |
| --- | --- | --- | --- |
| 일반 | 1 | 70% (각 17.5%) | 도토리, 말랑, 보리, 콩이 |
| 희귀 | 3 | 24% (각 8%) | 새벽별, 파랑새, 햇살 |
| 영웅 | 8 | 5% (각 2.5%) | 별똥별, 노을빛 |
| 전설 | 20 | 1% (각 0.5%) | 오로라, 혜성 |

- 뽑기는 **게임 안에서 번 팬으로만**(현재 초당 팬 × 120초, 최소 200, 첫 연습생 무료). 유료 뽑기 없음. 2만 회 통계 테스트로 공개 확률과 실제 분포 일치 확인.
- 공연: 라인업 최대 5명, 쿨다운 60초. 보상 = (초당 팬 × 30 + 20) × (1 + 0.1 × 파워) × 무대 배수(1 + 0.25 × (단계 − 1)) × 합동 공연 보너스.

### 첫 세션 리텐션 · Creator Rewards 대응 (폴리싱 Phase 4)

Roblox Creator Rewards 는 일일 참여와 신규 유저 유입을 기준으로 보상하므로, 첫 세션을 끝까지 이끌고 다음 날 다시 오게 하는 데 집중했다.

| 장치 | 내용 | 코드 |
| --- | --- | --- |
| 튜토리얼 3단계 | ① 건설 패드에서 첫 건물 ② 수집기에서 팬 수집 ③ 첫 연습생(무료) 뽑고 공연. 상단 배너(1/3), 단계 보상 20·30·50 팬(예시) | `Onboarding/Tutorial`, `EngagementService`, `EngagementController` |
| 일일 보상 | 7일 주기 연속 출석(7일차 ×3). 받을 수 있으면 세션마다 한 번 출석 창 자동 안내(튜토리얼 끝난 뒤) | `Rewards/DailyLogin`, `RewardService` |
| 세션 목표 | 접속 5/15/30/60분 자동 보너스(생산 2·3·4·6분치), 퀘스트 창에 남은 시간 표시 | `Rewards/SessionGoals` |
| 일일 퀘스트 | 하루 3개(수집·건설·공연·뽑기·플레이 시간 중 서로 다른 행동), 완료 후 받기 | `Rewards/DailyQuests`, `QuestService`, `QuestController` |
| 복귀 안내 | 오프라인 보상 요약 창(25%·최대 8시간) | `Economy/Offline.summary`, `OfflineReport` |
| 친구 초대 보너스 | 초대받아 들어오면 본인과(같은 서버라면) 초대한 사람에게 `우정 응원봉` 조명 — **외형만** | `Social/InviteBonus`, `Cosmetics/Catalog` |
| 세션 지표 | 프로필에 세션 수·누적 시간·활동 일수·첫 접속 시각 집계 | `Analytics/SessionMetrics` |
| 분석 이벤트 | `AnalyticsService` 온보딩 퍼널(Joined → FirstBuild → FirstCollect → FirstShow, 신규 유저만·단계당 1회) + 커스텀 이벤트 `SessionStart`(D-n·신규/복귀) · `SessionLength`(초, 구간) · `SessionMilestone`(5/15/30/60분) · `DailyClaim` · `TutorialComplete` · `InviteJoin`. 서버 전체 분당 100건 예산, 모두 pcall, 개인 정보 미전송 | `Lib/Analytics` |

### 소셜

- **합동 공연**: 같은 서버의 친구가 30초 안에 공연했다면 친구 1명당 +10%(최대 +30%).
- **리더보드**: OrderedDataStore 에 누적 팬을 순서 보존 정수로 인코딩해 기록, 플롯 사이 보드에 상위 10명. **leaderstats**: 팬·리버스.

### UI · 현지화 (폴리싱 Phase 6)

모든 UI 는 `src/client` 에서 코드로 만든다(외부 에셋 없음). 문자열은 `Locale/Strings`(ko/en 133키, `LocalizationService.RobloxLocaleId` 로 선택, 기타 언어는 영어).

| 화면 | 내용 |
| --- | --- |
| HUD(상단) | 팬, 초당 팬, 배수, 리버스 횟수, 수집기 게이지 + 수집 버튼(64px), 건설 타이머 |
| 튜토리얼 배너 | 현재 단계(1/3)와 할 일 |
| 하단 버튼 바(8) | 상점 · 연습생 · 공연(쿨다운) · 출석 · 퀘스트 · 리버스 · 친구·꾸미기 · 정보 — 좁은 화면은 두 줄, 받을 게 있으면 노란색 + `!` |
| 상점 | 게임 패스 3, 개발자 상품 2, Premium, 수익화 정책 안내 |
| 연습생 | 팬 뽑기(가격), 보유 연습생 + 라인업 토글, 확률표(공개) |
| 친구·꾸미기 | 친구 초대 버튼, 조명 꾸미기 7종 장착 |
| 출석 / 정보 | 7일 보상 미리보기 / 비제휴 고지(입장 시 8초 배너) |

- **터치**: `UI/TouchTarget` — 버튼 최소 64px(UIScale 하한 0.75 → 실제 48px 이상)를 `Components.button` 이 `UISizeConstraint` 로 강제. `ScreenInsets = DeviceSafeInsets`. 건설·수집은 ProximityPrompt 라 터치·게임패드·키보드 동일.
- **월드 문구 현지화**: 서버는 이름표를 기본 언어로 만들고 `WorldTextKey` 속성을 남긴다 → 각 클라이언트가 자기 언어로 로컬 변경(`Locale/WorldText`).
- **접근성**: 고대비 색, 등급·버튼 상태는 색 + 글자 병기, `UITextSizeConstraint` 최소 14(`UI/Layout.MIN_TEXT`), 정보 창에서 효과음·움직임 줄이기 설정.

### 보안 (서버 권위)

모든 클라이언트 → 서버 요청은 `NetService.on` → `Lib/RemoteGuard` 를 거친다: 원격별 토큰 버킷 레이트 리밋(`Net/Remotes.Rules`), 인자 허용 목록·타입·길이 검증(정리된 값만 전달), 핸들러 오류 격리, 60초 위반 60회면 킥, 규칙 없는 원격은 등록 거부. 새 원격 `EquipCosmetic` 도 꾸미기 id 허용 목록 + 서버 보유 확인을 거친다.

## 밸런스 (예시 데이터)

`lune run scripts/balance.luau [초]` 가 `tests/sim/BalanceSim.luau` 로 신규 유저의 첫 세션을 1초 단위로 재생해 아래 표를 만든다.
같은 목표를 `tests/specs/Balance.spec.luau` 가 CI 에서 검사한다(목표를 벗어나면 실패).

**가정한 신규 유저**: 10초마다 수집, 살 수 있는 가장 싼 건물을 바로 구매, 첫 연습생(무료) 뽑기 후 쿨다운마다 공연, 1일차 출석 수령, 튜토리얼 3단계 보상, 세션 목표 자동 지급. 게임 패스·Premium·리버스·합동 공연 없음(배수 1).

**목표 (`BalanceSim.TARGETS`)**: 첫 구매 20초 이내 · 10분 안 구매 8회 이상 · 구매 간격 최대 90초 · 소극장 완공 3~6분 · 첫 공연 3분 이내 · 드로퍼/배수 건물 회수 시간 10분 이하 · **(품질 Phase 4) 첫 리버스 20~30분 · 첫 리버스까지 구매 간격 최대 90초**(리버스 버튼이 켜지면 바로 누르는 유저, `stopAtRebirth`).

**품질 Phase 4 검증·조정**: 기존 곡선은 첫 리버스가 **17:02**(15분 세션 보너스가 생산 5분치라 한 번에 열림), 콘서트홀 뒤 공백 **262초**였다. 리버스 계산식(1,000,000×5^n)은 기존 테스트와 함께 유지하고 아래를 바꿨다.

| 항목 | 이전 | 이후 |
| --- | --- | --- |
| 콘서트홀 비용·건설 | 80K · 120초 | 50K · 30초 |
| 3단계 건물 | 5개(팬클럽 300K → 홀로그램 5M) | 12개(포토존 84K → 팬레터 우체통 1.2M, 새 건물 7개: 포토존·레이저 조명·라디오 부스·팬 카페·핀 조명·라이브 방송 부스·팬레터 우체통) |
| 세션 보너스 15/30/60분 | 생산 5/10/20분치 | 3/4/6분치 |
| 첫 리버스 가능 | 17:02 | **20:50** |
| 10분~첫 리버스 최대 구매 간격 | 262초 | **80초** |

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
| 10 | 632 | 161K | 11 | 3 |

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
| 9:02 | `stage_concert_hall` | 50K | 632 |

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
| 3 | `stage_concert_hall` | stage | 50K | 632 | 0 | - | 1:19 |
| 3 | `dropper_photo` | dropper | 84K | 821 | 189 | 7:23 | 2:12 |
| 3 | `upgrade_laser` | upgrade | 100K | 1.06K | 246 | 6:45 | 2:01 |
| 3 | `dropper_fanclub` | dropper | 140K | 1.38K | 319 | 7:17 | 2:11 |
| 3 | `conveyor_moving` | conveyor | 180K | 1.8K | 416 | 7:12 | 2:09 |
| 3 | `dropper_radio` | dropper | 240K | 2.34K | 540 | 7:23 | 2:12 |
| 3 | `dropper_cafe` | dropper | 310K | 3.05K | 707 | 7:18 | 2:12 |
| 3 | `dropper_broadcast` | dropper | 410K | 3.96K | 914 | 7:28 | 2:14 |
| 3 | `upgrade_spotlight` | upgrade | 480K | 5.15K | 1.19K | 6:43 | 2:00 |
| 3 | `upgrade_hologram` | upgrade | 620K | 6.7K | 1.54K | 6:40 | 2:00 |
| 3 | `dropper_stream` | dropper | 800K | 8.74K | 2.03K | 6:32 | 1:59 |
| 3 | `dropper_fanmail` | dropper | 1.2M | 11.3K | 2.6K | 7:41 | 2:17 |
| 4 | `stage_arena` | stage | 15M | 11.3K | 0 | - | 22:02 |
| 4 | `dropper_goods` | dropper | 40M | 222K | 210K | 3:09 | 58:46 |
| 4 | `conveyor_skyway` | conveyor | 100M | 444K | 222K | 7:30 | 7:30 |
| 4 | `dropper_worldtour` | dropper | 300M | 2.55M | 2.1M | 2:22 | 11:15 |
| 4 | `upgrade_fireworks` | upgrade | 800M | 6.38M | 3.82M | 3:28 | 5:13 |
| 5 | `stage_dome` | stage | 2.5B | 6.38M | 0 | - | 6:31 |
| 5 | `dropper_dome_screen` | dropper | 6B | 76.6M | 70.2M | 1:25 | 15:40 |
| 5 | `upgrade_encore` | upgrade | 20B | 230M | 153M | 2:10 | 4:20 |

무대 완공 시각(10800초 시뮬레이션): 2단계 3:22, 3단계 9:32, 4단계 36:02, 5단계 85:30
첫 구매 0:01 · 첫 연습생 0:01 · 첫 공연 0:01 · 10분 수입 비중: 생산 104K / 공연 53.1K / 세션 목표 4.16K / 출석 100 / 튜토리얼 100

#### 첫 리버스까지 구매 타임라인 (10분 이후)

| 시각 | 건물 | 비용 | 간격 |
| --- | --- | --- | --- |
| 10:10 | `dropper_photo` | 84K | 68s |
| 11:30 | `upgrade_laser` | 100K | 80s |
| 12:50 | `dropper_fanclub` | 140K | 80s |
| 14:02 | `conveyor_moving` | 180K | 72s |
| 15:00 | `dropper_radio` | 240K | 58s |
| 15:02 | `dropper_cafe` | 310K | 2s |
| 16:10 | `dropper_broadcast` | 410K | 68s |
| 17:20 | `upgrade_spotlight` | 480K | 70s |
| 18:30 | `upgrade_hologram` | 620K | 70s |
| 19:40 | `dropper_stream` | 800K | 70s |

첫 리버스 가능 20:50 · 첫 리버스까지 최대 구매 간격 80s


## 수익 구조 (예시 데이터)

원칙: **편의·외형만 판매**. 팬(재화) 판매·생산 배수·능력치·유료(로벅스) 뽑기는 없다. 가격이 정해지지 않은 상품은 상점에 `(예시)` 라벨로 표시되고, ID 가 `0` 이면 구매 버튼이 비활성화된다.

| 구분 | 키 | 이름 | 분류 | 가격(예시) | 효과 |
| --- | --- | --- | --- | --- | --- |
| 게임 패스 | `auto_collect` | 자동 수집 | 편의 | 149 R$ | 수집기에 들르지 않아도 바로 입금 (생산량 동일) |
| 게임 패스 | `vip_lights` | VIP 골드 조명 | 외형 | 99 R$ | 무대 배경 골드 조명 꾸미기 |
| 게임 패스 | `neon_pack` | 네온 조명 팩 | 외형 | 129 R$ | 네온 조명 3종(블루·그린·바이올렛) |
| 개발자 상품 | `build_boost` | 즉시 건설 | 편의 | 25 R$ | 건설 중인 무대 즉시 완공. 건설 중이 아니면 즉시 건설권으로 보관 → 다음 무대에 자동 사용 |
| 개발자 상품 | `cheer_fireworks` | 응원 불꽃놀이 | 외형 | 15 R$ | 내 무대 위 불꽃놀이 연출 1회(모두에게 보임) |
| Premium | — | Roblox Premium | 편의·외형 | Roblox 가격 | 수집기 보관 한도 2배 + 오로라 조명 꾸미기 |
| 무료 | — | 친구 초대 보너스 | 외형 | — | 초대한 사람·초대받은 사람 모두 우정 응원봉 조명 + `우정 응원단` 이름표 |
| (이름표) | — | VIP · Premium 이름표 | 외형 | — | VIP 골드 조명 패스 보유자 `VIP`, Premium 회원 `Premium` 이름표(머리 위, 우선순위 VIP > Premium > 친구) |
| **제안(비활성)** | `double_fans` | 팬 2배 | 배수(페이투윈) | 199 R$ (예시) | `Config.ProposedPasses` 에만 있음. `FeatureFlags.doubleFansPass = false`, ID 0 → 상점에 안 보이고 배수도 적용 안 됨. 소유자 결정 필요 |

모든 게임 패스·상품 ID 는 `0`(예시 데이터)이다. Premium 혜택은 `Monetization/Premium.PERKS`(편의 1 + 외형 2)이며, 상점 안에서만 세션당 한 번(튜토리얼 뒤·10분 뒤) 강조한다 — 자동 구매 창·팝업은 없다(Premium Payouts 는 Premium 회원의 체류 시간 기준이라 강요 대신 "오래 머물고 싶은" 편의·외형만 준다).

**Phase 5 에서 없앤 것**: 팬 2배 패스(`double_fans`, 생산 배수), 팬 묶음 소/대(`fans_small`·`fans_large`, 재화 판매), 행운 연습생 뽑기(`lucky_draw`, 유료 뽑기), Premium +10% 팬(생산 배수). 연습생 뽑기는 게임 안에서 번 팬으로만 하며 확률은 연습생 창에 공개한다.

**ProcessReceipt 멱등 처리**: `Lib/ReceiptProcessor` + 순수 지급 함수 `Monetization/Grants`. 같은 `PurchaseId` 반복·저장 실패 후 재시도·동시 처리·지급 함수 양보·알 수 없는 상품 모두 테스트(`ReceiptProcessor.spec`, `MonetizationPolicy.spec`, `DataSafety.spec`).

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
| 꾸미기 장착 조작(없는 아이템·미보유 아이템) | `EquipCosmetic` id 허용 목록 + 서버가 패스·Premium·초대 보유를 다시 확인 | ✅ |
| 초대 보너스 위조 | 클라이언트 값이 아닌 `GetJoinData().ReferredByPlayerId`, 자기 자신·잘못된 값 거부, 외형만 지급 | ✅ |
| 낮은 버전 서버가 새 스키마 덮어쓰기 | 미래 버전 데이터 로드 거부(락 해제 후 킥) | ✅ |
| 동시 저장 역전으로 진행 되돌리기 | `seq`/`lastWrite` 로 옛 스냅샷 기록 거부 | ✅ |
| 퀘스트 보상 반복 수령·미완료 수령 | `ClaimQuest` 1..3 정수 검증 + 레이트 리밋, 서버가 진행도·`claimed` 확인, 진행은 서버 행동으로만 | ✅ |
| 설정 원격으로 다른 필드 쓰기 | `SetSetting` 키 허용 목록(`sfx`·`reducedMotion`) + 불리언만 | ✅ |
| 손상·조작된 저장 데이터(없는 id, NaN, 타입 바꿔치기) | 로드마다 `Migrations.sanitize` + 타입 불일치 필드 기본값 복구 | ✅ |
| 새 원격을 규칙 없이 추가 | `Security.spec` 이 모든 ToServer 원격의 규칙·검증기 존재를 검사 + 서버 assert | ✅ |

## 비공개 테스트·출시 체크리스트

코드는 업로드·publish 를 하지 않는다. 아래는 사람이 Studio·Creator Hub 에서 할 일이다. **공개 전환·출시는 제환님 승인 후에만.**

### A. 비공개 테스트 (Private)

1. **계정·도구**: Roblox 계정 이메일 인증 → Studio 설치 → Rojo 플러그인 설치 → `rokit install` 후 `rojo serve`, Studio 에서 Connect.
2. **비공개 Place 게시**: 새 Place → File > Publish to Roblox. 공개 범위는 **Private**(본인·초대한 테스터만). 서버 최대 인원 **8명**(`PlotLayout.SLOT_COUNT`).
3. **Game Settings**: Security > *Enable Studio Access to API Services* 켜기(DataStore), Avatar > R15.
4. **Studio 플레이 테스트** (`Start Server + 2 Players`)
   - [ ] 입장 → 플롯 배정, 튜토리얼 배너 1/3 → 건설 → 2/3 수집 → 3/3 무료 연습생 뽑기 + 공연 → 완료 알림
   - [ ] 출석 창 자동 안내(튜토리얼 뒤), 받기 1회만
   - [ ] 캐릭터 리셋(리스폰) 시 자기 플롯 패드로 돌아옴
   - [ ] 나갔다 바로 재접속 → 데이터 유지·오프라인 보상, "데이터를 불러오지 못했어요" 킥 없음
   - [ ] 두 클라이언트로 빠르게 연타 구매 → 잔액 음수·중복 건물 없음, 레이트 리밋 알림
   - [ ] 친구 합동 공연 보너스, 리더보드 갱신
   - [ ] 언어를 English 로 바꿔 HUD·패널·월드 이름표·프롬프트가 영어로 보이는지
   - [ ] Device Emulator(휴대폰 가로·세로, 태블릿)에서 버튼이 잘리지 않고 하단 바가 두 줄로 접히는지
5. **수익화 테스트**: Creator Hub > Monetization 에서 패스 3개·상품 2개를 만들고 `Config.luau` 의 `id = 0`(`TODO(제환)`)에 입력 → Studio Test Purchase 로
   - [ ] 자동 수집·VIP 골드·네온 조명이 즉시 반영, 친구·꾸미기 창에서 장착 가능
   - [ ] 즉시 건설: 건설 중이면 완공, 아니면 "건설권 보관" 후 다음 무대 즉시 완공
   - [ ] 불꽃놀이 연출이 다른 플레이어에게도 보임
   - [ ] 같은 구매를 다시 처리해도 중복 지급 없음(출력 창 `[Receipt]` 로그)
6. **분석 확인**: Creator Hub > Analytics 에서 온보딩 퍼널(Joined → FirstBuild → FirstCollect → FirstShow)과 커스텀 이벤트(SessionStart·SessionLength 등)가 들어오는지(반영까지 수 시간 걸릴 수 있음).
7. **초대 보너스**: 테스터 계정 둘로 친구 초대 → 초대 링크로 입장 시 둘 다 `우정 응원봉` 조명 받는지.
8. **비공개 테스터 5~10명 플레이** 후 세션 길이·튜토리얼 완료율·D1 재방문을 Analytics 에서 확인하고 밸런스 수치 조정.

### B. 공개 출시 (승인 후)

1. 연령 등급 설문(Content Maturity) 작성, 설명에 비제휴 고지 문구 포함, 아이콘·썸네일은 오리지널 아트(실존 인물·로고·타 IP·브릭 모양 금지, 브리프의 금지 단어 사용 금지).
2. 가격 확정(상점의 `(예시)` 라벨이 사라졌는지 — ID 를 넣으면 실제 가격 표시).
3. 공개 범위 Public 전환 → 첫 48시간 오류 로그(Developer Console)·DataStore 오류율 모니터링.
4. DevEx 준비: 만 13세 이상, 인증 이메일, 세금 서류, DevEx 포털 정보.

## 사람이 해야 할 일

1. 위 체크리스트 A(비공개 테스트) 진행 — 특히 Studio 실행이 필요한 Services·UI 동작 확인(헤드리스로는 순수 로직만 검증됨).
2. Creator Hub 에서 게임 패스 3개(`auto_collect`, `vip_lights`, `neon_pack`)·개발자 상품 2개(`build_boost`, `cheer_fireworks`) 생성 후 ID 입력, 가격 확정.
3. 아이콘·썸네일·설명문 제작(오리지널 아트, 고지 문구 포함).
4. Analytics 대시보드에서 퍼널·세션 길이 확인 후 밸런스(`Config/Buildings.luau`, `Performance/Show.luau`, `Onboarding/Tutorial.luau`) 조정 → `lune run scripts/balance.luau` 로 목표 재검사.
5. 아래 [결정이 필요한 질문](#제환님-결정이-필요한-질문)에 답하기.

## 제환님 결정이 필요한 질문

1. **가격**: 상품 5개 가격이 모두 예시다(자동 수집 149 · VIP 골드 조명 99 · 네온 조명 팩 129 · 즉시 건설 25 · 응원 불꽃놀이 15 R$). 확정 가격은?
2. **즉시 건설(`build_boost`)을 편의 상품으로 남길까?** 건설 대기(20초~10분)를 건너뛰는 시간 단축이라 진행 속도에 약간 영향이 있다. 엄격한 "외형·편의만" 기준이면 빼도 된다.
3. **Premium 혜택**: 기존 +10% 팬(생산 배수)을 페이투윈으로 보고 *수집기 보관 2배 + 오로라 조명*으로 바꿨다. 이대로 괜찮은가?
4. **친구 초대 보너스**: 초대한 사람은 *같은 서버에 있을 때만* 즉시 받는다. 다른 서버·오프라인일 때도 받게 하려면 DataStore 대기열(다음 접속 시 지급)을 추가해야 한다. 필요한가?
5. **튜토리얼 보상·첫 연습생 무료**: 단계 보상 20·30·50 팬과 첫 뽑기 무료가 적당한가? (밸런스 표의 첫 10분 곡선 기준)
6. **첫 10분 목표**: 첫 구매 20초 이내, 10분 안 구매 8회 이상, 구매 간격 최대 90초, 소극장 3~6분, 첫 공연 3분 이내로 잡았다. 목표를 바꿀까?
7. **서버 정원 8명**이 적당한가? (플롯 8칸, 늘리면 맵이 커짐)
8. **비공개 테스트 범위**: 테스터를 누구로(인원·기간) 할지, 공개 출시 시점은 언제로 할지.
9. **ProfileStore 사용 여부**: 지금은 같은 원리의 자체 `SessionStore`(테스트 포함)다. 커뮤니티 표준인 ProfileStore 로 바꿀까?
10. **leaderstats 이름**: 플레이어 목록 열 이름이 한국어(`팬`, `리버스`)다. 영어 사용자도 고려해 영어로 바꿀까?

**품질 단계에서 추가된 결정 (소유자)**

11. **게임 정식 이름**: 지금은 가칭 "스타 무대 타이쿤 (Stage Tycoon)". 확정 이름은?
12. **팬 2배 패스**: 요청대로 설계는 했지만 생산 배수라 페이투윈이다. 기본 비활성(`FeatureFlags.doubleFansPass = false`, ID 0)으로 두었다. 켤까, 계속 뺄까?
13. **즉시 건설 유지 여부**: 3단계 건설 시간이 120초 → 30초로 줄어 즉시 건설의 가치가 4·5단계(5·10분)에만 남는다. 상품을 유지할까?
14. **게시 시점**: 비공개 테스트(TEST_GUIDE_KO.md) 후 언제 공개할지. 이 저장소는 게시하지 않는다.
15. **세션 보너스 축소**(5·10·20분치 → 3·4·6분치)와 **3단계 새 건물 7개**(이름·위치)가 괜찮은가?

## Open questions

판단이 필요했던 부분은 아래처럼 가정하고 진행했다(질문 없이 끝까지 완료하라는 지시에 따름). 바꾸고 싶으면 알려 주면 된다.

1. **시작 브랜치**: 원격에 `feat/roblox-stage-tycoon` 이 없어서 `claude/roblox-stage-tycoon-4ya5wj`(MVP 마지막 커밋 `e473b13`)에서 `feat/roblox-stage-tycoon` 을 새로 만들었고, 커밋·push 는 이 브랜치에만 했다. main push·PR·머지·공개 전환·출시는 하지 않았다.
2. **도구 설치**: 이 작업 환경에는 Rokit 이 없어 `rokit.toml` 과 같은 버전의 바이너리(Rojo 7.7.1, Lune 0.11.1, Selene 0.31.0, StyLua 2.3.0, Wally 0.3.2, luau-lsp 1.60.0)를 GitHub 릴리스에서 직접 받아 실행했다. 로컬에서는 `rokit install` 이면 된다.
3. **타입 검사 정의 파일**: `scripts/typecheck.sh` 는 luau-lsp 와 같은 태그(1.60.0)의 `globalTypes.d.luau` 를 처음 실행 때 내려받아 `build/` 에 캐시한다(커밋하지 않음). 오프라인이면 첫 실행이 실패한다.
4. **Selene std**: Roblox API 덤프 대신 저장소의 `roblox_lite.yml` 을 쓴다. 대신 luau-lsp strict 타입 검사가 Roblox API 이름·시그니처를 확인한다.
5. **Roblox 런타임 검증 범위**: Services·클라이언트 UI 는 헤드리스로 실행할 수 없어 strict 타입 검사·코드 리뷰·`rojo build` 까지만 확인했다. 순수 로직(저장·마이그레이션·영수증·튜토리얼·지표·꾸미기·밸런스·현지화)은 모두 테스트로 검증했다. Studio 플레이 테스트가 필요하다.
6. **락 타임아웃 10분**: 자동 저장 60초가 락 시각을 갱신하므로, 10분 넘게 갱신이 없으면 죽은 서버로 본다. 살아 있는 서버가 10분 넘게 저장에 실패하면 다른 서버가 락을 가져가고, 원래 서버는 다음 저장 때 `lost` 를 감지해 킥한다(복제 없음, 그 사이 진행은 유실 가능).
7. **같은 서버 재접속**: 해제 저장이 끝내 실패한 경우 마지막으로 성공한 저장 시점의 데이터로 다시 들어온다(최대 60초 진행 유실 가능, 대신 30분 잠김은 없음).
8. **데이터 버전**: 미래 버전 데이터는 로드를 거부하고 킥한다(데이터 보존 우선). 롤백 배포를 할 때는 스키마 버전을 내리지 않도록 주의.
9. **영수증 지급 함수는 양보 금지**: 지급 함수는 사본에 동기적으로 적용해야 한다. 양보하면 실패(`NotProcessedYet`)로 처리하고 아무것도 반영하지 않는다(Roblox 가 다시 호출).
10. **밸런스 시뮬레이션의 유저 모델**: 10초마다 수집, 가장 싼 건물 즉시 구매, 쿨다운마다 공연. 실제 유저는 더 느릴 수 있으므로 비공개 테스트 지표로 다시 맞춘다. 모든 수치는 예시 데이터.
11. **유료 뽑기 제거**: 행운 연습생 뽑기(로벅스)를 없앴다. 팬 뽑기는 재화를 팔지 않으므로 간접 유료 뽑기도 아니다. 확률은 계속 공개한다.
12. **즉시 건설 상품**: 편의 상품으로 남겼다(시간 단축). 건설 중이 아닐 때 사면 팬으로 바꿔 주지 않고 "건설권"으로 보관한다(재화 지급 없음).
13. **Premium**: 생산 +10% 대신 수집기 보관 2배(편의) + 오로라 조명(외형).
14. **친구 초대 보너스**: `Player:GetJoinData().ReferredByPlayerId` 로 판단. 초대한 사람은 같은 서버에 있을 때만 즉시 지급(교차 서버 지급은 미구현).
15. **분석 이벤트 이름·필드**: 커스텀 이벤트 이름은 영어 PascalCase, 필드는 `CustomField01~03` 에 짧은 라벨만. 개인 정보는 보내지 않는다.
16. **세션 목표·출석 보상은 팬(게임 재화)**: 무료 보상이므로 유지했다.
17. **leaderstats 이름**은 기존대로 한국어(`팬`·`리버스`). 월드 이름표와 UI 는 플레이어 언어를 따른다.
18. **firebase.json**: 저장소 루트가 Firebase Hosting `public: "."` 이라 `ignore` 에 `roblox/**` 가 있다(기존 변경 유지, 배포하지 않음).
19. **CI**: GitHub Actions 는 추가하지 않고 `scripts/ci.sh` 로 통일(기존 웹 배포 워크플로와 섞이지 않게).
20. **RespawnLocation**: 플롯 스폰 패드는 다른 플레이어가 무작위로 스폰하지 않도록 `Enabled = false` 다. 이 상태에서 `Player.RespawnLocation` 이 적용되는지는 Studio 에서 확인 필요(적용 안 돼도 텔레포트 보정으로 자기 플롯에 도착).
21. **새 건물 `응원 현수막`**: 2단계 8~12분 구매 공백을 메우려고 추가했다(위치 `x = -40, z = -20`, 오리지널 이름).

**품질 단계(Quality Phase 1~10)에서 가정한 것**

22. **브랜치**: `from-hwani-hq/feat-roblox-stage-tycoon` 에서 `feat/roblox-stage-tycoon-quality` 를 만들고 여기에만 push 했다(세션 기본 브랜치가 아닌, 지시받은 브랜치).
23. **리버스 계산식 유지**: "1,000,000×5^n 이 목표와 맞는지 검증 후 조정"에서 기존 테스트(`Progression.spec`)가 계산식을 고정하므로, 계산식이 아니라 3단계 곡선·세션 보너스를 조정해 목표(20~30분)를 맞췄다.
24. **첫 리버스 측정 기준**: BalanceSim 유저가 리버스 버튼이 켜지는 즉시 누른다고 보고(`stopAtRebirth`), 리버스도 "구매"로 쳐서 90초 공백을 쟀다. 느린 유저(30초마다 수집·공연 없음)는 1시간 안에 리버스하는지만 검사한다.
25. **사운드**: Roblox 클라이언트 내장 `rbxasset://sounds/electronicpingshort.wav`·`clickfast.wav`·`swoosh.wav`·`button.wav` 를 높낮이만 바꿔 쓴다(외부·업로드 음원 없음). Studio 에서 소리가 나는지 확인 필요.
26. **연출 판정은 클라이언트 스냅샷 차이**: 새 원격을 만들지 않으려고 StateSync 두 개를 비교한다(`UI/Feedback`). 같은 틱에 수집과 구매가 겹치면 수집 팝업이 생략될 수 있다(게임 결과에는 영향 없음).
27. **일일 퀘스트**: 날짜+UserId 로 결정적으로 뽑아 서버가 바뀌어도 같다. 자동 수집 보유자는 10초마다 한 번 "수집"으로 쳐서 수집 퀘스트·튜토리얼을 넘길 수 있다. 보상은 게임 재화(팬)만.
28. **v2→v3 선행 건물 채우기**: 3단계 중간에 건물이 추가돼, 기존 유저가 이미 가진 건물의 아래 단계(새 건물 포함)를 무료로 소유 처리한다(진행 막힘 방지, 약간 관대함).
29. **Premium 강조 조건**: 튜토리얼 끝 + 10분 이상 + 세션당 1회, 상점 안 문구만. 아이에게 구매를 재촉하지 않도록 자동 창은 띄우지 않는다.
30. **월드 장식**: 기존 재질(목재·유리·잔디·포장·ForceField)도 Neon·SmoothPlastic 로 바꿨다. 연습생 머리(Ball)는 캐릭터라 그대로 두었다.
31. **TEST_GUIDE_KO.md**: 아이 테스터가 보호자와 함께 비공개 테스트 서버에서 하는 5~10분 체크리스트다. 개인 정보는 받지 않는다.
