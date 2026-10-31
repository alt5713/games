# 스타 무대 타이쿤 — 품질 향상 계획 (QUALITY_PLAN)

> 브랜치: `feat/roblox-stage-tycoon-quality` (기반: `from-hwani-hq/feat-roblox-stage-tycoon`, 커밋 `48c17ba`).
> main push·PR·머지·Roblox 게시·공개 전환은 하지 않는다. 게임 패스·개발자 상품 ID 는 모두 `0`(예시 데이터).

## 1. 감사 방법

- `src`(서버 Services 10개·Lib 6개, 클라이언트 Controllers 8개·UI 2개, shared 33개)와 `tests`(스펙 23개, 목 2개, 시뮬레이터, 가상 DataModel)를 모두 읽었다.
- 도구는 `rokit.toml` 과 같은 버전(Rojo 7.7.1, Lune 0.11.1, Selene 0.31.0, StyLua 2.3.0, luau-lsp 1.60.0)을 GitHub 릴리스에서 받아 `./scripts/ci.sh` 를 그대로 돌렸다.

## 2. BEFORE 스냅샷 (Phase 1, 2026-10-31)

| 항목 | 값 |
| --- | --- |
| Lune + TestEZ 테스트 | **160 passed**, 0 failed, 0 skipped |
| 스펙 파일 (`tests/specs/*.spec.luau`) | **23** |
| Luau 스크립트 (`src`) | **59개 / 6,741줄** |
| 테스트·스크립트 Luau (`tests`·`scripts`, vendor 제외) | 30개 / 2,934줄 |
| 원격(RemoteEvent) | **14개** = ToServer 9 (`Purchase`·`Collect`·`Rebirth`·`DrawTrainee`·`SetLineup`·`PerformShow`·`ClaimDaily`·`RequestSync`·`EquipCosmetic`) + ToClient 5 (`StateSync`·`Notify`·`DrawResult`·`ShowResult`·`Celebrate`) |
| 문자열 키 | ko/en 각 133키, 코드 사용 150곳 |
| 데이터 스키마 | v2 (`PlayerData_v1` 스토어) |
| 서버 루프 | 1초 경제 틱(플레이어마다 전체 스냅샷 전송), 60초 자동 저장, 15초 세션 목표, 20초 분석 마일스톤, 120초 리더보드 |
| `Instance.new` 호출 위치 | 38곳 (구매마다 플롯의 모든 건물 모델을 지우고 다시 생성) |
| 월드 재질 | Neon 8, SmoothPlastic 1, WoodPlanks·Glass·Grass·Pavement·ForceField 각 1 |

### ci.sh 단계별 결과 (BEFORE)

| 단계 | 결과 |
| --- | --- |
| StyLua 포맷 검사 | 통과 |
| 금지어 검사 | 통과 |
| 문자열 키 검사 | 통과 (150곳, 133키) |
| Selene 린트 | 0 errors, 0 warnings |
| luau-lsp strict | 0 type errors |
| Lune + TestEZ | 160 passed |
| 밸런스 시뮬레이션 | 첫 10분 목표 충족 (소극장 3:22, 콘서트홀 11:40, 아레나 33:02, 돔 58:02) |
| Rojo build | 성공 |

### 기능 목록 (BEFORE, 새로 만들지 않고 점검·보강할 것)

| 영역 | 이미 있는 것 |
| --- | --- |
| 경제 | 드로퍼→컨베이어→수집기, 수집기 15분치 상한, 23개 건물 5단계, 리버스 1,000,000×5^n · 배수 1+0.5n |
| 오프라인 | 최대 8시간 × 25%, 1분 미만 없음 (입장 시 토스트 한 줄만) |
| 데이터 | `SessionStore` 세션 락(UpdateAsync)·지수 백오프 재시도·seq 역전 방지, v1→v2 마이그레이션, 미래 버전 거부 |
| 수익화 | 편의·외형만(자동 수집·VIP 골드·네온 팩 패스, 즉시 건설·불꽃놀이 상품), 멱등 ProcessReceipt, Premium 보관 2배+오로라 |
| 리텐션 | 3단계 튜토리얼(배너 텍스트), 7일 출석(자동 안내), 세션 목표 5/15/30/60분(토스트만, 화면에 보이는 목록 없음) |
| 연습생 | 팬 재화 뽑기(첫 회 무료), 확률 공개, 공연 쿨다운 60초 |
| 보안 | `RemoteGuard` 토큰 버킷 + `Validate` 인자 검사 + 위반 누적 킥 |
| UI | 코드로 만든 HUD·패널, 터치 64px(0.75배율 48px), ko/en |
| 연출 | 공연 색종이, 불꽃놀이, 뽑기 토스트 — **구매·완공·수집·업그레이드 연출 없음, 사운드 없음** |

## 3. 감사에서 찾은 문제

| # | 문제 | 영향 | 처리 Phase |
| --- | --- | --- | --- |
| A1 | 구매·완공·수집에 피드백이 토스트 글자뿐. 사운드 0개 | 아이들이 "눌렀는지" 모름, 손맛 부족 | 2 |
| A2 | 건설 패드가 늘 초록. 살 수 있는지·팬이 부족한지·다른 무대 건설 중인지 구분 불가 | 헛걸음, 혼란 | 2 |
| A3 | HUD·튜토리얼 배너가 `fromOffset(420, …)` 고정 폭. 320px 폭 휴대폰에서 넘침 | 모바일 가독성 | 3 |
| A4 | 글자 최소 12px | 아이·모바일에 작음 | 3 |
| A5 | 튜토리얼이 문장만 있고 "어디로" 가야 하는지 표시 없음 | 첫 3분 이탈 | 3 |
| A6 | 경제 상수가 6개 모듈에 흩어짐(Income·Offline·Rebirth·Show·Gacha·DailyLogin) | 밸런스 조정 어려움 | 4 |
| A7 | 밸런스 목표가 첫 10분만. 10분 뒤 공백(콘서트홀 건설 120초, 팬클럽 부스 모으는 시간 7:54)이 큼, 첫 리버스 도달 시각 미측정 | 중반 이탈 | 4 |
| A8 | 세션 목표가 보이지 않음, 일일 퀘스트 없음 | 재방문 동기 약함 | 5 |
| A9 | 오프라인 보상이 토스트 한 줄. 상한(8시간)에 걸렸는지 모름 | 복귀 만족도 | 5 |
| A10 | 팬 2배 패스 요청이 있었으나 Phase 5 정책상 페이투윈 → 설계만 필요. Premium Payouts 친화 훅 부족 | 결정 필요 | 6 |
| A11 | 손상 데이터(건물 id 오타, NaN 레벨, 이상한 라인업)를 숫자 5개 필드 외에는 정리하지 않음 | 로드 후 오류 가능 | 7 |
| A12 | 구매마다 플롯 전체 모델 재생성(23개 × 2~3 파트) | 인스턴스 churn, 복제 트래픽 | 8 |
| A13 | 새 원격이 생기면 규칙 등록을 테스트가 강제하지 않음(서버 assert 만) | 보안 회귀 | 8 |
| A14 | 월드가 빈 바닥 + 건물. 무대 조명·장식 없음, 재질 혼재(목재·유리·잔디) | 첫인상 | 9 |
| A15 | README 실행법에 Studio 연결 단계가 짧음, 아이 테스터용 안내 없음 | 테스트 진행 | 10 |

## 4. Phase 별 개선 목록

| Phase | 내용 | 새/확장 스펙 |
| --- | --- | --- |
| 1 | 이 문서(감사·BEFORE) | — |
| 2 | `Config/Effects`(연출 파라미터), `UI/Feedback`(스냅샷 차이 → 구매·완공·수집·업그레이드 이벤트), `HudModel.padState/actionState`(구매 가능/부족/건설 중/쿨다운, 색+글자), EffectsController 스케일 펀치·파티클·Roblox 기본 사운드, "+팬" 팝업 | `Feedback.spec`, `HudModel.spec` 확장 |
| 3 | `UI/Layout`(Scale UDim2·최소 글자 14), HUD·배너 Scale 레이아웃, `Tutorial.hint` 화살표·하이라이트·짧은 문장, 문구 정리 | `UiLayout.spec` 확장, `Engagement.spec` 확장 |
| 4 | `Config/Economy` 로 상수 통합, BalanceSim 첫 리버스·장기 구매 간격 측정, 목표 추가 후 수치 조정 | `Economy.spec`, `Balance.spec` 확장 |
| 5 | `Rewards/DailyQuests`(일일 퀘스트 3개), 퀘스트 패널(세션 목표 포함), `Offline.summary` + 복귀 안내 창 | `Quests.spec`, `Rewards.spec` 확장 |
| 6 | `Monetization/Premium` 훅, VIP·Premium 이름표 외형, `Config.ProposedPasses.double_fans`(기본 비활성 플래그) | `MonetizationPolicy.spec` 확장 |
| 7 | 스키마 v3(퀘스트·설정 필드), `Migrations.sanitize`(손상 데이터 정리), 재시도·락 재점검 | `DataSafety.spec` 확장 |
| 8 | 증분 렌더(`Tycoon/RenderPlan`), 연출 인스턴스 예산, 새 원격 규칙·검증, 모든 ToServer 원격 규칙 존재 테스트 | `Security.spec` 확장, `RenderPlan.spec` |
| 9 | `World/Decor`(Part·Wedge·Cylinder, Neon·SmoothPlastic 만), 무대 조명·관객석·가로등, 재질 통일 | `Decor.spec` |
| 10 | README(Rojo 빌드·Studio 열기), `TEST_GUIDE_KO.md`, 이 문서 AFTER 표 | — |

## 5. AFTER (Phase 10, 2026-10-31)

### 전후 비교

| 항목 | BEFORE | AFTER |
| --- | --- | --- |
| Lune + TestEZ 테스트 | 160 | **236** (+76, 실패 0) |
| 스펙 파일 | 23 | **28** (`Feedback`·`Economy`·`Quests`·`RenderPlan`·`Decor` 신규, 7개 확장) |
| Luau 스크립트 (`src`) | 59개 / 6,741줄 | **72개 / 9,582줄** |
| 테스트·스크립트 Luau | 30개 / 2,934줄 | 35개 / 4,058줄 |
| 원격 | 14 (ToServer 9 + ToClient 5) | **17** (ToServer 11 + ToClient 6) — 새 ToServer 2개 모두 `Remotes.Rules` + `Validate` |
| 문자열 키 (ko/en) | 133키 · 사용 150곳 | **192키 · 사용 227곳** (ko/en 동기화 유지) |
| 데이터 스키마 | v2 | **v3** (+ 매 로드 `sanitize`) |
| 건물 | 25 | **32** (3단계 5 → 12) |
| 첫 리버스 가능 시각 (BalanceSim) | 17:02 (15분 보너스로 한 번에 열림) | **20:50** (목표 20~30분) |
| 10분 이후 최대 구매 공백 | 262초 | **80초** (목표 90초 이하) |
| 무대 완공 (리버스 없이) | 소극장 3:22 · 콘서트홀 11:40 · 아레나 33:02 · 돔 58:02 | 3:22 · **9:32** · 36:02 · 85:30 (리버스가 전제) |
| 구매 시 모델 재생성 | 플롯 전체(모든 건물·패드) | **바뀐 모델·패드만** (`RenderPlan`) |
| 연출 | 공연 색종이·불꽃놀이·토스트 | + 스케일 펀치·파티클·사운드 7종·`+팬` 팝업·업그레이드 고리, 연출 파트 예산 120 |
| 버튼 상태 표시 | 공연 쿨다운 숫자, 비활성 회색 | 패드·공연·수집·출석·뽑기·리버스 모두 **색 + 글자** |
| 레이아웃 | HUD·배너 고정 420px, 최소 글자 12 | **Scale + 상한**, 최소 글자 14, 320px 폭 휴대폰까지 검사 |
| 온보딩 | 배너 문장 | + 월드/화면 화살표·하이라이트·짧은 문장, 튜토리얼 뒤 3분 안내 |
| 리텐션 | 출석, 숨은 세션 목표, 오프라인 토스트 | + **일일 퀘스트 3개**, 세션 목표 표시, **복귀 안내 창** |
| 수익화 | 편의·외형 5개 (ID 0) | 같음 + 이름표 외형, Premium 훅, 팬 2배는 **비활성 제안** (모든 ID 0, `예시 데이터`) |
| 월드 재질 | Neon·SmoothPlastic·목재·유리·잔디·포장·ForceField | **Neon·SmoothPlastic 만** + 장식(플롯당 25파트, 로비 10파트) |

### ci.sh 단계별 결과 (AFTER)

| 단계 | 결과 |
| --- | --- |
| StyLua 포맷 검사 | 통과 |
| 금지어 검사 | 통과 |
| 문자열 키 검사 | 통과 (227곳, 192키) |
| Selene 린트 | 0 errors, 0 warnings |
| luau-lsp strict | 0 type errors |
| Lune + TestEZ | **236 passed**, 0 failed |
| 밸런스 시뮬레이션 | 첫 10분 + 첫 리버스 목표 모두 충족 |
| Rojo build | 성공 |

### 헤드리스로 확인하지 못한 것 (Studio 확인 필요)

- 클라이언트 연출(펀치·파티클·사운드 재생·팝업), 튜토리얼 화살표 위치, 이름표, 월드 장식·조명의 실제 모습 — strict 타입 검사·빌드·코드 리뷰까지만 확인. 판정 로직(`Feedback`·`HudModel`·`Tutorial.hint`·`Layout`·`Decor`·`RenderPlan`)은 모두 테스트됨.
- 기본 사운드 파일(`rbxasset://sounds/*`)이 모든 플랫폼에서 재생되는지.
- 체크리스트: [`TEST_GUIDE_KO.md`](TEST_GUIDE_KO.md) (아이 테스터) · README "비공개 테스트·출시 체크리스트" (개발자).
