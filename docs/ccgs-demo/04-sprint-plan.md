# Sprint 001 — Tiny Dash v1.1 (2026-10-28, 한 세션)

작성: producer 관점, `/sprint-plan new` (데모 모드, 질문 없이 진행). 리뷰 모드 `solo`(lite install) — 다만 요청에 따라 producer 서브에이전트로 일정 점검을 한 번 받았다 (§8). 코드 변경 없음, 이 파일만 작성.

## 0. 숫자 읽는 법

- 분(minute) 추정은 **내 추정(estimate)** 이다. 측정이 아니다. 사람 개발 속도 데이터 없음.
- 코드 크기는 `wc -c` 실측 (2026-10-28 작업 트리): HTML+CSS+JS 합계 **82,567 B** (`index.html` 4,046 / `css/style.css` 9,500 / `js/*.js` 69,021). 상한 100 KB → 보수적으로 100,000 B 가정 → 여유 **17,433 B**. vendor는 별도: `vendor/three.min.js` 603,445 B, `fonts/fredoka-one.woff2` 15,596 B.
- 밸런스 효과 수치는 `02-balance-check.md` §5의 **계산 추정**이다. 적용 후 `npm run measure`로 다시 재기 전에는 효과를 주장하지 않는다.
- 시드 고정(`measure.mjs`의 Math.random 12345) 측정이라도 통나무 개수·강 확률을 바꾸면 난수 소비 순서가 달라져 **BEFORE와 같은 맵이 아니다.** AFTER 수치는 "참고 비교"로만 쓴다.

## 1. Sprint Goal

Tiny Dash v1.1: 알려진 버그 9개를 모두 닫고, "내일 또 올 이유"(오늘의 목표·최고 기록·플레이로 얻는 스킨)와 손맛(흔들림·파티클·소리·음소거), 폰 터치(탭=전진, 겹침 없음), 꺼진 상태의 광고 자리표시자를 넣고, 단위·스모크 테스트가 초록인 상태로 만든다. 돈으로 바뀌는 것은 없다.

## 2. Goal Prerequisites

목표는 "플레이해서 보여줄 수 있는 것"이므로 실행에 필요한 것을 점검했다 (엔진 씬 파일 검색은 해당 없음 — Web 프로젝트, 진입점은 `public/tiny-dash/index.html` + `js/main.js:5`).

| 보여주는 데 필요한 것 | 상태 |
|---|---|
| 실행 진입점 `index.html` + `main.js` | exists |
| `config.js`, `logic.js`가 브라우저에서 로드됨 | **missing → S0이 만든다** (`index.html:94-99` 스크립트 목록에 둘 다 없음, 직접 확인) |
| 로컬 Three.js / 폰트 (오프라인) | exists (`vendor/three.min.js`, `fonts/fredoka-one.woff2`, `index.html:14`) |
| 테스트 러너 설정 | exists (`vitest.config.js`, `playwright.config.js`, `tools/serve.mjs`) |
| 테스트 파일 | **missing → S1·S8이 만든다** (`tests/unit/`엔 `helpers.js`뿐, `tests/smoke/` 비어 있음; `npx vitest run` → "No test files found", 종료 코드 1 — 실행 확인) |
| 스토리 백로그 `docs/production/epics/` | **없음.** 이 계획은 스킬 기본(BLOCKED)과 달리 요청에 적힌 4개 입력 문서에서 스토리를 직접 만든다 |

## 3. Capacity — 솔직한 판정

| 항목 | 분 |
|---|---:|
| 요청한 상자 (구현) | 60 |
| **Must 합계 (아래 §5, 최소 형태로 전부 포함)** | **90** |
| Should (밤 스킨 1 + 왕관 3 + 이어하기 실제 부활 6 + 효과음 변형 2) | 12 |
| 버퍼 | 없음 (추정에 포함 안 함) |

**60분 안에 요청 전체는 들어가지 않는다.** 근거: `01-quick-design.md` §7이 이미 B2·B4·B7·광고 없이 60분이었고, 거기에 B2, 광고 컴포넌트, 튜닝, 해금표 정리, 스모크 테스트 확장이 더해졌다. 반면 B1·B4·B7·B8·B9는 이미 끝났다. producer 점검은 전체 약 95분, 컷 후 약 70분으로 봤다 (실행 없이 코드 읽기만 한 의견). 내 합계는 §5의 표대로 Must 90분이다. 두 숫자가 다르니 **90분 쪽을 약속하고, 60분에서 멈춰야 하면 §6 컷라인을 쓴다.**

## 4. 이미 끝난 것 (읽어서 확인함)

| 항목 | 확인한 코드 | 판정 |
|---|---|---|
| B1 게임오버 타이머 | `game.js` `resetGame`에서 `clearTimeout(this._gameOverTimer)`, `triggerGameOver`에서 id 저장 + `if (this.isGameOver)` 가드 | 완료 (재현은 S8의 Playwright로) |
| B4 geometry 누수 | `removeObject()`가 `traverse`로 `geometry.dispose()`; 레인·플레이어·허리케인 제거에 사용 | 코드 완료, **측정 확인은 S9** (`measure`의 `geometryLeak`: 이전 2,887 → 7,143) |
| B7 오프라인 | `index.html:14` 로컬 `vendor/three.min.js`, CDN·Google Fonts 링크 제거, `style.css` `@font-face` 로컬 | 완료. `tools/offline-check.mjs`가 있음 → S9에서 실행 |
| B8 주석 | `game.js:79` 제3자 게임 이름 제거 | 완료 (금지어 grep은 S1의 단위 테스트가 지킨다) |
| B9 랜덤 테마 저장 | `resetGame`: `setTheme(randKey, false, false)` | 완료 |
| B5/B6 1차 | `style.css` `@media (max-width: 600px)` HUD 축소, D-pad `bottom: calc(14px + …)`, 독 `bottom: calc(150px + …)` | **1차만.** 겹침이 실제로 없는지는 S4·S8이 재서 확인 |
| `config.js` | `ADS_ENABLED:false`, 슬롯 둘 다 `false`, `Object.freeze`, 실제 ID·URL 없음 | 완료 |
| `logic.js` 초안 | 저장·날짜·목표·해금·`canMoveTo`·광고 헬퍼·흔들림 | **해금표 정리 필요** (S1) |
| 테스트 설정 | `vitest.config.js`, `playwright.config.js`(포트 4173), `tools/serve.mjs`, `tests/unit/helpers.js` | 완료 |

## 5. 스토리와 수용 기준

표기: **[V]** Vitest, **[P]** Playwright, **[M]** 수동. 새 수치는 모두 target(not measured).

### 해금표 정리 결정 (S1 전제)

`logic.js:87-93`의 `UNLOCKS`는 **기존 캐릭터 4종을 잠근다** (duckling 누적 20, hen 목표 1, pig 누적 150, penguin 최고 60). 이건 `03-economy-plan.md` §4 "기존 캐릭터 5종 영구 무료"와 충돌하고, `01-quick-design.md` §3-B(스킨 3종)와도 다르다. 두 문서가 충돌하면 01이 우선(01 헤더) → **스킨 3종으로 교체한다:**

| id | 조건 | `logic.js` 규칙 키 |
|---|---|---|
| `gold` | 최고 기록 ≥ 30 | `{ best: 30 }` |
| `night` | 누적 레인 ≥ 300 | `{ lifetimeLanes: 300 }` |
| `crown` | 목표 달성 서로 다른 날 ≥ 3 | `{ goalsDone: 3 }` |

캐릭터 5종은 항상 선택 가능. `none`(기본 외형)도 항상 가능.

### US-1 — 버그 B2·B3·B10 + 밸런스 튜닝 (S2)
- [ ] B2: `move()`가 `canMoveTo(nextX, nextZ, this.score, !!targetLane, hasTree)`를 쓴다. 시작 후 ArrowDown 8번 → `playerGrid.z`가 `-3` 미만으로 내려가지 않음 [P]. (`resetGame`이 레인을 -5부터 만든다: `game.js:483`.) 나무에 막혔을 때 범프 애니메이션은 유지.
- [ ] B3: `score + bonusScore > 0`이면 T 키(`game.js:277-280`)와 테마 배지(`game.js:195-198`)가 무시됨; 0일 때만 테마 변경 [P].
- [ ] B10: `localStorage` 직접 호출 8곳(`game.js:27,31,32,141,154,176,218,507`)을 `safeGet/safeSet`로. `highScore`는 `loadSave`/`applyRun` 경로로 옮김. `getItem/setItem`이 던지는 상태에서 로드 → 콘솔 에러 0, 게임 시작 [P].
- [ ] 튜닝(전부 `02-balance-check.md` §5): 허리케인 속도 `dt * 7` → `3.5` (`game.js:628`); 통나무 수 `+2` → `+3` (`lane.js:120`, 즉 3~4개); 강→강 `0.45` → `0.35` (`lane.js:21`); `LOOP_SPEED_BOOST` `0.15` → `0.10` (`constants.js:102`); 속도 배수 상한 `Math.min(1.6, 1 + LOOP_SPEED_BOOST * loop)` (`game.js:375`).
- [ ] 튜닝 값은 코드에서 한 곳씩 바뀌고, 바꾸지 않는 값(차 속도, 기차, 점프 0.17초, 허리케인 대기 18초)은 diff에 없음 [M].

### US-2 — 오늘의 목표 · 최고 기록 · 스킨 로직 (S1, S3)
- [ ] [V] `localDateString`: `new Date(2026,0,5,23,59)` → `'2026-01-05'`, `new Date(2026,0,6,0,0)` → `'2026-01-06'`; `TZ=Asia/Seoul`에서 `new Date(2026,0,5,1,0)` → `'2026-01-05'` (UTC 함정).
- [ ] [V] `applyRun`: 같은 날짜면 같은 목표(`dailyGoalFor` 결정적); 목표 달성은 하루 1회(`goalsDone` 중복 증가 없음); 날짜가 바뀌면 `daily`가 새로 시작; `newBest = total > best`.
- [ ] [V] 해금 경계: best 29/30, lifetimeLanes 299/300, goalsDone 2/3; 저장을 지워도 best로 계산되는 `gold`는 유지.
- [ ] [V] `loadSave`: 손상 JSON, `null`, `getItem`이 던지는 저장소 → 기본값. `writeSave`가 던지는 저장소에서 `false` 반환, 예외 없음. 옛 `tinydash_highscore`가 있으면 `best`로 이전.
- [ ] [V] `nextSkinProgress(save)` → 가장 가까운 잠긴 스킨의 `{id, have, need}`, 모두 해금이면 `null` (신규, S1).
- [ ] 게임 오버 모달에 한 줄씩: 오늘 목표 진행(`goalProgress`) 또는 "달성!", 다음 스킨까지, 새 기록이면 `NEW BEST!`. 한국어. HUD 최고 기록 표시 유지 [M].
- [ ] 진행은 사망 시 1번만 저장 (`applyRun` → `writeSave`) [P: 저장값 확인].

### US-3 — 스킨 (S6)
- [ ] `gold`: 몸 재질을 **복제**해 색만 곱함 (공유 재질 오염 금지, `01` §3-B). 🎨 버튼이 해금된 스킨만 순환; 선택 저장 `tinydash_skin`; 잠긴 값이 저장돼 있으면 `none`으로 시작 [P].
- [ ] 히트박스 불변: `Box3.setFromObject(game.player)` 크기가 `none`과 오차 1e-6 이내 (캐릭터 5종 × 켠 스킨) [P].
- [ ] Should: `night`(어두운 tint), `crown`(별도 메쉬 — 플레이어의 자식이 아님, `01` §3-B).
- [ ] 점수·속도·히트박스·난이도·가격 표시 변화 0 (`AGENTS.md` 수익화 규칙) [M].

### US-4 — 손맛 (S5)
- [ ] 화면 흔들림: 사망 시 카메라 오프셋(0.25, 280ms target), `lerp`와 충돌하지 않게 "이전 오프셋 빼기 → lerp → 새 오프셋 더하기"(`game.js:763-764`); `prefers-reduced-motion: reduce`이면 0. 400ms 뒤 오프셋 0 [P].
- [ ] 파티클: 고정 풀 48개, geometry 1개 공유, 이벤트마다 새 객체 생성 금지. 최소 형태 = 사망 버스트 + 목표 달성 버스트(착지 먼지는 Should). `stepParticle(p, dt)` 순수 함수 [V]: `life` 감소, `y`는 0 아래로 안 감, `life <= 0` → `dead`. 20번 죽고 재시작해도 `particlePool.length === 48` [P].
- [ ] 소리: 기존 7종 유지 + 신규 `playChime('best'|'goal')` 1개(오디오 파일 없음, `OscillatorNode`). 오디오 파일 요청 0건 [P].
- [ ] 음소거: HUD 🔊/🔇 버튼 + `M` 키; `sound.isMuted`(`sound.js:7`) 설정; 저장 `tinydash_muted`(`logic.js` 초안의 `save.muted` 필드는 쓰지 않는다 — 토글 즉시 저장해야 하므로 별도 키). 새로고침 후 유지, 아이콘 동기화 [P].

### US-5 — 모바일 터치 (S4)
- [ ] `classifyGesture(dx, dy, dtMs, startedOnUi)` 순수 함수 [V]: (0,0,100)→tap; (30,0,100)→tap; (31,0,100)→right; (0,-31,100)→up; (0,31,100)→down; (-31,5,100)→left; (5,5,400)→none; `startedOnUi`→none.
- [ ] 빈 곳 탭 → `playerGrid.z` +1; D-pad 버튼 탭 → +1 (이중 이동 없음: `game.js:311`의 D-pad 핸들러가 `stopPropagation`하므로 window 핸들러가 이전 터치 좌표를 재사용하지 않게 capture 단계에서 시작 대상을 기록); 스와이프 40px → 해당 방향 1칸 [P, 390×844 터치 에뮬레이션].
- [ ] 겹침 없음: 390×844 **와 360×640** 에서 `#score`, BEST, 테마 배지, 스테이지, 음소거, 캐릭터 독, D-pad 사각형이 쌍별로 교차 0, 모두 뷰포트 안, 테마 배지 높이 < 폭(한 글자씩 줄바꿈 없음), D-pad 버튼 ≥ 44×44 px [P]. 360×640은 "겹침 없음" 요구의 유일한 증거라 **컷하지 않는다.**

### US-6 — 광고 자리표시자, 기본 꺼짐 (S7)
- [ ] 새 `js/ads.js`(DOM은 `document`를 인자로 받는 팩토리): `ADS_ENABLED` 또는 슬롯 플래그가 꺼져 있으면 **DOM 요소 0개, 네트워크 요청 0건, 외부 스크립트 0개** [P, 기본 상태].
- [ ] 켜진 설정(테스트에서 별도 cfg 객체를 넘김)에서만: 배너 자리는 게임 오버 모달이 열렸을 때만, `.modal-box` 아래, 공간 부족이면 숨김; "이어하기" 버튼은 `#restart-btn` **아래**, 한 판당 1회(`canOfferContinue`), 재시작을 막지 않음 [V + P with test cfg].
- [ ] 이어하기 보상은 "같은 판 계속"뿐(점수·속도·목숨 이점 없음, 무적 2초 = `config.js` `INVULN_SEC`, 예시 데이터). Must는 컴포넌트와 클릭 훅(로그만 남기는 스텁)까지; 실제 부활(`continueRun`)은 Should.
- [ ] [V] 기본 설정에서 `ADS_ENABLED === false`, 모든 슬롯 `false`, 객체 freeze; 설정·`ads.js` 문자열에 `ca-pub`, `http`, `<script` 없음 (실제 ID 유입 방지).

### US-7 — 회귀·규칙 (S8, S9)
- [ ] [P] 로드 후 콘솔/페이지 에러 0 (기준: `before.md` 0/0). 방향키·WASD·1–5·R·Space/Enter 기존대로.
- [ ] [P] 오프라인: 외부 요청을 모두 막은 상태에서 게임 시작 (`tools/offline-check.mjs`와 같은 방식).
- [ ] [P] B1: 사망 직후 650ms 안에 Enter → 800ms 뒤 `#modal-overlay`가 `display:none`, `isGameOver === false`. B9: 테마 `snow` 저장 후 5번 죽고 재시작 → `tinydash_theme === 'snow'`.
- [ ] [V] `public/`에 금지어(`공식|official|crossy|길건너|grok|그록|collab`) 0건.
- [ ] [V] 점수 공식 `score + bonusScore` 불변, 스테이지 보너스 10 (`constants.js:101`).

## 6. 작업 순서와 분 (Must, 합계 90분)

| ID | 작업 | 분 | 선행 | 스토리 |
|---|---|---:|---|---|
| S0 | `index.html`에 `config.js`, `logic.js`(그리고 S7 이후 `ads.js`)를 `game.js` 앞에 추가; `npm install` 확인; §4 완료 항목을 코드로 재확인; `tools/offline-check.mjs` 1회 | 4 | — | 전제 |
| S1 | `logic.js` 정리: `UNLOCKS` → gold/night/crown, `nextSkinProgress`, `classifyGesture`, `stepParticle` 추가; `tests/unit/logic.test.js`, `tests/unit/guards.test.js`(금지어·ads 기본값) 작성 | 15 | S0 | US-2, 4, 5, 6, 7 |
| S2 | `game.js` B2·B3·B10 + 튜닝 5곳 | 12 | S1 | US-1 |
| S4 | 터치: capture-phase `touchstart`(시작 대상 기록) + 탭/스와이프 `classifyGesture` 연결; 모바일 CSS 마무리(1차 보정); 스모크 케이스를 **이때 같이** 작성 | 8 | S1 | US-5 |
| S3 | 저장·목표·모달·HUD: `triggerGameOver`에서 `applyRun`/`writeSave`, 모달 마크업(목표·다음 스킨·NEW BEST), `index.html`·CSS | 9 | S1, S2 | US-2 |
| S5 | 손맛: 흔들림 4 + 파티클(사망·목표 2종, 풀 48) 4 + 음소거 버튼·`M` 키·`playChime` 4 | 12 | S3 | US-4 |
| S6 | 스킨 `gold`: 재질 복제 tint, 🎨 순환 버튼, `tinydash_skin`, 히트박스 테스트 | 6 | S3 | US-3 |
| S7 | `js/ads.js` 컴포넌트(배너 + 이어하기 버튼, 플래그로만 생성, 이어하기는 로그 스텁) + 테스트 | 5 | S3 | US-6 |
| S8 | Playwright 스모크 나머지(§5 [P] 항목들; S4·S7 케이스는 이미 작성됨). swiftshader 첫 실행이 느리거나 불안정할 수 있어 시간을 넉넉히 | 15 | S2–S7 | US-1–7 |
| S9 | `npm test`, `npm run test:smoke`, `npm run measure after`, 번들 크기 측정, `tools/offline-check.mjs`, 이 문서에 실측 기록 | 4 | 전부 | DoD |
| | **Must 합계** | **90** | | |

producer 점검에서 올린 추정: S2 8→12 (B3는 `cycleTheme()`→`setTheme(…, true)`→`resetGame` 경로, `highScore` 저장 경로도 건드림), S4 5→8 (capture 단계 핸들러가 D-pad·독·배지·모달 터치도 먼저 받음), S3 6→9, S8 10→15, 파티클 6→4(최소 형태).

### Should (Must 뒤, 합계 12분)
| ID | 작업 | 분 |
|---|---|---:|
| SH1 | `night` 스킨 (tint 값만 추가 + 테스트) | 1 |
| SH2 | `crown` 스킨 (별도 메쉬를 매 프레임 플레이어에 맞춰 이동 — 자식 금지; 캐릭터별 머리 높이 5개 수동 조정) | 3 |
| SH3 | `game.continueRun()`: 안전 칸 부활, `isGameOver` 해제, 모달 타이머 정리, 충돌 분기별 무적 검사 (물·통나무·허리케인 포함). 광고가 꺼져 있으면 도달 불가 | 6 |
| SH4 | 착지 먼지 파티클 6개, 스테이지 클리어 흔들림 0.1/150ms, `playChime` 변형 | 2 |

## 7. 컷라인 — 시간이 모자랄 때 버리는 순서

기본 약속은 Must 90분. 요청대로 **60분에서 끊어야 하면** 아래 순서로, 끊는 곳이 곧 "부분 충족"이 된다 (정직하게 표시).

| 순서 | 버리는 것 | 아끼는 분 | 누적 | 그 결과 요구사항 상태 |
|---:|---|---:|---:|---|
| 0 | Should 전부 (SH1–SH4) | 12 | — | 이미 Must 90분 밖. crown/night 없음, 이어하기는 버튼 스텁 |
| 1 | S8 스모크를 핵심만 (B1·B2·B3·오프라인·탭·겹침 390+360·광고 DOM 0·음소거)으로 축소 | 5 | 5 | 스킨 히트박스, 파티클 풀 수 테스트 없음 |
| 2 | S6 스킨 렌더 + 🎨 선택 | 6 | 11 | "스킨" 요구는 **로직·해금·모달 문구만** 충족, 외형 없음 |
| 3 | S5 파티클 | 4 | 15 | 파티클 없음 (요구 부분 미충족) |
| 4 | S5 흔들림 | 4 | 19 | 흔들림 없음 |
| 5 | S7 `ads.js` DOM 팩토리 (플래그·`canShowBanner`/`canOfferContinue`는 유지) | 5 | 24 | 광고 자리표시 DOM 없음, 플래그만 있음 |
| 6 | S5 `playChime` (음소거 버튼은 유지) | 2 | 26 | 목표 달성 알림음 없음 |

26분을 빼도 **64분**이다. 정확히 60분이려면 S8 안의 360×640 외 항목을 더 줄여야 하는데, 그러면 회귀 증거가 사라진다. 그래서 권고는 **"약 90분을 확보하거나, 두 세션으로 쪼개기"**: v1.1a = S0–S4 + S8 일부 + S9 (버그·저장·목표·터치, 약 55분), v1.1b = S5–S7 (손맛·스킨 외형·광고, 약 30분 + 스모크). 지킬 것(절대 컷 금지): S0, S1의 테스트, B2·B3·B10, 360×640 겹침 테스트, DoD 실행.

## 8. 일정 점검 (producer 서브에이전트, 한 번)

판정: **CONCERNS** (코드 읽기만 함, `npm test` 등은 실행하지 않음). 반영한 것:
- 전체 약 95분, 컷 후 약 70분이라는 의견 → §3에 표기, 내 합계(Must 90분)와 병기.
- 추정 상향(S2, S4, S3, S8) → §6에 반영. 파티클 최소화 → 반영.
- 의존 순서: S0 먼저(스크립트 태그 없으면 브라우저에 `TinyDashLogic`·`TD_CONFIG`가 없음), 해금표를 S1에서 먼저 확정, 스모크는 S4·S7과 같이 작성 → 반영.
- 360×640 테스트를 컷 목록에서 제외 → 반영.
- 옵션 제시: ~75분 확보(추천) / 60분 고정 시 선택 UI·흔들림 컷 / 두 스프린트로 쪼개기. 나는 내 합계가 더 커서 §7에서 90분 확보 또는 분할을 권고한다.
- 의견이 갈린 곳: producer는 이어하기를 "로그만 남기는 스텁이면 충분"으로 봤고, 나는 거기에 동의해 Must를 스텁으로 줄였다 (실제 부활 SH3은 Should).

## 9. 위험

| 위험 | 가능성 | 영향 | 완화 |
|---|---|---|---|
| 60분 상자 초과 (Must 90분) | 높음 | 높음 | §7 컷라인 또는 분할. 시작 전에 오너가 선택 |
| capture 단계 `touchstart`가 D-pad·독·배지·모달 터치까지 받아 이중 이동·유령 이동 (코드 읽기 추정, 아직 실행으로 확인 안 함) | 중 | 중 | `startedOnUi`로 막고 [P] 테스트로 확인 |
| 스킨 tint가 공유 재질을 오염 | 중 | 중 | 재질 복제, 5캐릭터 × 스킨 육안 확인 |
| 크라운이 히트박스에 포함 (`Box3.setFromObject(this.player)`가 자식을 포함) | 중 | 높음 | 자식으로 붙이지 않음, 히트박스 [P] 테스트 (Should) |
| swiftshader에서 Playwright 첫 실행 느림/불안정, 브라우저 설치 필요 | 중 | 중 | S8에 15분, `playwright.config.js`의 타임아웃 60초 확인; 설치가 막히면 DoD를 "미검증"으로 보고 |
| 코드 100 KB 한도: 여유 17,433 B (01의 추가 추정 +12 KB는 not measured) | 중 | 중 | S9에서 실측해 보고; 넘으면 Should부터 제외 |
| `highScore` 저장 경로를 `loadSave`로 옮기며 기존 `tinydash_highscore` 사용자의 기록 소실 | 낮음 | 높음 | `loadSave`의 이전 로직(`logic.js:20-24`) 테스트 + `writeSave`가 옛 키도 함께 씀 |
| 튜닝 후 seed가 달라져 BEFORE와 비교 불가 | 확실 | 낮음 | 비교를 "참고"로 표기 (§0) |
| 허리케인 3.5로는 여전히 잡히지만 달리면 도망 가능 — 의도된 변화인지 오너 취향 미확인 | 중 | 낮음 | 효과는 계산 추정, 재측정 전에는 주장 안 함 |
| `AGENTS.md` 위반 유입(광고 ID, 가격, 금지어) | 낮음 | 높음 | `guards.test.js`가 `ca-pub`/`http`/금지어를 지킴 |

## 10. 외부 의존

- Playwright Chromium 설치와 swiftshader 동작 (샌드박스 외부 네트워크는 egress 프록시 때문에 막힘 — `before.md`에서 live URL 403).
- 오너: 배포·PR·`main` 푸시는 요청 전까지 하지 않음 (`AGENTS.md`).

## 11. Definition of Done

- [ ] Must 작업 전부 (§6), 그리고 §5 수용 기준 중 해당 항목이 통과 — 컷한 항목은 컷했다고 표에 적는다
- [ ] `npm test` 초록 (실행 출력을 붙임; 현재는 테스트 0개로 실패)
- [ ] `npm run test:smoke` 초록 (실행 출력을 붙임)
- [ ] `npm run measure after` 재실행 → `docs/ccgs-demo/measure-after.json`; 콘솔/페이지 에러 수, 30초 봇 결과(키 입력·사망·최고 점수), `geometryLeak` 재측정을 `before.md` 표와 같은 형식으로 보고. 시드가 같아도 맵이 달라졌음을 명시
- [ ] 번들 크기 보고: HTML+CSS+JS 합계 `wc -c` (기준 82,567 B, 상한 100,000 B 가정), vendor 별도 나열 (`three.min.js` 603,445 B, 폰트 15,596 B)
- [ ] `tools/offline-check.mjs` → `playableOffline: true`, 오류 0
- [ ] B1–B9 각각에 "어떻게 확인했는지"(테스트 이름 또는 측정 키) 한 줄
- [ ] `public/`에 금지어·광고 ID·가격 0건 (`guards.test.js`), 광고 기본 DOM 0
- [ ] 코드 리뷰(`/code-review`) 한 번, 배포 없음
- [ ] 설계 문서와 어긋난 점은 아래 "결정"에 기록 (01 문서 수정은 이번 범위 밖)
- [ ] QA 계획: 이 스킬은 `docs/production/qa/qa-plan-*.md` 없으면 `/qa-plan sprint`를 먼저 하라고 한다. 디렉터리가 없다 → **구현 시작 전에 `/qa-plan sprint` 실행 권장** (이번엔 §5의 [V]/[P]/[M] 표기가 임시 테스트 목록 역할)

## 12. 코드와 문서 사이에 남는 차이 (기록)

- 저장소: `logic.js`는 단일 키 `tinydash_save_v1`(+ 옛 `tinydash_highscore` 동기화)를 쓰고, 01은 `tinydash_progress`를 말한다. 초안이 이미 쓰였고 이전 로직이 있어 **초안 방식 유지**. 추가 키는 `tinydash_skin`, `tinydash_muted`, 기존 `tinydash_character`/`tinydash_theme`.
- 일일 목표: 01은 "누적 60칸" 1개로 고정, 초안은 날짜 해시로 6개 중 하나(`logic.js:57-68`). **초안 유지**(이미 구현, 같은 날짜 → 같은 목표). 문제가 생기면 `day60`으로 고정이 컷 후보.
- 연속 기록(streak): 초안에 데이터가 있으나 01은 비목표. **표시하지 않음, 테스트도 안 씀.**
- `01` §3-A는 B2·B4·B7을 보류했으나 오너 지시로 모두 포함 (B4·B7은 이미 완료).

## Decisions taken without asking

1. **약속 시간은 Must 90분**, 60분은 컷라인 모드. 오너가 분할을 원하면 §7의 v1.1a/v1.1b를 따른다. (추천: 분할 또는 90분 확보.)
2. **스킨 3종(gold/night/crown)으로 해금표 교체**, 기존 캐릭터 5종은 계속 무료 (`03` §4, `01` 우선).
3. **초안의 단일 저장 키와 날짜 해시 목표(6개 풀)를 유지**, streak는 숨김.
4. **음소거는 별도 키 `tinydash_muted`**, `save.muted`는 쓰지 않음.
5. **이어하기는 Must에서 로그 스텁**, 실제 부활은 Should.
6. **crown·night는 Should**, gold만 Must (히트박스 안전 때문에 crown은 별도 메쉬 필요).
7. **360×640 겹침 테스트는 컷 금지** (producer 의견 채택).
8. **스토리는 `docs/production/epics/`가 없어 4개 입력 문서에서 직접 작성**, sprint-status.yaml과 `docs/production/sprints/`는 요청 범위 밖이라 만들지 않음 (출력은 이 파일 하나).
9. **리뷰 게이트(director)는 lite install 기본값대로 NOT ASSESSED**, 일정 점검만 producer 서브에이전트로 1회.
10. **스프린트 번호 001, 날짜 2026-10-28** (기존 스프린트 파일 없음).
