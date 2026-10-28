# QA 계획 — Sprint 001 (Tiny Dash v1.1, `public/tiny-dash/`)

작성: qa-lead 관점, `/qa-plan sprint` 구조. `qa.level: standard`, 리뷰 모드 `solo`. Director 게이트: **NOT ASSESSED — lite install**.
입력: `AGENTS.md`, `04-sprint-plan.md`(스토리 US-1..7, 작업 S0–S9, DoD §11, 컷라인 §7), `01-quick-design.md`(§5), `before.md`, `playwright.config.js`, `vitest.config.js`, `tests/unit/helpers.js`, `tools/serve.mjs`, `tools/offline-check.mjs`, `public/tiny-dash/js/logic.js`, `config.js`.
이 파일만 작성했다. 코드·테스트는 건드리지 않았다. 구현이 병렬로 진행 중이라 코드 줄 번호는 내가 **읽은 줄만** 인용하고, 읽은 시점 이후 바뀔 수 있다.

## 0. 숫자·증거 규칙

- 인용한 숫자는 출처를 붙였다(문서 § 또는 `파일:줄`). 새 임계값은 **target (not measured)**.
- 이 계획에 "통과" 기록은 없다. 테스트 파일이 아직 없다 (실행 확인, §12).
- 04의 `logic.js` 초안 이름을 기준으로 쓴다: `localDateString`, `applyRun(save, run, dateStr) -> {save, events}`, `events.goalDone`. 01의 `localDateKey`/`normalizeState`/`events.goalCompleted`와 이름이 다르다 → **코드(logic.js)가 우선**, 문서 차이는 §13에 기록.

## 1. 스토리 → 테스트 유형 표

유형은 04 §5 표기를 따른다. 스토리 파일(`docs/production/epics/`)이 없어 04 §5의 US를 스토리로 본다 (04 §2). `Type` 필드가 없으므로 아래 분류는 **추정(inferred)** 이다.

| 스토리 / 하위 항목 | 유형 | 자동 테스트 | 수동 / 증거 |
|---|---|---|---|
| US-1 B2 뒤로가기 제한 | Integration | Vitest `canMoveTo` + Playwright R-02 | — |
| US-1 B3 T키·배지 | Integration | Playwright R-03..R-05 | — |
| US-1 B10 localStorage | Integration | Playwright R-07/R-08 + Vitest 가드 | — |
| US-1 튜닝 5곳 | Config/Data | Vitest `speedMultiplier`/`TUNING`/가드 | M-16 (diff에 5곳만) |
| US-2 날짜·목표·해금·저장 로직 | Logic | Vitest `logic.test.js` | — |
| US-2 모달 한 줄(목표·다음 스킨·NEW BEST) | UI | Playwright R-13 (문자열 존재) | M-09..M-11 + 스크린샷 |
| US-2 사망 시 1회 저장 | Integration | Playwright R-12 | — |
| US-3 gold 스킨 렌더·선택·저장 | Visual/Feel + Integration | Playwright S-01, S-03..S-05 | M-13 + 스크린샷 |
| US-3 night / crown (Should) | Visual/Feel | Playwright S-02 | M-13 |
| US-3 가격·이점 0 | Config/Data | Vitest 가드 | M-15 |
| US-4 흔들림 | Visual/Feel | Playwright J-07/J-08 | M-04 |
| US-4 파티클 | Logic + Visual/Feel | Vitest `stepParticle`, Playwright J-05/J-06 | M-17 |
| US-4 소리·`playChime` | Visual/Feel | Playwright J-03/J-04 (파일 0, AudioContext 시점) | M-06..M-08 |
| US-4 음소거 | Integration | Playwright J-01/J-02 | M-06 |
| US-5 `classifyGesture` | Logic | Vitest `logic.test.js` | — |
| US-5 탭·D-pad·스와이프 | Integration | Playwright T-01..T-05 (390×844 터치) | M-01, M-02, M-05 |
| US-5 겹침·뷰포트·44px | UI | Playwright L-01..L-09 (390×844, 360×640) | M-03 + 스크린샷 |
| US-6 광고 기본 꺼짐 | Config/Data + Integration | Vitest 가드, Playwright A-01/A-02 | M-15 |
| US-6 켜진 설정 배너·이어하기 | Integration | Vitest `ads.test.js`, Playwright A-03 | — |
| US-7 콘솔 에러 0, 키보드, 오프라인 | Integration | Playwright R-09, R-10, O-01 | — |
| US-7 B1, B9 | Integration | Playwright R-01, R-06 | — |
| US-7 금지어, 점수 공식 | Config/Data | Vitest `guards.test.js` | — |

게이트 수준 (`qa.level: standard`): Logic·Integration = 테스트 파일 필수 (BLOCKING). UI·Visual/Feel = 화면별 스크린샷 + 서명 (BLOCKING, 어떤 level에서도 면제 없음). Config/Data = 스모크 통과 (ADVISORY).

## 2. 자동 테스트 케이스

우선순위: **Must** = 04 §7 컷라인 안 절대 컷 금지 또는 DoD가 직접 요구. **Should** = 시간이 되면. **Droppable #n** = 04 §7 컷라인 n번이 컷될 때 같이 빠짐.
공통 헬퍼(제안, 테스트가 아닌 파일): `tests/smoke/helpers.js` — 저장소 초기화, 에러 수집, 시드 `Math.random`, 사망 유도.

### 2.1 Vitest — `tests/unit/` (총 95개, `tests/unit/helpers.js`의 `L`, `CFG`, `fakeStorage`, `brokenStorage` 사용)

환경은 `node` (`vitest.config.js:4`), 포함 패턴 `tests/unit/**/*.test.js` (같은 줄). 파일은 3개 제안.

#### `tests/unit/logic.test.js` (67개, 전부 Must — S1은 컷 금지, 04 §7 마지막 문단)

| describe | it 제목 (영문) | 입력 → 기대 출력 |
|---|---|---|
| `localDateString` (4) | `formats 2026-01-05 23:59 as 2026-01-05` | `new Date(2026,0,5,23,59)` → `'2026-01-05'` |
| | `rolls over at midnight` | `new Date(2026,0,6,0,0)` → `'2026-01-06'` |
| | `zero-pads month and day` | `new Date(2026,2,3)` → `'2026-03-03'` |
| | `uses local time not UTC` | `new Date(2026,0,5,1,0)` → `'2026-01-05'`. UTC 함정은 UTC보다 앞선 시간대에서만 드러나므로 **한 번 `TZ=Asia/Seoul`로도 실행**한다 (04 §5 US-2) |
| `dailyGoalFor / goalProgress` (4) | `same date gives same goal` | 같은 `'2026-01-05'` 두 번 → 같은 `id` |
| | `every date maps into GOAL_POOL` | 365일 문자열 → 결과가 모두 `GOAL_POOL` 안 |
| | `day60 goal boundary` | `{goalId:'day60', lanes:59}` → `done:false`; `lanes:60` → `done:true` (01 §5 목표 경계 59/60) |
| | `progress value is capped at target` | `lanes:999` → `value === 60` |
| `applyRun` (8) | `does not mutate its input` | 호출 전후 입력 save의 JSON 동일 |
| | `newBest only when total beats best` | best 10: total 11 → `newBest:true`; total 10 → `false` |
| | `lifetimeLanes adds lanes and clamps negatives` | lanes 7 → +7; lanes -3 → +0 |
| | `new date starts a fresh daily` | `daily.date` 어제 → 호출 후 `daily.date`=오늘, `daily.lanes`=오늘 판만 (01 §5 자정 롤오버) |
| | `goal completes once per day` | 목표 달성 판 → `goalsDone`+1, `events.goalDone:true`; 같은 날 한 판 더 → `goalsDone` 그대로, `goalDone:false` |
| | `second run same day keeps goalId` | 같은 날 2판 → `daily.goalId` 동일, `daily.runs`=2 |
| | `bestRun keeps the day maximum` | lanes 12 → 5 → `bestRun === 12` |
| | `events.unlocked lists only new skins` | best 29 → total 30 판 → `['gold']`; 다음 판 → `[]` |
| 해금 `skin unlock boundaries` (8) | `gold: best 29 locked, 30 unlocked` | `unlockedIds({best:29})` 에 `gold` 없음, `{best:30}` 에 있음 |
| | `night: lifetimeLanes 299 locked, 300 unlocked` | 위와 같은 방식 |
| | `crown: goalsDone 2 locked, 3 unlocked` | 위와 같은 방식 |
| | `none is always unlocked` | 기본 save → `['none']` |
| | `gold derives from best with empty unlocked list` | `{best:30, unlocked:[]}` → `gold` 포함 (04 §5 US-2 "저장을 지워도 best로 계산") |
| | `stored unlocked id stays unlocked` | `{best:0, unlocked:['gold']}` → `gold` 포함 (영구 해금, 01 §3-B 규칙 6) |
| | `default save unlocks only none` | `defaultSave()` → `['none']` |
| | `SKINS ids are exactly none, gold, night, crown` | 옛 초안 id(duckling, hen, pig, penguin) 없음 — 04 §5 "해금표 정리 결정"이 지켜졌는지 확인 |
| `nextSkinProgress` (3) | `returns the closest locked skin by ratio` | best 24, 나머지 0 → `{id:'gold', have:24, need:30}` |
| | `caps have at need` | best 29 + lifetimeLanes 299 → 각각 `have ≤ need` |
| | `returns null when all skins unlocked` | best 30, lifetimeLanes 300, goalsDone 3 → `null` |
| `loadSave / writeSave / safeGet / safeSet` (12) | `returns defaults for null storage` | `loadSave(null)` → 기본값 |
| | `returns defaults for corrupt JSON` | `fakeStorage({tinydash_save_v1:'{oops'})` → 기본값 |
| | `returns defaults when getItem throws` | `loadSave(brokenStorage)` → 기본값, 예외 없음 |
| | `ignores a save with wrong version` | `{v:2,best:99}` → `best===0` |
| | `migrates legacy tinydash_highscore into best` | 옛 키 `'42'` + 새 키 없음 → `best===42` |
| | `normalizes non-array unlocked` | `{v:1, unlocked:'x'}` → `Array.isArray` |
| | `round-trips through fakeStorage` | `writeSave` 후 `loadSave` → 같은 값 |
| | `writeSave returns false on throwing storage` | `brokenStorage` → `false`, 예외 없음 |
| | `writeSave also writes tinydash_highscore` | 저장 후 옛 키 === `String(best)` (`logic.js:33`) |
| | `safeGet falls back and safeSet reports failure` | throw/`null` → fallback; `brokenStorage.setItem` → `false` |
| | `sanitizes wrong-typed fields` | `{v:1, best:'x', streak:null, daily:'x'}` 읽은 뒤 `applyRun` 호출 → 예외 없음. **현재 초안에서 실패할 가능성이 높다**: `logic.js:19`가 `Object.assign`만 하고 검증하지 않음 (읽음). 실패하면 S3 전에 고칠 버그로 올린다 |
| | `clamps negative and NaN numerics to 0` | `{v:1, lifetimeLanes:-5, best:NaN}` → 0 (01 §5 `normalizeState` 기준; 초안은 미구현 가능성) |
| `classifyGesture` (12, `it.each`) | `classifies (dx,dy,dtMs,ui) as expected` | (0,0,100)→`tap` · (30,0,100)→`tap` · (0,30,100)→`tap` · (31,0,100)→`right` · (-31,5,100)→`left` · (0,-31,100)→`up` · (0,31,100)→`down` · (5,5,400)→`none` · (30,0,300)→`tap` · (30,0,301)→`none` · (0,0,100,ui)→`none` · (100,0,100,ui)→`none` (04 §5 US-5, 01 §5; 300 ms는 `TAP_MAX_MS`, `logic.js:210` 읽음) |
| `stepParticle` (4) | `life decreases by dt` | `life:0.5, dt:0.1` → `0.4` |
| | `y never goes below 0` | `y:0.05, vy:-10, dt:0.1` → `y === 0` |
| | `marks dead when life reaches 0` | `life:0.05, dt:0.1` → `dead:true` |
| | `does not mutate the input` | 입력 객체 동일 (`logic.js:224`가 복사) |
| `canMoveTo` (6) | `allows exactly BACK_LIMIT behind max z` | `(0,-3,0,true,false)` → `true` |
| | `blocks one past BACK_LIMIT` | `(0,-4,0,true,false)` → `false` |
| | `limit follows max z` | maxZ 10: z 7 → `true`, z 6 → `false` |
| | `blocks x outside -7..7` | x 7 → `true`; 8, -8 → `false` |
| | `blocks missing lane` | `laneExists:false` → `false` |
| | `blocks tree` | `hasTree:true` → `false` |
| `speedMultiplier / TUNING / pickLaneType` (6) | `speed multiplier 1 at loop 0` | `speedMultiplier(0)` → `1` |
| | `speed multiplier grows 0.10 per loop` | `speedMultiplier(2)` → `toBeCloseTo(1.2)` |
| | `speed multiplier capped at 1.6` | `speedMultiplier(10)` → `1.6` |
| | `negative loop treated as 0` | `speedMultiplier(-1)` → `1` |
| | `TUNING holds the balance-check values` | `HURRICANE_SPEED 3.5`, `LOG_MIN 3`, `LOG_MAX 4`, `WATER_FROM_WATER 0.35`, `LOOP_SPEED_BOOST 0.10`, `MAX_SPEED_MULT 1.6` (04 §5 US-1 튜닝) |
| | `water chains at the 0.35 boundary` | `pickLaneType('water', 0.34)` → `'water'`; `0.35` → `'grass'` |

주의: `TUNING`이 `logic.js`에 있어도 **게임 코드가 실제로 쓰는지는 이 테스트가 증명하지 못한다** (04 §5 US-1은 `game.js`/`lane.js`/`constants.js`의 숫자를 직접 바꾸라고 적었다). 아래 가드 `tuned literals`와 M-16이 보완한다.

#### `tests/unit/guards.test.js` (25개)

| describe | it 제목 | 입력 → 기대 | 우선순위 |
|---|---|---|---|
| `forbidden words` (7) | `public/ has no "<word>"` (`it.each` 7단어: `공식`, `official`, `crossy`, `길건너`, `grok`, `그록`, `collab`) | `public/` 아래 텍스트 파일 전체(폰트 `.woff2` 등 바이너리 제외) 대소문자 무시 grep → 0건. **vendor를 조용히 제외하지 않는다**: `three.min.js`에서 걸리면 결과를 그대로 보고하고 오너 결정으로 올린다 | Must |
| `ads defaults` (5) | `ADS_ENABLED is false` | `CFG.ADS_ENABLED === false` | Must |
| | `all SLOTS are false` | `Object.values(CFG.SLOTS).every(v => v === false)` | Must |
| | `config is deeply frozen` | `Object.isFrozen(CFG)`, `SLOTS`, `CAPS` | Must |
| | `canShowBanner(CFG) is false` | → `false` | Must |
| | `canOfferContinue(CFG,0) is false` | → `false` | Must |
| `ads helpers with explicit cfg` (4) | `banner needs master switch and slot` | `{ADS_ENABLED:true,SLOTS:{BANNER:true}}` → `true`; 슬롯만 켜고 마스터 꺼짐 → `false` | Must |
| | `continue offered once per run` | `CAPS.CONTINUE_PER_RUN:1`: used 0 → `true`, used 1 → `false` | Must |
| | `continue off when master off` | `ADS_ENABLED:false` + 슬롯 `true` → `false` | Must |
| | `missing cfg is false` | `canShowBanner(undefined)`, `canOfferContinue(null,0)` → `false` | Must |
| `no real ad code` (3) | `config.js and ads.js contain no "ca-pub"` | 문자열 없음 | Must |
| | `... contain no "http"` | 문자열 없음 | Must |
| | `... contain no "<script"` | 문자열 없음. `ads.js`가 아직 없으면 `config.js`만 검사하고 보고서에 "ads.js 없음"을 적는다 (조용히 통과 금지) | Must |
| `no third-party ad/analytics` (1) | `public/ has no ad network or analytics hosts` | `adsbygoogle|googlesyndication|doubleclick|gtag|google-analytics` 0건 (`AGENTS.md` 수익화 규칙) | Must |
| `localStorage safety` (1) | `game.js has no direct localStorage get/setItem` | `/localStorage\.(get|set)Item/` 0건 (B10, 04 §5 US-1) | Must |
| `offline` (1) | `index.html loads only local scripts and styles` | `src="http` / `href="http` 없음 (B7) | Must |
| `bundle` (1) | `HTML+CSS+JS totals at most 100000 bytes` | `index.html` + `css/*.css` + `js/*.js` 바이트 합 ≤ 100,000 (04 §0 보수적 가정; `AGENTS.md` ≤100 KB) | Should (S9의 `wc -c` 보고는 Must) |
| `score formula` (1) | `stage bonus constant stays 10` | `constants.js` 텍스트에서 스테이지 보너스 값 10 확인 (04 §5 US-7, `constants.js:101` 인용값). 정규식은 구현 시 파일을 보고 확정 | Should |
| `tuned literals` (1) | `game code no longer holds the pre-tuning literals` | 04 §5 US-1 위치(`lane.js:21`의 0.45, `constants.js:102`의 0.15, `game.js:628`의 `dt * 7`)의 옛 값이 없는지 정규식 확인. 정규식은 구현 후 확정 (target) | Should |

#### `tests/unit/ads.test.js` (3개, **Droppable #5** — `ads.js` 팩토리를 컷하면 같이 뺀다)

가짜 `document` 객체(`createElement` 호출 기록)를 팩토리에 넘긴다 (04 §5 US-6).

| it 제목 | 입력 → 기대 |
|---|---|
| `creates zero elements when ADS_ENABLED is false` | 기본 `CFG` → `createElement` 호출 0 |
| `creates banner only when enabled and slot is true` | 테스트용 cfg(마스터 `true`, `BANNER:true`) → 배너 1개; `BANNER:false` → 0 |
| `continue button appears at most once per run` | 같은 판에서 두 번 요청 → 2번째는 `null` |

### 2.2 Playwright — `tests/smoke/` (총 44개)

공통 규칙:
- 테스트마다 `localStorage.clear()` (`page.addInitScript`로 첫 문서 전에 비움, 단 시드가 필요한 테스트는 시드를 같은 스크립트에서 넣음).
- 에러 수집: `pageerror` + `console` type `error`만 (경고는 제외 — `before.md`: SwiftShader "GPU stall" 경고 4개는 스크린샷 때문, 게임 코드 아님).
- 게임 핸들은 `window.gameInstance` (`public/tiny-dash/js/main.js:5`, 읽음). 필요한 필드(`playerGrid`, `isGameOver`, `score`, 파티클 풀, 카메라 오프셋)의 **이름은 아직 확인 못 한 것이 있다** — 구현 후 확정. 이름이 없으면 읽기 전용 관찰 훅이 필요하다 → `lead-programmer`와 결정 (이 계획은 코드를 바꾸지 않는다).
- 점프 중 `move()`는 무시된다 (01 §3-D). 연속 키 입력은 간격 ≥ 250 ms (`before.md` 봇이 ~260 ms) 또는 `expect.poll`로 `playerGrid` 변화를 기다린다. 고정 sleep은 B1처럼 시간 자체가 대상일 때만.
- 사망은 `game.triggerGameOver(...)` 직접 호출로 유도한다 (시그니처 `(reason, icon, kind)`는 01 §3-C에서 인용, **구현 때 확인**). 실제 충돌 사망은 R-09 하나에서만.
- 시드: `Math.random` 고정은 `page.addInitScript`로 (`before.md`의 `measure.mjs`가 12345 시드 사용). 게임 내장 시드 훅은 `public/tiny-dash`에서 찾지 못했다 (Grep: `seed` 0건). 나무가 앞을 막으면 `ArrowUp`이 이동하지 않으므로 이동을 검증하는 테스트는 시드 고정 + 막힘 시 재시도 상한 6회로 쓴다.

#### `tests/smoke/regression.spec.js` (13개) — 데스크톱 1280×720

| ID | test 제목 | 절차 → 기대 | 우선순위 |
|---|---|---|---|
| R-01 | `B1 restart within 650ms leaves no stale game-over modal` | `triggerGameOver` 직후 Enter → 800 ms 뒤 `#modal-overlay`가 `display:none`, `isGameOver===false` (01 §5, 04 §5 US-7). BEFORE: `modalShownWhileAlive:true` | Must |
| R-02 | `B2 eight ArrowDown never go below z -3` | 시작 후 ArrowDown ×8 (간격 250 ms) → `playerGrid.z >= -3`. BEFORE: `z:-8` (`before.md`) | Must |
| R-03 | `B3 T key is ignored once score is above 0` | ArrowUp으로 `score>0` 만든 뒤 T → `score`, `tinydash_highscore`, 테마 불변 | Must |
| R-04 | `B3 theme badge click is ignored once score is above 0` | `#theme-badge` 클릭 (`index.html:34`, 읽음) → 위와 같음 | Should |
| R-05 | `B3 T key still changes theme at score 0` | 점수 0에서 T → 테마 바뀜 | Should |
| R-06 | `B9 saved theme survives five deaths` | `tinydash_theme='snow'` 시드 → `triggerGameOver` + Enter ×5 → `localStorage.tinydash_theme === 'snow'` | Must (DoD가 B1–B9 확인을 요구) |
| R-07 | `B10 loads when Storage getItem/setItem throw` | `Storage.prototype.getItem/setItem`이 throw하도록 init script → 로드 → 에러 0, `gameInstance`와 `canvas` 있음 | Must |
| R-08 | `B10 loads when window.localStorage getter throws` | `Object.defineProperty(window,'localStorage',{get(){throw}})` → 위와 같음 (01 §3-A "생성자가 던지는 문제") | Should |
| R-09 | `no console or page errors on load and short play` | 로드 + 키 20번 + 실제 충돌 사망 1번 → 에러 0 (기준 `before.md` 0/0). 데스크톱·390×844 두 곳에서 실행 | Must |
| R-10 | `keyboard controls still work` | 방향키·WASD 이동, 1–5 캐릭터(`tinydash_character` 저장), R, Space/Enter 재시작 (01 §5) | Should |
| R-11 | `all localStorage keys are tinydash_ namespaced` | 한 판 플레이 후 `Object.keys(localStorage)` 모두 `tinydash_` 시작 (`AGENTS.md`) | Should |
| R-12 | `progress is saved exactly once per death` | `triggerGameOver` → 1 s 후 `tinydash_save_v1`의 `runs===1`, `tinydash_highscore === String(best)`; 재시작·사망 → `runs===2` (04 §5 US-2) | Must |
| R-13 | `game-over modal shows goal line, next-skin line and NEW BEST!` | 모달 텍스트에 `목표`, `다음 스킨`(01 §3-B 문구), 새 기록 판에 `NEW BEST!`. `#run-extra`(`index.html:92`) 안인지 확인. 새 기록 판은 `best` 시드 후 ArrowUp으로 점수>0 | Should |

#### `tests/smoke/touch.spec.js` (5개) — 390×844, `hasTouch`, `isMobile`

| ID | test 제목 | 절차 → 기대 | 우선순위 |
|---|---|---|---|
| T-01 | `tap on empty playfield moves forward one lane` | UI 사각형을 피한 지점 탭 → `playerGrid.z` +1 | Must |
| T-02 | `D-pad up tap moves exactly one lane` | `#btn-up`(`index.html:69`) 탭 → 400 ms 기다린 뒤 `z === before+1` (유령/이중 이동 없음; 04 §9 위험 1) | Must |
| T-03 | `40px swipe moves one cell in its direction` | CDP `Input.dispatchTouchEvent`로 상·하·좌·우 40 px → 각 방향 1칸 (Playwright에는 스와이프 API가 없음) | Should |
| T-04 | `30px drag is a tap and 31px is a swipe` | 가로 30 px → `x` 불변, `z`+1 (탭=전진); 가로 31 px → `x`±1 (01 §3-D 경계) | Should |
| T-05 | `touches that start on UI do not move the player` | 캐릭터 독 버튼, 테마 배지, 모달 버튼 탭 → `z`·`x` 불변 (`startedOnUi`, capture 단계) | Should |

#### `tests/smoke/layout.spec.js` (9개) — 뷰포트 반복, **L-02는 컷 금지**

비교 대상 7종: `#score-display`의 배지, BEST(`#highscore-display`의 배지), `#theme-badge`, 스테이지 배지(`.stage-badge`), `#mute-btn`, `#char-dock`, `#mobile-controls`/D-pad 버튼 (id는 `index.html`을 읽은 시점 기준; 구현 중 바뀌면 갱신). 쌍 수 = C(7,2) = 21.

| ID | test 제목 | 뷰포트 | 기대 | 우선순위 |
|---|---|---|---|---|
| L-01 | `no overlap among HUD, dock and D-pad (390x844)` | 390×844 | 21쌍 `getBoundingClientRect` 교차 면적 0 | Must |
| L-02 | `no overlap among HUD, dock and D-pad (360x640)` | 360×640 | 위와 같음. **"겹침 없음" 요구의 유일한 증거 — 컷 금지** (04 §5 US-5, §7) | Must |
| L-03 | `all HUD elements inside viewport (390x844)` | 390×844 | 각 사각형 `left>=0, top>=0, right<=390, bottom<=844` | Must |
| L-04 | `all HUD elements inside viewport (360x640)` | 360×640 | 같은 식, 360/640 | Must |
| L-05 | `theme badge does not wrap per letter (390x844)` | 390×844 | 배지 `height < width` (B5 증거, 01 §5) | Must |
| L-06 | `theme badge does not wrap per letter (360x640)` | 360×640 | 같음 | Must |
| L-07 | `D-pad buttons are at least 44x44 (390x844)` | 390×844 | `#btn-up/down/left/right` 폭·높이 ≥ 44 (01 §5, 04 §5 US-5) | Must |
| L-08 | `D-pad buttons are at least 44x44 (360x640)` | 360×640 | 같음 | Must |
| L-09 | `game-over modal fits viewport (360x640)` | 360×640 | `#modal-overlay` 안 `.modal-box`와 `#restart-btn`이 뷰포트 안, 재시작 버튼이 모달 안에서 가려지지 않음. 한국어 줄이 늘어난 상태에서 확인 | Should |

증거: UI 스토리이므로 L-01..L-09 각 뷰포트에서 **스크린샷 보관** (HUD 평상시, 게임 오버 모달). 환경변수 `QA_EVIDENCE=1`일 때만 `docs/production/qa/evidence/tiny-dash-v1.1/`에 저장하는 방식을 제안 (평소 실행이 문서 폴더를 어지럽히지 않게). BEFORE 비교용은 `docs/ccgs-demo/shots/before-4-mobile.png`.

#### `tests/smoke/ads.spec.js` (3개)

| ID | test 제목 | 절차 → 기대 | 우선순위 |
|---|---|---|---|
| A-01 | `ads are off by default: zero ad DOM` | 로드 → 게임 오버 모달 열기 → 광고 컨테이너/배너/이어하기 요소 0, `iframe`·`ins` 0, `script[src]`는 모두 로컬 | Must |
| A-02 | `ads are off by default: zero non-local requests` | `page.on('request')`로 전 구간 기록 → 기준 origin 밖 요청 0 | Must |
| A-03 | `enabled config shows banner only in modal and continue below restart` | `page.route('**/js/config.js')`로 테스트용 켜진 설정을 내려줌 (파일 수정 없음). 모달 닫힘 → 배너 없음; 열림 → `.modal-box` 아래 배너; 이어하기 버튼이 `#restart-btn`보다 **아래**, 1회만, 재시작 클릭 가능 (04 §5 US-6) | Droppable #5 |

#### `tests/smoke/juice.spec.js` (8개) — 데스크톱

| ID | test 제목 | 절차 → 기대 | 우선순위 |
|---|---|---|---|
| J-01 | `M key toggles mute and stores tinydash_muted` | M → `sound.isMuted===true`, `localStorage.tinydash_muted==='1'` (01 §5; 코드는 `'0'/'1'`을 씀 — `game.js:41,455` 읽음) | Must |
| J-02 | `mute persists after reload and icon stays in sync` | 재로드 후 `isMuted===true`, `#mute-btn` 텍스트 `🔇`; 다시 M → `🔊`, 저장 `'0'` | Must |
| J-03 | `no audio file requests` | 네트워크 로그에 `.mp3/.wav/.ogg` 0건 | Should |
| J-04 | `AudioContext is not created before first input` | `window.AudioContext` 생성자를 init script로 감싸 호출 수 기록 → 입력 전 0 (M-08의 자동 대응) | Should |
| J-05 | `particle pool stays at 48 after 20 deaths` | `triggerGameOver` + 재시작 ×20 → `particlePool.length === 48` (04 §5 US-4) | Droppable #1·#3 |
| J-06 | `particle pool shares one geometry` | 풀의 `geometry.uuid` 집합 크기 1 (01 §5) | Droppable #3 |
| J-07 | `death shake is non-zero then returns to 0 after 400ms` | 사망 직후 카메라 오프셋 ≠ 0, 400 ms 뒤 === 0 (오프셋 누적 없음; target 280 ms 감쇠 → 400 ms는 여유) | Droppable #4 |
| J-08 | `prefers-reduced-motion disables shake` | `page.emulateMedia({reducedMotion:'reduce'})` → 사망 후 오프셋 항상 0 | Droppable #4 (흔들림을 출시하면 반드시 함께 출시) |

#### `tests/smoke/skins.spec.js` (5개) — 데스크톱, 스킨 렌더(S6)를 컷하면 전부 빠짐

시드: `tinydash_save_v1`에 `{"v":1,"best":30,...}` 등을 넣어 해금 상태를 만든다 (키 이름 `logic.js:6` 읽음).

| ID | test 제목 | 절차 → 기대 | 우선순위 |
|---|---|---|---|
| S-01 | `gold skin keeps hitbox size for all 5 characters` | 캐릭터 1–5 × (`none`, `gold`): `new THREE.Box3().setFromObject(game.player)` 크기 차이 ≤ 1e-6 (01 §5) | Droppable #1·#2 |
| S-02 | `night and crown keep hitbox size for all 5 characters` | 5 × 2 스킨. 왕관이 플레이어 자식이면 실패한다 (01 §3-B) | Should (SH1/SH2와 함께; Droppable #0) |
| S-03 | `locked skin stored in tinydash_skin starts as none` | 기본 save + `tinydash_skin='crown'` → 현재 스킨 `none` | Droppable #2 |
| S-04 | `skin button cycles only unlocked skins` | best 30만 해금 → `#skin-btn`(`index.html:60`) 반복 클릭 → `none`↔`gold`만 | Droppable #2 |
| S-05 | `skin does not pollute shared materials` | gold 켰다 끄기 → 다른 캐릭터/`none`의 몸 재질 색이 처음과 같음 (공유 재질 오염, 04 §9) | Droppable #2 |

#### `tests/smoke/offline.spec.js` (1개)

| ID | test 제목 | 절차 → 기대 | 우선순위 |
|---|---|---|---|
| O-01 | `game starts with all external requests blocked` | `context.route('**/*')`에서 기준 origin 밖 요청을 abort → 로드, 2 s 대기 → `gameInstance`와 `canvas` 있음, ArrowUp 후 에러 0 (`tools/offline-check.mjs:9-13`와 같은 방식) | Must |

### 2.3 건수 요약

| 구분 | 건수 | Must | Should | Droppable |
|---|---:|---:|---:|---:|
| Vitest `logic.test.js` | 67 | 67 | 0 | 0 |
| Vitest `guards.test.js` | 25 | 22 | 3 | 0 |
| Vitest `ads.test.js` | 3 | 0 | 0 | 3 (#5) |
| Playwright regression | 13 | 7 | 6 | 0 |
| Playwright touch | 5 | 2 | 3 | 0 |
| Playwright layout | 9 | 8 | 1 | 0 |
| Playwright ads | 3 | 2 | 0 | 1 (#5) |
| Playwright juice | 8 | 2 | 2 | 4 (#1/#3/#4) |
| Playwright skins | 5 | 0 | 1 | 4 (#1/#2) |
| Playwright offline | 1 | 1 | 0 | 0 |
| **합계** | **139** | **111** | **16** | **12** |

(Vitest 95, Playwright 44. "건수"는 `it`/`test` 제목 수이며 `it.each` 행은 1건으로 세지 않고 **행마다 1건**으로 셌다: 금지어 7, `classifyGesture` 12.)

## 3. 수동 점검

증거 저장: `docs/production/qa/evidence/tiny-dash-v1.1/` (스크린샷은 UI·Visual/Feel에서 **필수** — 어떤 `qa.level`에서도 면제 없음). 사람 플레이 데이터는 없다 — 아래 기준은 모두 **target (not measured)**.

| ID | 점검 | 합격 기준 | 누가 / 어디서 |
|---|---|---|---|
| M-01 | 엄지 닿기 (D-pad·캐릭터 독) | 한 손 엄지로 D-pad 4방향과 독 6버튼(🎨 포함 시 7) 모두 자세 변경 없이 누를 수 있음 | 오너(제환), 실제 폰 1대 이상 세로 모드 |
| M-02 | D-pad ↔ 독 오조작 | 연속 20회 누름 중 엉뚱한 버튼이 눌린 횟수 0 (B6 재발 여부) | 오너, 실제 폰 |
| M-03 | BEST 배지 안 잘림 | 390 px, 360 px 폭에서 `🏆 BEST` 숫자까지 모두 보임 (B5) | qa-lead, Chromium 장치 에뮬레이션 + 스크린샷, 가능하면 오너 폰 |
| M-04 | 연속 5판 죽음 멀미 | 5판 연속 사망에 불쾌감 없음, 흔들림이 "묵직하되 불쾌하지 않음" (01 §5) | 오너, 데스크톱 + 폰 |
| M-05 | 탭 지연 | 탭 후 이동이 시작되기까지 체감 지연 없음. 수치를 쓰려면 먼저 측정 도구가 필요하다 → 측정 전에는 "체감"으로만 기록 | 오너, 실제 폰 |
| M-06 | 음소거 무음 | 🔇 상태에서 이동·사망·목표 달성·스테이지 클리어 모두 무음 | 오너/qa-lead, 데스크톱 스피커 |
| M-07 | 알림음 들림 | `playChime('best'|'goal')`가 들리고 거슬리지 않음 | 오너, 데스크톱 + 폰 |
| M-08 | 첫 입력 전 무음 | 페이지 로드 후 아무것도 누르기 전 소리 0 (J-04가 자동 대응하지만 귀로 한 번 확인) | qa-lead |
| M-09 | 모달 한국어 줄 | 목표 진행 줄이 읽히고 어색한 줄바꿈·잘림 없음 (390×844, 360×640) | 오너, 스크린샷 |
| M-10 | `NEW BEST!` | 새 기록 판에만 보이고 읽힘 | qa-lead, 스크린샷 |
| M-11 | 다음 스킨 줄 | `다음 스킨: …(have/need)` 형식이 맞고 모두 해금이면 줄이 사라지거나 자연스럽게 바뀜 | qa-lead |
| M-12 | 대비 | HUD·모달 글자가 5 테마 배경 위에서 읽힘. 수치 기준은 정하지 않음(측정 도구 없음) → 눈으로 판단, 읽기 어려우면 S3로 기록 | 오너, 4 테마 스크린샷 |
| M-13 | 스킨 외형 | 캐릭터 5종 × `gold`(+ 출시하면 `night`, `crown`)가 구분되고 조각이 떨어지거나 왕관이 공중에 뜨지 않음 | 오너 서명, 스크린샷 15장(5×3) 이내 |
| M-14 | 가로 모드 훑어보기 | 폰 가로에서 게임이 시작되고 조작 가능. **범위 밖이라 미관 결함은 S4로만 기록** (01 §6) | qa-lead, 에뮬레이션 |
| M-15 | `AGENTS.md` 수익화 점검 | 가격 표기 0, 실제 광고 코드·ID 0, 기본 상태에서 광고 요소 0, 스킨·이어하기가 점수·속도·히트박스·난이도·목숨에 이점 0 (이어하기 = 같은 판 계속만) | qa-lead, 코드 리뷰와 함께 diff |
| M-16 | 튜닝 diff | 04 §5 US-1 5곳(허리케인 `3.5`, 통나무 `+3`, 강→강 `0.35`, `LOOP_SPEED_BOOST 0.10`, 속도 상한 1.6)만 바뀌고 차 속도·기차·점프 0.17 s·허리케인 대기 18 s는 diff에 없음 | qa-lead, `git diff` |
| M-17 | 파티클 중 끊김 | 끊김 체감 없음. **프레임 수치는 `npm run measure` 실측 뒤에만 보고** (01 §5) | 오너 |

서명(sign-off): UI·Visual/Feel 항목(M-01..M-04, M-09..M-13)은 오너(제환)가 증거 폴더에 확인 기록을 남기면 완료. 서명이 없으면 해당 스토리는 Done이 아니다.

## 4. 회귀 표 (B1–B9 + B10)

B 번호와 설명은 `before.md`의 정의를 그대로 따랐다 (B5·B6은 모바일 화면 결함, B7·B8·B9는 코드 읽기). B10은 `before.md` 표에 없고 `01` §3-A / `04` §5 US-1에서 추가된 것.
현재 상태 열은 **검증 상태**다 (코드가 고쳐졌다는 04 §4의 주장은 "코드 완료(미검증)"로 표기): 테스트 파일이 아직 없어 어느 것도 검증되지 않았다.

| # | 무엇이 문제였나 (`before.md`) | BEFORE 증거 | 검증 방법 | 자동/수동 | 상태 |
|---|---|---|---|---|---|
| B1 | 죽은 지 650 ms 안에 Enter/Space로 재시작해도 옛 `setTimeout`이 새 판 위에 GAME OVER 모달을 연다 | `measure-before.json → bugs.staleGameOverModal.modalShownWhileAlive: true` | R-01 | 자동 | 코드 완료(미검증) — 04 §4 |
| B2 | 뒤로 가기 제한 없음: 생성된 레인 밖으로 나가 위험 없는 빈 공간에 선다 | ArrowDown ×8 → `z:-8, laneExistsUnderPlayer:false, alive:true` | R-02 + Vitest `canMoveTo` (6) | 자동 | S2 대기 (`canMoveTo`는 `logic.js:158`에 있음, `game.js` 연결은 미확인) |
| B3 | 판 도중 T키/테마 배지가 판을 조용히 리셋하고 최고 기록을 저장하지 않음 | `scoreAfterT:0, bestSaved:"0"` (score 20에서) | R-03, R-04, R-05 | 자동 | S2 대기 |
| B4 | GPU 메모리 누수: 지나간 레인을 dispose하지 않음 | `geometryLeak`: 2,887 → 7,143 (20번 재시작 후, 증가 +4,256 = 7,143−2,887, 계산) | `npm run measure after` → `measure-after.json`의 `geometryLeak`을 `measure-before.json`과 같은 키로 비교. 합격 선: "20번 재시작 후 증가가 BEFORE(+4,256)보다 뚜렷이 작음". **정확한 수치 기준은 첫 측정 뒤에 정한다 (target, 지금은 미정)**. 30 s 봇 후 geometry 1,616(`before.md`)도 같은 방식으로 비교 | 측정(자동 스크립트, pass/fail 테스트 아님) + 수동 판정 | 코드 완료(미검증), S9 |
| B5 | 390 px에서 HUD 넘침: BEST 잘림, 테마 이름 한 글자씩 줄바꿈, 로고가 배지와 겹침 | `shots/before-4-mobile.png` | L-01, L-03, L-05 (390) + L-02, L-04, L-06 (360) + M-03 | 자동 + 수동 | 1차 CSS만 (04 §4), 미검증 |
| B6 | 모바일 D-pad "위" 버튼이 캐릭터 독(돼지 버튼)을 덮음 | `shots/before-4-mobile.png` | L-01/L-02의 `#char-dock`×D-pad 쌍 + L-07/L-08 + M-02 | 자동 + 수동 | 1차 CSS만, 미검증 |
| B7 | 오프라인 불가: Three.js와 폰트가 CDN에만 있음 (`THREE is not defined`) | `offline-before.json → playableOffline:false` | O-01 + 가드 `index.html loads only local scripts` + `node tools/offline-check.mjs public/tiny-dash` → `playableOffline:true`, `errors:[]` | 자동 | 코드 완료(미검증) |
| B8 | IP 규칙 위반: 코드 주석이 제3자 게임 이름을 적음 | `before.md`: 주석 위치 `game.js:79` | 가드 `forbidden words` (7단어) + 04 §5 "제3자 게임 이름 0건"은 금지어 목록 밖의 이름이므로 **코드 리뷰에서 눈으로 한 번 더** 확인 | 자동 + 수동 | 코드 완료(미검증) |
| B9 | 재시작이 랜덤 테마를 고르고 **저장**해 플레이어가 고른 테마를 덮어씀 | `before.md`(코드 읽기; 측정 키 없음) | R-06 | 자동 | 코드 완료(미검증) |
| B10 | `localStorage` 8곳에 try/catch 없음 → 사생활 보호 모드 등에서 예외 (`AGENTS.md` 위반) | `01` §3-A 코드 읽기 | R-07, R-08 + 가드 `game.js has no direct localStorage get/setItem` + Vitest `loadSave/writeSave` 예외 케이스 | 자동 | S2 대기 |

보고 형식(04 §11 "B1–B9 각각 한 줄"): 위 표의 "검증 방법" 열의 테스트 이름과 최종 실행 결과를 `04`/`before.md` 형식 표로 옮긴다.

## 5. 진입·종료 기준

### 진입 기준 (QA 인계 전)

- [ ] S0 완료: `index.html`에 `config.js`, `logic.js`(그리고 `ads.js`를 만들었다면 그것도)가 `game.js` 앞에 로드됨 (04 §2: 이전에는 둘 다 없었음)
- [ ] `npm install` 완료, `node_modules`에 vitest·playwright·three 있음
- [ ] 작업 브랜치가 `main`이 아님 (`AGENTS.md`)
- [ ] Logic·Integration 스토리마다 테스트 파일이 존재 (§2의 경로). 없으면 해당 스토리는 인계 불가
- [ ] 빠른 스모크(§8)가 통과해야 수동 QA(§3)를 시작

### 종료 기준 (04 §11 DoD 매핑)

| 04 §11 항목 | 이 계획의 확인 방법 | 합격 |
|---|---|---|
| Must 작업 전부 + 해당 수용 기준 | §2의 Must 111건 + §3의 서명 | 실패 0 |
| `npm test` 초록 | 실행 출력 첨부 (현재는 테스트 0개) | 종료 코드 0, 실패 0 |
| `npm run test:smoke` 초록 | 실행 출력 첨부 | 종료 코드 0, 실패 0, 재시도로 통과한 테스트는 "flaky"로 별도 표기 (config는 `retries: 0`, `playwright.config.js:6`) |
| `npm run measure after` | `measure-after.json`: 콘솔/페이지 에러 수(기준 0/0), 30 s 봇의 키 입력·사망·최고 점수(기준 47/5/8, `before.md`), `geometryLeak` | 에러 0/0. 시드가 같아도 맵이 다름을 명시 (04 §0) |
| 번들 크기 | `wc -c`로 HTML+CSS+JS 합계 | ≤ 100,000 B (읽은 시점 합계 84,839 B, §12) + vendor 따로 나열 (`three.min.js` 603,445 B, 폰트 15,596 B — 04 §0 인용) |
| `tools/offline-check.mjs` | `node tools/offline-check.mjs public/tiny-dash` | `playableOffline:true`, `errors:[]` |
| B1–B9 각각 한 줄 | §4 표 | 9줄 모두 채움 (B10 포함 10줄) |
| 금지어·광고 ID·가격 0, 광고 기본 DOM 0 | 가드 + A-01 + M-15 | 0건 |
| 코드 리뷰 1회, 배포 없음 | `/code-review` | 기록 있음 |
| QA 계획 | 이 문서 | 있음 |

### 버그 심각도와 차단 규칙 (qa-lead 표준 척도)

| 등급 | 예 | 이번 스프린트 |
|---|---|---|
| S1 치명 | 크래시, 진행 불가, 저장 데이터 손실(예: 옛 `tinydash_highscore` 기록 소실, 04 §9), 게임이 시작 안 됨, **`AGENTS.md` 위반 유입**(금지어, 광고 ID, 가격, 게임플레이 이점) | **차단** — 고치기 전 인계 불가 |
| S2 높음 | 핵심 기능 고장이나 플레이는 가능 (예: 360×640에서 D-pad가 독을 덮음, 탭이 이중 이동, B1 재현) | **차단** — 종료 기준 불충족 |
| S3 보통 | 우회 가능한 저하 (예: 모달 줄바꿈 어색, 특정 캐릭터 왕관 높이 어긋남) | 비차단. 오너에게 목록으로 보고, 우회 방법 적기 |
| S4 낮음 | 미관, 가로 모드 결함 (범위 밖) | 비차단. 기록만 |

추가 규칙: Must 테스트가 하나라도 실패하면 등급과 상관없이 해당 스토리는 Done이 아니다. 테스트 결함(테스트가 틀림)과 제품 결함을 구분해 기록한다. 버그 파일은 `/bug-report`로 만든다 (여기서는 만들지 않음).

### Playwright/Chromium을 실행할 수 없을 때

- 해당 테스트는 **UNVERIFIED**로 보고한다. 통과로 쓰지 않는다. 사유(브라우저 미설치, 샌드박스 네트워크 제한 — `before.md`/04 §10, WebGL 컨텍스트 실패 등)와 실제 오류 출력을 붙인다.
- DoD의 `test:smoke`, `measure`, `offline-check` 칸은 **체크하지 않은 채** 남긴다. Vitest만 통과한 것은 "부분 검증(Logic만)"으로 적는다.
- 코드 읽기나 grep으로 Playwright 항목을 대신 "확인"하지 않는다 (참고용 메모로만).
- 오너에게 결정 요청: 실행 가능한 환경에서 재실행할지, 위험을 알고 넘길지. 이 계획이 대신 정하지 않는다.

## 6. 기기 · 뷰포트

| 이름 | 뷰포트 | 옵션 | 실행하는 테스트 |
|---|---|---|---|
| desktop | 1280×720 (Playwright 기본값; `playwright.config.js`는 viewport를 지정하지 않음) | 마우스+키보드 | regression, ads, juice, skins, offline, R-09 |
| mobile-390 | 390×844 | `hasTouch:true`, `isMobile:true` | touch (전부), layout L-01/03/05/07, R-09 |
| mobile-360 | 360×640 | `hasTouch:true`, `isMobile:true` | layout L-02/04/06/08/09 (**컷 금지**) |

Playwright 설정 제안 (**설명만, 파일은 수정하지 않음**):
- 방법 A (설정 변경 없음, 권장): 각 spec 파일 위에서 `test.use({ viewport, hasTouch, isMobile })`를 선언한다. 이미 `baseURL`, swiftshader 인자, `webServer`가 있다 (`playwright.config.js:9-16`).
- 방법 B: `projects`에 위 3개를 두고 `testMatch`로 파일을 나눔. 실행 한 줄 필터가 편하지만 오너 승인이 필요한 설정 변경.
- `workers`: swiftshader는 CPU를 많이 쓴다. 불안정하면 `--workers=1`로 재현한다 (명령행 옵션, 설정 변경 아님).
- `retries`는 0 유지(`playwright.config.js:6`). 재시도로 숨기지 않는다.
- 타임아웃 60 s(`playwright.config.js:5`)는 첫 실행이 느릴 때 04 §9의 걱정과 맞다. 모자라면 테스트 단위로 `test.setTimeout`.

## 7. 스모크 범위 (빠른 부분집합)

태그 `@smoke`를 제목에 붙여 `npx playwright test -g @smoke`로 실행한다 (9개). 시간 목표는 **2분 이하 (target, 측정 전)**.

| # | 케이스 | 이유 |
|---|---|---|
| 1 | O-01 오프라인 시작 | 게임이 뜨는가 (S0 스크립트 태그, B7) |
| 2 | R-09 콘솔 에러 0 | 기본 건강 상태 |
| 3 | R-01 B1 | 가장 오래된 알려진 결함 |
| 4 | R-02 B2 | 핵심 규칙 |
| 5 | T-01 탭 전진 | 이번 스프린트의 핵심 기능 |
| 6 | T-02 D-pad 1칸 | 이중 이동 위험 |
| 7 | L-02 겹침 360×640 | 유일한 겹침 증거 |
| 8 | A-01 광고 DOM 0 | `AGENTS.md` 수익화 규칙 |
| 9 | J-01 M키 음소거 | 신규 상호작용 |

Vitest는 전부 빠르므로 스모크에서도 `npm test` 전체를 돌린다 (실행 시간은 미측정).
`/smoke-check`는 이 부분집합 통과가 선행 조건이다. 실패하면 빌드는 수동 QA로 가지 않는다.

## 8. 위험

| 위험 | 영향 | 대응 |
|---|---|---|
| **swiftshader 불안정/느림** (04 §9, `before.md`: 첫 로드 1,486 ms 중앙값; 경고 "GPU stall" 4개는 스크린샷 때문) | 가짜 실패/타임아웃 | 위치·상태를 `expect.poll`로 기다림, 스크린샷은 레이아웃 테스트 끝에서만, `--workers=1`로 재현, 재시도 통과는 flaky로 기록 |
| **capture 단계 `touchstart`가 UI 터치까지 받아 이중/유령 이동** (04 §9, 코드 읽기 추정, 실행 미확인) | 탭·D-pad 결함 | T-02, T-05; `startedOnUi` |
| **공유 재질 오염** (스킨 tint, 04 §9) | 다른 캐릭터/스킨 색이 변함 | S-05, M-13; 재질 복제 |
| **왕관이 히트박스에 포함** (`Box3.setFromObject(this.player)`가 자식 포함, 01 §0) | 억울한 사망 | S-02 |
| `playwright.config.js:15` `reuseExistingServer: true` | 포트 4173에 다른 서버가 떠 있으면 **엉뚱한 루트**를 테스트함 | 실행 전 `http://127.0.0.1:4173/tiny-dash/`가 이 저장소의 `public/`인지 확인, 아니면 서버를 끄고 재실행 |
| `tools/offline-check.mjs`는 `chromium.launch()`에 swiftshader 인자를 주지 않음(`tools/offline-check.mjs:8`) 그리고 `'playwright'`를 import(`:3`) | WebGL 컨텍스트 실패나 모듈 해석 실패로 `playableOffline:false`가 나올 수 있음 | O-01(설정의 swiftshader 인자 사용)과 비교. 둘이 다르면 숨기지 않고 둘 다 보고하고 원인을 기록 |
| `tools/serve.mjs`의 MIME 표에 `.woff2`가 없음 (`tools/serve.mjs:9`, 기본값 `application/octet-stream` `:16`) | 로컬 폰트가 다른 타입으로 내려감. 보통은 로드되지만 미확인 | 폰트 요청 상태만 확인(200). 이 때문에 실패하면 서버 도구 이슈로 기록 (수정은 이 계획의 범위 밖) |
| 무작위 나무가 전진을 막음 | 이동 테스트 가짜 실패 | 시드 고정(`Math.random` init script) + 막힘 시 재시도 ≤ 6 |
| 가변 시간 간격 (`THREE.Clock.getDelta`, 0.1 s로 제한 — `before.md`) | 느린 렌더에서 시간 기반 테스트가 어긋남 | 시간이 대상인 테스트(R-01, J-07)만 실시간 대기, 나머지는 상태 기반 |
| 튜닝 값이 `logic.js`의 `TUNING`에만 있고 게임이 안 씀 | 테스트는 초록, 게임은 옛 값 | 가드 `tuned literals`, M-16 |
| `loadSave`가 필드 형식을 검증하지 않음 (`logic.js:19`) | 손상된 저장으로 `applyRun` 예외 → 사망 처리 중 게임 멈춤 | `sanitizes wrong-typed fields` 테스트가 먼저 실패해야 정상 (결함 발견용) |
| 관찰용 필드(`particlePool`, 카메라 오프셋, `sound` 접근) 이름 미확정 | 해당 테스트 작성 불가 | 구현 후 확정; 없으면 `lead-programmer`와 훅 합의 |

## 9. 테스트 데이터 · 초기화

- **Vitest**: 테스트마다 `fakeStorage({...})`를 새로 만든다 (`tests/unit/helpers.js:8-11`). 전역 상태 없음. 시간은 `new Date(y,m,d,h,mi)`로 명시 (현재 시각 사용 금지). `TZ`는 한 번 `TZ=Asia/Seoul`로 따로 실행.
- **Playwright**: 테스트마다 새 컨텍스트(기본 동작) + `addInitScript`로 `localStorage.clear()` 후 필요한 키만 시드. 시드 대상 키: `tinydash_save_v1`, `tinydash_highscore`, `tinydash_theme`, `tinydash_character`, `tinydash_skin`, `tinydash_muted` (값 형식: `tinydash_muted`는 `'0'/'1'` — `game.js:41,455`; 나머지는 04 §12 / `logic.js:6`).
- **난수**: 게임 내장 시드 훅 없음(Grep 0건) → `Math.random`을 `addInitScript`로 시드 고정 (BEFORE 측정과 같은 12345 방식, `before.md`). 튜닝 후 맵이 달라지므로 BEFORE와 같은 맵이라고 주장하지 않는다 (04 §0).
- **광고 켜기 테스트(A-03)**: 파일 수정 없이 `page.route`로 `config.js` 응답을 바꾼다.
- **시계**: 자정 롤오버·목표는 Vitest에서만 (`dateStr` 인자). 브라우저 테스트에서는 `page.clock`을 쓰지 않는다 (필요해지면 그때 별도 결정).

## 10. 실행 명령

```bash
npm test                                   # Vitest (tests/unit)
TZ=Asia/Seoul npx vitest run tests/unit/logic.test.js   # UTC 함정 확인용 추가 실행
npm run test:smoke                         # Playwright 전체 (tests/smoke)
npx playwright test -g @smoke --workers=1  # 빠른 부분집합
node tools/offline-check.mjs public/tiny-dash
npm run measure after                      # docs/ccgs-demo/measure-after.json
wc -c public/tiny-dash/index.html public/tiny-dash/css/*.css public/tiny-dash/js/*.js
```

## 11. 컷라인과 테스트의 관계 (04 §7)

| 컷 순서 | 같이 빠지는 테스트 | 남는 증거 |
|---:|---|---|
| 0 | Should 스킨/이어하기 (SH1–SH4): S-02 | gold만 |
| 1 | S8 축소: 핵심(B1·B2·B3·오프라인·탭·겹침 390+360·광고 DOM 0·음소거)만 | S-01, J-05 빠짐. R-06, R-12, T-03..T-05, R-04, R-05, R-08, R-10, R-11, R-13, J-03, J-04 같은 Should도 빠질 수 있음. **단, B10(R-07)과 L-02는 04 §7 "절대 컷 금지"라 유지.** R-06(B9)은 DoD 때문에 유지 권고 — 빠지면 수동 확인으로 대체하고 표에 "수동" 표기 |
| 2 | S6 스킨 렌더 | S-03..S-05 빠짐, 스킨은 Vitest 로직으로만 |
| 3 | S5 파티클 | J-05, J-06 빠짐 (`stepParticle` Vitest 4개는 S1이라 유지) |
| 4 | S5 흔들림 | J-07, J-08 빠짐 |
| 5 | S7 `ads.js` DOM | `ads.test.js`, A-03 빠짐. A-01/A-02는 유지(기본 꺼짐 증거) |
| 6 | S5 `playChime` | M-07 빠짐 |

절대 유지: Vitest `logic.test.js` 전부, `guards.test.js` Must, R-02, R-03, R-07, L-02, DoD 실행.

## 12. 현재 상태 (실제 실행 결과, 2026-10-28 읽은 시점)

| 확인 | 결과 |
|---|---|
| `ls tests/unit tests/smoke` | `tests/unit`: `helpers.js` 하나뿐. `tests/smoke`: 비어 있음 → **자동 테스트 0개, 통과 기록 없음** |
| `npx vitest run --list` | 실패: `CACError: Unknown option '--list'` (이 vitest 버전에서 지원하지 않음). 그래서 테스트 목록 열거는 못 함. `npm test`는 04 §2가 이미 "No test files found, 종료 코드 1"로 기록 |
| `wc -c` | `index.html` 4,046 · `css/style.css` 9,500 · `js/`: `config.js` 547, `constants.js` 2,650, `game.js` 27,585, `lane.js` 6,938, `logic.js` 9,905, `main.js` 128, `models.js` 17,506, `sound.js` 6,034 → **HTML+CSS+JS 합계 84,839 B** (04 §0의 82,567 B보다 +2,272 B; 병렬 구현 중이라 계속 바뀜). 100,000 B까지 15,161 B (계산) |
| `git status` | `lane.js`, `logic.js` 수정됨 (구현 진행 중) |
| Playwright/Chromium 실행 | **실행하지 않았다.** 이 세션에서는 Bash 사용이 도중에 거부되어 (읽기 전용 확인 일부만 수행) 브라우저 설치 여부와 `test:smoke` 가능 여부는 **UNVERIFIED** |
| `measure-before.json`, `offline-before.json` | 읽음: `staleGameOverModal.modalShownWhileAlive`, `laneExistsUnderPlayer`, `scoreAfterT`, `bestSaved`, `geometryLeak`, `tapOnPlayfieldMovesForward:false`; offline `playableOffline:false` |
| 현재 `index.html`/`game.js` | 읽은 범위: `index.html`의 요소 id들(위 §2 인용), `game.js:41,444,454-456`(음소거 연결이 이미 들어옴), `main.js:5`. 나머지 `game.js` 줄 번호는 읽지 않아 이 문서가 새로 인용하지 않았다 |

## 13. 문서 간 차이 (QA가 발견, 결정은 하지 않음)

- 이름 차이: 01은 `localDateKey`, `normalizeState`, `events.goalCompleted`, 저장 키 `tinydash_progress`; 코드·04는 `localDateString`, `loadSave`(정규화 없음), `events.goalDone`, `tinydash_save_v1` (04 §12가 코드 방식 유지를 결정). 이 계획은 코드 이름을 쓴다.
- 01 §5의 `normalizeState` 기준(음수·NaN·문자열 → 기본값)은 `loadSave`에 아직 없다 (`logic.js:19`) → §2.1 `sanitizes …` 두 테스트로 확인.
- 일일 목표: 01은 "60칸 1개", 코드는 6개 풀 (04 §12가 코드 유지). 따라서 목표 경계 테스트는 `day60` 목표를 명시해서 쓴다.
- 04 §5 US-4는 흔들림 대상을 "카메라 오프셋"이라 적었지만 접근 가능한 필드명이 문서에 없음 (J-07/J-08 관찰 훅 필요).
- 04 §7 컷라인 1번 괄호의 "핵심" 목록에 B9·B10·콘솔 에러가 없다. B10은 같은 문서 마지막 문단이 "절대 컷 금지"로 지정. 이 계획은 B10을 Must, B9를 DoD 때문에 Must로 둠.

## Decisions taken without asking

1. **자동 테스트는 총 139개 제안 (Vitest 95, Playwright 44)**, 수동 17개. Must 111 / Should 16 / Droppable 12. 근거: 04 §5의 [V]/[P]/[M] 표기를 1:1로 펼쳤고, 컷라인 순서로 Droppable을 지정.
2. **스토리 유형은 04 §5에서 추정(inferred)** — 스토리 파일에 `Type`이 없음. 혼합 스토리는 위험이 큰 쪽(Integration, UI)을 주 유형으로.
3. **B10을 Must, B9를 Must(DoD 때문)로** 올림. 04 §7 컷라인 1번의 핵심 목록과 다르지만 같은 문서의 "절대 컷 금지"와 DoD §11을 따름.
4. **코드 이름(`localDateString`, `events.goalDone`, `tinydash_save_v1`)을 기준**으로 테스트를 적음 (04 §12 결정 + 사용자 지시).
5. **Playwright 설정은 바꾸지 않고** 각 spec에서 `test.use`로 뷰포트를 지정하는 방법 A를 권장 (방법 B는 설명만).
6. **사망은 `triggerGameOver` 직접 호출로 유도**하고 실제 충돌 사망은 R-09 하나에서만 확인 (속도·결정성). 시그니처는 구현 후 확인.
7. **`Math.random`은 init script로 시드 고정** (게임 내장 훅이 없으므로), 광고 켜기 테스트는 `page.route`로 `config.js` 응답 교체.
8. **vendor 파일은 금지어 grep에서 조용히 제외하지 않음** — 걸리면 결과를 보고하고 오너 결정으로 올림.
9. **Chromium 실행 불가 시 UNVERIFIED로 보고**, DoD 칸은 비워 둠, 대체 grep을 통과로 세지 않음.
10. **B4는 수치 합격선을 지금 정하지 않음** — "BEFORE(+4,256)보다 뚜렷이 작음"만 쓰고 정확한 기준은 첫 측정 뒤 (새 임계값을 지어내지 않기 위해).
11. **수동 점검의 수치 기준(탭 지연, 대비, 프레임)은 정하지 않고** 체감/눈 판단으로 기록하며, 수치는 측정 도구가 생긴 뒤에만 보고.
12. **스크린샷 증거는 `QA_EVIDENCE=1`일 때만 `docs/production/qa/evidence/tiny-dash-v1.1/`에 저장**하는 방식을 제안 (평소 실행이 문서 폴더를 건드리지 않게).
13. **Director 게이트는 NOT ASSESSED — lite install**, 백필(스토리 파일에 QA Test Cases 기록)은 하지 않음 (스토리 파일이 없고 출력은 이 파일 하나라는 지시).
