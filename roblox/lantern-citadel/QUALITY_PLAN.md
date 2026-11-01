# 등불 성채(가칭) — 품질 올리기 계획 (QUALITY_PLAN)

> StarRoad 게임개발센터 · 브랜치 `feat/roblox-lantern-citadel-quality`(시작점 `from-hwani-hq/feat-roblox-lantern-citadel` 6c64da8)
> 커밋 규칙 `quality(lantern-citadel): phase N - 요약`, Phase 마다 `./scripts/ci.sh` 통과 후 push. 게시·공개·PR·머지 없음.
> 가격·ID 는 지금처럼 `0` + "예시 데이터". 연령 등급 목표 "약함(Mild)" 그대로.

## 1. 감사(Phase 1) — 읽은 것

README 전체(폴리싱 1차 요약·밸런스·수익·질문 14개·Open questions), `default.project.json`·`test.project.json`·`rokit.toml`,
`scripts/`(ci.sh·typecheck.luau·readme_tables.py), `src/server`(서비스 15·엔진 7·렌더 4), `src/client`(컨트롤러 11·UI 2),
`src/shared`(34 모듈), `tests/`(스펙 13·서버 흐름·스모크·시뮬레이터 3·목업), `docs/pvp-consent-design.md`. `tools/` 폴더는 없음.

### 이미 있는 것(새로 만들지 않고 점검·보강만)

| 영역 | 이미 있음 | 위치 |
|---|---|---|
| 저장 | UpdateAsync 세션 잠금 + 하트비트 만료, 재시도(로드 6·저장 3·퇴장 5), 고아 잠금 인수, **v4** 마이그레이션 체인, 새 버전 거부, 로드 시 보정 | `Engine/SessionStore`, `Data/ProfileMigrations` |
| 결제 | `ProcessReceipt` 단일 지정, PurchaseId 멱등, 정책 검사기(페이투윈·유료 랜덤 적발), 예시 가격 표시 | `ReceiptProcessor`, `MonetizationPolicy` |
| 보안 | 원격 16개 전부 규칙(인자 검증 + 토큰 버킷), 위반 누적 킥, 서버 권위 히트 판정, 이동 검사 | `Remotes`, `RemoteGuard`, `MoveCheck` |
| 첫 세션 | 튜토리얼 3단계(서버 관찰), 추천 목표 4개, 등불 출석 7칸, 친구 외형 보너스, 온보딩 퍼널 9단계 | `Retention`, `Funnel` |
| 전투 | 3연타·강공격·구르기 무적·가드·쳐내기·물약·락온, 보스 8패턴 2페이즈, 중간 보스 4패턴, 예고 ≥ 0.6초 + "지금!" | `Combat/*`, `Enemies/*` |
| 협동·PvP | 같은 서버 소환(도우미 2), 보상 장부, **동의형 결투** + 신규 유저 보호 | `Party`, `Rewards`, `Duel` |
| UI | 한/영 문자열 표(247키 동기화 테스트), 모바일 터치 버튼 배치 계산(10개 화면 테스트) | `Locale/Strings`, `UI/TouchLayout` |

### 찾은 빈 곳(이번 품질 작업 대상)

1. **손맛**: 사운드 0개, 파티클 0개. 숫자 팝업은 화면 가운데 글자 하나(겹치면 덮어씀). 버튼은 기력 0·물약 0·후딜에도 같은 모양. 적 처치 효과는 파트 N개 + `task.wait` 루프(인스턴스·스레드 많음).
2. **UI**: 클라이언트 UDim2 의 오프셋 사용 25곳 vs Scale 13곳, `MinTextSize` 0곳(`TextScaled` 글자가 아주 작아질 수 있음), 닫기 버튼 40×34(48px 미만), 튜토리얼은 위쪽 글 한 줄뿐(화살표·하이라이트 없음).
3. **밸런스**: 난이도 숫자가 `Tuning`·`MobDefs`·`BossDefs`·`Layout` 에 흩어짐. 시뮬레이션은 10분만 보고, "같은 구간에서 5번 넘게 잠듦" 같은 막힘 검사가 없음.
4. **리텐션**: 일일 퀘스트 없음, 복귀 안내 없음, 추천 목표 4개를 다 하면 다음 목표가 사라짐.
5. **수익화**: VIP 외형·Premium 전용 훅 없음, 애매한 상품을 끄고 켤 플래그 없음.
6. **저장**: 새 필드(퀘스트·복귀·VIP 등)를 위한 다음 버전 필요, 손상 데이터 테스트가 필드 단위로만 있음(무작위 손상 없음).
7. **성능**: HUD `refresh` 가 Heartbeat 마다 적 폴더 전체를 돎, 서버 `Fx.burst` 가 조각마다 파트 + 스레드.
8. **월드**: 회색 상자 맵, 등불 빛·안개·조명이 단순(Atmosphere 없음).
9. **도구**: 이 작업 환경에 `luau-analyze`·`luau-lsp` 바이너리를 받을 수 없음(GitHub 릴리스 다운로드 차단, 소스 빌드는 허용 안 됨) → CI 의 strict 타입 검사 단계는 **건너뜀으로 표시**(원래 ci.sh 동작). 대신 공용 모듈은 기존 strict 규칙(타입 주석·`any` 최소)을 그대로 지켜 작성.

## 2. BEFORE 스냅샷 (시작점 6c64da8, 이 환경에서 측정)

| 항목 | 값 |
|---|---|
| 단위 테스트(TestEZ `it`) | **179** 통과 / 0 실패 |
| 서버 흐름 검사 | **23** |
| 클라이언트 스모크 검사 | **7** |
| 전체 검사 수 | **209** |
| 스펙 파일 수 | **13** |
| Luau 스크립트 수 | src **80**(shared 34·server 30·client 15·character 1) + tests **25**(vendor 제외) = **105**(+ scripts 1 = 컴파일 검사 106) |
| 줄 수 | src **13,705** · tests **6,496** |
| 원격 수 | ToServer **16** + ToClient **8** = **24** (규칙 16/16) |
| 문자열 키 | ko **247** = en **247** |
| Sound / ParticleEmitter | **0 / 0** |
| Heartbeat·RenderStepped 연결 | **5** |
| 클라이언트 오프셋 UDim2 / Scale UDim2 / MinTextSize | **25 / 13 / 0** |
| 기능 목록 | 등불 3·구역 8·잡몹 3종 8마리·중간 보스 1·보스 1(8패턴)·결투장·튜토리얼 3단계·추천 목표 4·출석 7칸·친구 보너스·협동·결투·타임어택 순위·외형 상점(패스 3·상품 5)·한/영 |

**CI 각 단계(BEFORE)**

| 단계 | 결과 |
|---|---|
| StyLua 포맷 검사 | 통과 |
| 금지어 검사 | 통과(0건) |
| 비밀값 검사 | 통과(0건) |
| Selene | 0 errors · 0 warnings |
| Luau 컴파일 | 106 파일 · 0 실패 |
| luau-analyze strict | **건너뜀**(도구 없음 — 위 9번) |
| Lune + TestEZ 단위 | 179 통과(2.6초) |
| 스모크 | 7 통과 |
| 서버 흐름 | 23 통과 |
| `rojo build` | 성공 |
| 밸런스 표(`lune run tests/balance.luau 60`) | 성공(7.1초) |

## 3. Phase 별 개선 목록

| Phase | 할 일 | 테스트 |
|---|---|---|
| 2 손맛 | `Config/Feel`(사운드·팝업·펀치·파티클 수치) + `Game/Feel`(버튼 상태·연출 계획 순수 함수). 클라이언트 `Juice`(기본 제공 소리 + 음 배열 합성, 쌓이는 숫자 팝업, UIScale 펀치, 카메라 흔들림, 불씨 파티클, 번쩍임, 예고 바닥 깜빡임), `ActionBar`(가능/부족/없음/쿨다운/막힘 = 색 + 글자, 10Hz). 서버 `Fx.burst` 를 ParticleEmitter 한 개로 | `feel.spec` |
| 3 UI | `UI/Readability` 규칙(터치 48px·글자 최소 14) + `Make` 에 MinTextSize·최소 크기, HUD Scale 레이아웃, 닫기 버튼 48px, 첫 3분 온보딩(`Game/Onboarding`: 화살표 대상·하이라이트·짧은 문장) + 클라이언트 `Guide` | `ui.spec` 확장, 스모크 |
| 4 밸런스 | `Config/Curves` 에 비용·수입·난이도 곡선 모음, 30분 시뮬레이션, 구간별 잠듦 ≤ 5, 처음 해 보는 아이 첫 보스 도달 100%, 곡선 단조성·벽 검사, 필요하면 "등불의 응원"(같은 구간 3번 잠들면 예고 길게·물약 +1, 무료) | `curves.spec` |
| 5 리텐션 | 일일 퀘스트 3개(`Game/DailyQuests`, UTC 날 결정적), 일일 보상 패널, 복귀 안내 창(3일 이상), 다음 목표 항상 보이기(목표 다 하면 퀘스트·타임어택으로), 프로필 v5 | `quests.spec` |
| 6 수익화 | VIP 외형 패스, Premium 전용 외형 훅(MembershipType), 게임 재화(불씨) 전용 뽑기는 **기본 꺼짐 플래그**, 애매한 상품 `enabled = false` + 결정 목록, 정책 검사기 확장(유료 뽑기·능력치 금지) | `monetization.spec` 확장 |
| 7 저장 | 재시도 백오프·세션 락 재점검, 새 필드 v6, 무작위 손상(퍼즈) 데이터 → 항상 유효 프로필, 마이그레이션 체인 전 버전 | `persistence.spec` 확장 |
| 8 성능·보안 | 새 원격 레이트 리밋 + 검증 등록, 모든 원격 규칙 상한 검사, HUD·Guide 루프 스로틀, 인스턴스 생성 최소화(풀) | `security.spec` 확장 |
| 9 월드 | 원시 도형(Part·Wedge·Cylinder, Neon·SmoothPlastic)만으로 성채·회랑·결투장 장식, Atmosphere·안개·등불 빛, 스터드 표면 금지 검사 | `world.spec` |
| 10 마무리 | 전 단계 통과, README(Rojo 빌드·Studio 열기), `TEST_GUIDE_KO.md`, 아래 AFTER 표 | – |

<!-- AFTER 섹션은 Phase 10 에서 채운다 -->
