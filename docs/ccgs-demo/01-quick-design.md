# Quick Design Spec: Tiny Dash v1.1 (복귀 이유 + 손맛 + 모바일)

**Type**: New Small System
**Scope**: 하루 목표, 플레이로 얻는 스킨 3종, 타격감(흔들림·파티클·소리·음소거), 모바일 터치/레이아웃 수정, 값싼 버그 수정. 상점·돈·광고·새 캐릭터·새 레인은 하지 않는다.
**Date**: 2026-10-28
**Estimated Implementation**: 약 60분 (기능별 표는 맨 아래 §7)
**Mode**: DEMO (질문 없이 진행). 리뷰: `solo` — director 검토 NOT ASSESSED (lite install).
**GDD Reference**: GDD 없음. `docs/ccgs-demo/before.md`를 설계 기록으로 사용. 이전 quick spec: 없음. 관련 제안서: `docs/ccgs-demo/03-economy-plan.md` (스킨 6종·목표 3개·연속일수 제안; 이 v1.1은 그 부분집합이며 수치가 다르면 이 문서가 우선).

## 0. 숫자 읽는 법 (증거 규칙)

- **기존 동작**의 숫자는 `파일:줄`을 붙였고 이번에 직접 읽어 확인했다.
- **새 숫자**(목표량, 파티클 수, 흔들림 크기 등)는 전부 **"target (not measured)"** — 설계 목표이지 측정값이 아니다. 사람 플레이 데이터는 없다. 유일한 측정은 봇 30초: 5번 죽음, 최고 8점 (`before.md` 표 "30 s play").
- 코드 크기: 현재 73,270 B (`before.md` 파일 표, 커밋 `e4a3692` 기준). 상한 100 KB (`AGENTS.md`). 이번 추가분은 target 약 +12 KB (not measured) → 구현 후 `npm run measure`로 실측.
- 확인한 코드 사실:
  - 스테이지 길이 50, 보너스 10, 루프 속도 +15% — `constants.js:100-102`
  - 캐릭터 5종 — `constants.js:17-23`
  - 점프 0.17초, 높이 0.45 — `game.js:41-42`; 허리케인 대기 18초 — `game.js:54`
  - 저장 키 `tinydash_highscore/_character/_theme` — `game.js:27,31,32`; **모두 try/catch 없음** (`game.js:27,31,32,141,154,176,218,507`) — `AGENTS.md` 규칙 위반 상태
  - 점수 = 가장 멀리 간 z + `bonusScore` — `game.js:427-432`, 저장 시 합산 `game.js:494`
  - 스와이프 임계값 30px 초과 — `game.js:346`; 탭 핸들러 없음 (`game.js:332-355`)
  - 게임 오버 650ms 타임아웃 — `game.js:506-508`; 재시작은 타임아웃을 지우지 않음 (`game.js:435-488`)
  - 사망 지점: 차 `game.js:656-658`, 물 `694-697`, 열차 `735-736`, 허리케인 `622`, 강 밖 `687`
  - 플레이어 충돌 상자는 `Box3.setFromObject(this.player)` — `game.js:650,729` (**플레이어에 붙은 모든 자식 메쉬가 히트박스에 포함됨** → 모자는 자식으로 붙이면 안 됨, §3-C)
  - `sound.js`: 효과음 7종, `isMuted` 플래그는 있으나 UI 없음 (`sound.js:7`, 각 `play*`가 `sound.js:25,47,78,100,121,140,158`에서 검사)
  - 모바일 D-pad: `bottom:24px; right:24px`, 56px 3×2 격자, gap 8 (`style.css:327-337`); 작은 화면 조건 `(pointer: coarse), (max-width: 768px)`에서 캐릭터 독은 `bottom:84px` (`style.css:359-369`)
  - 캐릭터 독: 버튼 48px × 6개, gap 8, 좌 24px (`style.css:140-148,158-182`, `index.html:55-62`)

## 1. Overview

v1.1은 세 가지를 더한다. (1) **오늘의 목표**와 **플레이로만 얻는 스킨 3종**으로 "내일 또 올" 이유를 만든다. (2) **흔들림·파티클·합성 효과음·음소거**로 죽고 뛰는 순간의 손맛을 올린다. (3) **탭=전진, 겹치지 않는 모바일 HUD/D-pad**로 폰에서 바로 놀 수 있게 한다. 같은 코드를 건드리는 값싼 버그(B1, B3, B8, B9, localStorage try/catch)도 함께 고친다. 돈으로 바뀌는 것은 없다: 스킨은 겉모습뿐이고 점수·속도·히트박스·난이도에 영향이 없다.

## 2. Core Loop

| 층 | 내용 |
|---|---|
| 순간 (≈0.2–2초) | 입력 → 0.17초 점프(`game.js:41`) → 착지 먼지 + 점프음 → 다음 칸 판단. 죽으면 흔들림 + 파티클 + 효과음 (즉시 피드백 목표 ≤ 0.5초, target) |
| 한 판 (≈30초–몇 분) | 앞으로 전진 → 점수 + 50칸마다 스테이지 클리어(+10, 테마 변경, `constants.js:100-101`) → 죽음 → 모달: 점수 / BEST / **오늘 목표 진행 / 다음 스킨까지** → 즉시 재시작(Space/Enter/탭) |
| 세션·날짜 | 오늘 목표 달성 → 알림음 + 배지. 누적 기록으로 스킨 해금 → 다음 날 새 목표 → 복귀 이유. 자연스러운 멈춤점: 목표 달성 직후 |

## 3. Core Rules

### A. 버그 수정 묶음 (같은 코드 근처, 값쌈)

| # | 이번 버전 | 규칙 |
|---|---|---|
| B1 | **수정** | `triggerGameOver`가 타임아웃 id를 `this._goTimer`에 저장. `resetGame`(`game.js:435`) 첫 줄에서 `clearTimeout(this._goTimer)`. 재시작 후 모달이 다시 뜨지 않는다 |
| B3 | **수정** | 점수 합계 > 0 인 판 중에는 T 키(`game.js:277-280`)와 테마 배지 클릭(`game.js:195-198`)을 **무시**한다 (점수 0일 때만 테마 변경 + 리셋). 기록이 조용히 사라지지 않는다 |
| B9 | **수정** | 재시작이 고르는 랜덤 테마는 저장하지 않는다: `game.js:442`를 `setTheme(randKey, false, false)`로 (`persist=false`, 시그니처 `game.js:216`). 플레이어가 고른 테마 키는 유지 |
| B8 | **수정** | `game.js:79` 주석의 제3자 게임 이름을 제거 (IP 규칙). 주석만 바꿈 |
| B10 (신규, 코드 읽기) | **수정** | `localStorage` 접근 8곳(위 목록)을 `safeGet/safeSet`(try/catch, `logic.js`)로 교체. 사생활 보호 모드에서 생성자가 던지는 문제 방지 |
| B5, B6 | **수정** (§3-D) | 모바일 HUD/D-pad 겹침 |
| B2 | 보류 | 뒤로 가기 제한 없음. 단 일일 목표는 **가장 멀리 간 z** 기준이라 뒤로 걷기로 불릴 수 없다 (§3-B) |
| B4 | 보류 | 레인 geometry 누수 (`game.js:449-452`, `556-562`). 안전하게 고치려면 공유 재질(`CommonMaterials`)과 구분하는 dispose 순회 + 검증이 필요 → 1시간 초과 위험. v1.1.1 후보. 이번 파티클은 **풀 48개 고정**이라 누수를 늘리지 않게 설계 |
| B7 | 보류 | 오프라인 불가(CDN). Three.js 603,445 B 복사 + 폰트 대체 + `index.html:14-19` 수정이 필요하고 오너가 vendor 파일을 승인해야 함. **`AGENTS.md`의 "오프라인 실행" 규칙은 이 버전에서도 미충족** — 오너에게 명시적으로 알림 |

### B. 오늘 목표 · 최고 기록 · 스킨 (순수 로직: `public/tiny-dash/js/logic.js`)

**날짜 키**: 로컬 시간 `YYYY-MM-DD`. `getFullYear()`, `getMonth()+1`, `getDate()`를 0 채움. **`toISOString()`(UTC) 사용 금지.**

```js
// logic.js — DOM 없음, 브라우저 전역 TinyDashLogic 로 노출 (Vitest는 import 후 globalThis에서 읽음)
localDateKey(date = new Date()) -> 'YYYY-MM-DD'
```

**자정 넘김**: 타이머 없음. 날짜 키는 (1) 페이지 로드, (2) 판 시작(`resetGame`), (3) 판 종료(`applyRun`)에서 계산한다. 저장된 `daily.date !== today`이면 `daily = {date: today, lanes: 0, done: false}`로 새로 시작 (과거로 시계가 돌아가도 "다르면 새 날"로 처리 — 불이익 없음). 판이 자정을 넘기면 **죽은 시점의 날짜**로 기록한다.

**상태** (`tinydash_progress`, JSON 1개 키):
`{ v:1, totalLanes, goalDays, daily:{date, lanes, done}, }` — 최고 기록은 기존 `tinydash_highscore` 유지 (`game.js:27`), 중복 저장 안 함.

```js
DAILY_GOAL_LANES = 60                 // target (not measured). 스테이지 1(50칸)보다 약간 많음
normalizeState(raw) -> state          // 깨진/없는 JSON → 기본값, 음수·NaN → 0, 알 수 없는 키 버림
applyRun(state, run, todayKey) -> { state, events }
  // run = { lanes, total, bestBefore }   lanes = 이번 판 score(가장 멀리 간 z), total = score+bonus (game.js:494)
  // events = { newBest:boolean, goalCompleted:boolean, unlocked:string[] }
unlockedSkins(state, best) -> string[]   // 저장값에서 매번 계산 (저장 삭제해도 최고기록 기준 스킨은 best로 재계산)
nextSkinProgress(state, best) -> { id, have, need } | null
```

규칙:
1. `lanes`는 **그 판의 `this.score`**(최대 z, `game.js:427-428`)이며 보너스(+10)·뒤로 걷기는 제외 → 같은 칸을 왔다갔다 해도 오르지 않는다.
2. `daily.lanes += lanes`; `daily.lanes >= DAILY_GOAL_LANES`이고 `done`이 false면 `done = true`, `goalDays += 1`, `events.goalCompleted = true` (하루 1회만).
3. `totalLanes += lanes`.
4. `newBest = total > bestBefore` (기존 `game.js:495` 규칙과 동일).
5. `unlocked` = 이번 판 **이후** 해금 목록 − 이전 해금 목록.
6. 해금은 영구(선택 가능 목록에서 다시 잠기지 않음). 저장소가 비면 `totalLanes/goalDays` 조건 스킨은 다시 잠긴다 (경고 문구 없음).

**스킨 3종** (캐릭터 5종 모두에 적용되는 변형, 코드로 생성, 에셋 파일 없음):

| id | 이름(예시) | 모양 | 해금 조건 (**target, not measured**) |
|---|---|---|---|
| `gold` | 금빛 | 몸 재질 색을 금색으로 곱함(tint) | 최고 기록 ≥ 30 |
| `night` | 한밤 | 어두운 남색 tint + 눈만 밝게 유지 | 누적 레인 ≥ 300 |
| `crown` | 왕관 | 작은 노란 왕관 (상자 3개) | 일일 목표를 **서로 다른 3일** 달성 (`goalDays ≥ 3`) |

기본 외형(`none`)은 항상 사용 가능. 기준 숫자의 근거: 봇 30초 최고가 8점이라 30은 "몇 판 연습" 수준으로 가정한 가설일 뿐, 사람 데이터 없음 → 플레이테스트 후 조정.

**렌더링 규칙 (히트박스 보호)**:
- tint는 재질을 **복제**한 뒤 색만 곱한다 (공유 재질 오염 금지). 크기·위치 불변.
- 왕관은 `this.player`의 **자식이 아니다.** `Box3.setFromObject(this.player)`(`game.js:650,729`)가 자식을 포함하므로 자식으로 붙이면 히트박스가 커진다. 대신 `this.playerFakeShadow`(`game.js:586-589`)처럼 별도 메쉬를 매 프레임 플레이어 위치/회전에 맞춰 이동시킨다. 캐릭터 교체(`applyCharacterMesh`, `game.js:162-173`) 시 재부착.
- 캐릭터별 머리 높이 표: 5개 값 (구현 중 눈대중으로 맞춤, 수동 확인).

**선택 UI**: 캐릭터 독(`index.html:55-62`) 끝에 🎨 버튼 1개. 누르면 해금된 스킨을 순환(`none → gold → ...`). 선택 저장 `tinydash_skin` (저장된 값이 잠겨 있으면 `none`). 게임 오버 모달에 한 줄 추가: `오늘 목표 34/60` 또는 `오늘 목표 달성!`, 그리고 `다음 스킨: 금빛 (최고 기록 12/30)`. 새 기록이면 `NEW BEST!` 표시.

### C. 손맛 (Juice) — 합성만, 파일 없음

| 효과 | 규칙 (수치는 모두 target, not measured) |
|---|---|
| 화면 흔들림 | 죽을 때 카메라 위치에 무작위 오프셋. 크기 0.25 world 단위, 280ms 선형 감쇠. 참고: 카메라 세로 범위는 ±8.5 → 17 단위 (`game.js:76-77`)이므로 0.25 ≈ 화면 높이의 약 1.5% (산술, 844px 화면에서 약 12px). 스테이지 클리어는 0.1 단위/150ms. 착지엔 없음 |
| 흔들림 구현 주의 | 카메라는 `lerp`로 위치를 갱신(`game.js:752-753`)하므로 오프셋을 누적하면 안 된다: 매 프레임 `이전 오프셋 빼기 → lerp → 새 오프셋 더하기` |
| 접근성 | `prefers-reduced-motion: reduce`이면 흔들림 0 |
| 파티클 | 작은 상자 풀 **48개 고정**(시작 시 1회 생성, geometry 1개 공유, 재질 색 4종 이내). 착지 먼지 6개, 사망 18개(원인별 색: 차/열차=주황, 물=파랑, 허리케인=회색), 스테이지 클리어 24개. 수명 0.25–0.6초. 이벤트당 새 객체 생성 금지 |
| 파티클 순수 함수 | `stepParticle(p, dt) -> p` (중력 적용, y<0이면 0에 고정, `life<=0`이면 `dead:true`) — Vitest용 |
| 사망 연결 | 사망 4곳(`622, 658, 697, 736`)에서 `triggerGameOver(reason, icon, kind)`로 `kind`('car'/'water'/'train'/'wind') 전달 → 흔들림·파티클은 `triggerGameOver`(`game.js:490`) 한 곳에서 실행. 강 밖(`687`)은 'water' |
| 소리 | 기존 7종 유지. 신규 `playChime(kind)` 1개: `'best'`(3음), `'goal'`(4음 상승). 모두 `OscillatorNode`, 오디오 파일 없음. 첫 사용자 입력 전에는 `AudioContext` 생성 안 함(기존 `sound.init`, `sound.js:10-20`) |
| 음소거 | 상단 HUD에 🔊/🔇 버튼(40×40px target) + `M` 키. `sound.isMuted`(`sound.js:7`) 설정, 저장 `tinydash_muted`. 모든 `play*`가 이미 `isMuted`를 검사(`sound.js:25…158`); `playChime`도 동일하게 검사 |

### D. 모바일 터치 · 레이아웃 (B5, B6)

**제스처** (순수 함수, `logic.js`):

```js
classifyGesture(dx, dy, dtMs, startedOnUi) -> 'up'|'down'|'left'|'right'|'tap'|'none'
```
- `startedOnUi === true` → `'none'` (D-pad, 독, 배지, 음소거, 모달에서 시작한 터치는 제스처 아님).
- `max(|dx|,|dy|) > 30` → 스와이프. 기존 규칙 유지(`game.js:346-353`): 가로 우세면 `dx>0 → right`, 아니면 `left`; 세로 우세면 `dy<0 → up`(전진), 아니면 `down`. **경계: 정확히 30px는 스와이프 아님.**
- `max(|dx|,|dy|) <= 30` 이고 `dtMs <= 300` (target) → `'tap'` = 전진 `move(0,1)`.
- 그 외(느린 작은 움직임) → `'none'`.
- `move()`는 점프 중이면 무시(`game.js:385`)하므로 연타해도 이중 이동 없음. 게임 오버 중 탭은 재시작이 아니라 무시(`game.js:340` 유지); 재시작은 버튼/모달 탭.
- `touchstart`는 **capture 단계**에서 시작 대상과 시간을 기록한다. 이유: D-pad 버튼이 `touchstart`에서 `stopPropagation`(`game.js:311`)하여 window의 `touchstart`(`game.js:334`)가 안 불리는 반면 `touchend`는 window까지 올라오므로, 이전 터치 좌표와 비교해 **유령 이동이 생길 수 있다 (코드 읽기 추정, 실행으로 확인 안 함)**. capture + `startedOnUi`로 막는다.

**레이아웃** (`(pointer: coarse), (max-width: 768px)` 안에서 / 폭 ≤ 480px 규칙 추가):
- 목표: 390×844와 360×640(target)에서 `#score`, BEST, 테마 배지, 스테이지, 음소거, 캐릭터 독, D-pad의 `getBoundingClientRect`가 **서로 교차하지 않고** 모두 화면 안.
- 상단 HUD: `#ui-container` 패딩 24→12px, `.top-bar`에 `flex-wrap: wrap; gap: 8px`. 점수/BEST 배지 패딩·폰트 축소. 테마 배지는 아이콘만(이름 숨김, 🔀 숨김; `white-space: nowrap`로 한 글자씩 줄바꿈 방지). 로고(`style.css:372-376`, top 74px)는 폭 ≤ 480px에서 숨김.
- 하단: **세로로 쌓는다.** D-pad는 `bottom:12px; right:12px`, 버튼 48px(터치 최소 44px 이상), 캐릭터 독은 그 **위** (`bottom:124px`), 버튼 40px로 축소(🎨 포함 7개). 가로 폭 산술(CSS에서 유도, 측정 아님): 독 7×40 + 6×6 + 패딩 20 + 테두리 6 = 342px ≤ 390 − 2×12. 이전 상태: 독 폭 354px(`style.css:158-182` 기준), 왼쪽 24px → 오른쪽 끝 378px; D-pad 왼쪽 끝 390−24−184 = 182px이고 세로 범위가 겹침 (독 `bottom:84px` vs D-pad 높이 120px, `style.css:334-337,366-368`) → B6 재현(`before-4-mobile.png`).
- 가로(landscape) 폰은 이번 범위 밖 (수동 확인만).

## 4. Tuning Knobs

모든 값은 `public/tiny-dash/js/tuning.js`(DOM 없음, 상수 객체 1개)에 둔다. (참고: 템플릿의 `assets/data/*.json` 규칙은 이 저장소 구조(정적 파일, 빌드 없음)와 맞지 않아 JS 상수 파일로 대체 — Decisions 참고.)

| Knob | Default (target) | Range | Category | 이유 |
|---|---|---|---|---|
| `DAILY_GOAL_LANES` | 60 | 30–150 | gate | 스테이지 길이 50(`constants.js:100`)보다 약간 많음 → 1–2판 |
| `SKIN_GOLD_BEST` | 30 | 10–100 | gate | 첫 해금을 빨리 |
| `SKIN_NIGHT_TOTAL_LANES` | 300 | 100–1000 | gate | 며칠 플레이 |
| `SKIN_CROWN_GOAL_DAYS` | 3 | 2–7 | gate | 복귀 이유 |
| `TAP_MAX_MS` | 300 | 150–500 | feel | 탭/길게누름 구분 |
| `SWIPE_MIN_PX` | 30 (기존 `game.js:346`) | 20–50 | feel | 기존 유지 |
| `SHAKE_DEATH_AMP / MS` | 0.25 / 280 | 0–0.5 / 100–500 | feel | 읽히되 멀미 없게 |
| `SHAKE_STAGE_AMP / MS` | 0.1 / 150 | 0–0.3 / 50–300 | feel | 보조 효과 |
| `PARTICLE_POOL` | 48 | 24–96 | feel/성능 | 누수 없는 고정 풀 |
| `PARTICLES_LAND/DEATH/STAGE` | 6 / 18 / 24 | 0–풀 크기 | feel | 가독성 |
| `HUD_BREAKPOINT_PX` | 480 | 400–600 | feel | 390px 폰 대응 |

## 5. Acceptance Criteria

표기: **[V]** Vitest(`tests/unit/`), **[P]** Playwright(`tests/smoke/`), **[M]** 수동. 새 수치는 모두 target.

**버그 수정**
- [ ] [P] B1: 죽자마자 650ms 안에 Enter → 800ms 후 `#modal-overlay`가 `display:none`이고 `isGameOver===false`
- [ ] [P] B3: 점수 > 0에서 `T` 키/배지 클릭 → 점수와 `tinydash_highscore` 불변. 점수 0에서는 테마 변경됨
- [ ] [P] B9: 테마 `snow` 저장 후 죽고 재시작 5회 → `localStorage.tinydash_theme === 'snow'`
- [ ] [P] B10: `Storage.prototype.getItem/setItem`이 던지는 상태에서 페이지 로드 → 콘솔 에러 0, 게임 시작
- [ ] [P] B8: `public/` 에 금지어(`공식|official|crossy|길건너|grok|그록|collab`) grep 0건 + 제3자 게임 이름 0건 (기존 deploy guard와 동일 기준)

**날짜·목표·스킨 ([V] 위주)**
- [ ] [V] `localDateKey(new Date(2026, 0, 5, 23, 59))` → `'2026-01-05'`; `new Date(2026,0,6,0,0)` → `'2026-01-06'`; 월/일 한 자리 0 채움
- [ ] [V] UTC 함정: `TZ=Asia/Seoul`(UTC+9)에서 `new Date(2026,0,5,1,0)`(UTC로는 1월 4일)이 `'2026-01-05'` — `toISOString` 쓰면 실패하는 케이스
- [ ] [V] 자정 롤오버: `daily.date`가 어제면 `applyRun` 후 `daily.lanes`는 오늘 판만 반영
- [ ] [V] 목표 경계: 합계 59 → `goalCompleted=false`; 60 → `true`; 같은 날 한 번 더 → `goalDays` 추가 증가 없음
- [ ] [V] 뒤로 걷기/보너스는 `lanes`에 영향 없음 (입력이 `score`라서; 호출부 단위 확인은 [P])
- [ ] [V] `normalizeState`: `null`, `'abc'`, `{totalLanes:-5}`, `{totalLanes:'x'}` → 모두 유효한 기본 상태
- [ ] [V] `unlockedSkins`: best 29 → `gold` 없음, 30 → 있음; totalLanes 299/300; goalDays 2/3 경계. 저장 삭제 + best 30이면 `gold` 유지
- [ ] [V] `nextSkinProgress`가 가장 가까운 잠긴 스킨의 `have/need` 반환, 모두 해금이면 `null`
- [ ] [P] 스킨 선택 후 `Box3.setFromObject(game.player)` 크기가 `none`과 오차 1e-6 이내 (히트박스 불변, 5캐릭터 × 3스킨)
- [ ] [P] 해금 전 스킨은 🎨 순환에 나오지 않음; 잠긴 값이 저장돼 있으면 `none`으로 시작
- [ ] [M] 모달에 목표 진행·다음 스킨 줄이 읽히고 한국어

**손맛**
- [ ] [V] `stepParticle`: dt 후 `life` 감소, `y`가 0 아래로 안 내려감, `life<=0` → `dead`
- [ ] [P] 20번 죽고 재시작 후 `particlePool.length === 48` 이고 `renderer.info.memory.geometries` 증가분에 파티클 기여 0 (B4가 남아 있으므로 파티클 풀 크기와 파티클 geometry 개수 1로 확인)
- [ ] [P] 사망 직후 카메라 오프셋이 0이 아니고 400ms 후 0 (오프셋 누적 없음); `reduced-motion` 에뮬레이션에서는 항상 0
- [ ] [P] `M` 키 → `sound.isMuted===true` + `tinydash_muted==='1'`, 새로고침 후 유지; 버튼 상태 아이콘 동기화
- [ ] [P] 오디오 파일 요청 0건 (`.mp3/.wav/.ogg` 네트워크 로그)
- [ ] [M] 죽음의 흔들림/파티클이 "묵직하되 불쾌하지 않음", 연속 5판에도 멀미 없음; 음소거 중 완전 무음
- [ ] [M] 프레임: 파티클 중 끊김 체감 없음 (수치 보고는 `npm run measure` 실측 후에만)

**모바일**
- [ ] [V] `classifyGesture`: (0,0,100)→tap; (30,0,100)→tap(경계); (31,0,100)→right; (0,-31,100)→up; (0,31,100)→down; (-31,5,100)→left; (5,5,400)→none; `startedOnUi=true`→none
- [ ] [P] 390×844 터치 에뮬레이션: 빈 곳 탭 → `playerGrid.z` +1; D-pad 버튼 탭 → +1 (이중 이동 아님); 스와이프 40px → 해당 방향 1칸
- [ ] [P] 390×844 와 360×640: 요소 7종 사각형 쌍별 교차 0, 모두 뷰포트 안, 테마 이름이 한 글자씩 줄바꿈되지 않음(배지 높이 < 폭)
- [ ] [P] D-pad 버튼 최소 44×44px
- [ ] [M] 실제 폰: 엄지로 D-pad와 캐릭터 독을 오조작 없이 사용, BEST 배지 잘리지 않음

**회귀·규칙**
- [ ] [P] 로드 후 콘솔/페이지 에러 0 (기준: `before.md` 0/0)
- [ ] [P] 키보드 방향키·WASD·1–5·R·Space/Enter 기존대로 동작
- [ ] [V] 점수 공식 불변: `score + bonusScore` (`game.js:494`), 스테이지 보너스 10
- [ ] [M] `AGENTS.md` 점검: 구매·광고 코드 0, 스킨이 점수/속도/히트박스/난이도에 영향 없음, 가격 표시 없음
- [ ] 게임 코드 합계(HTML+CSS+JS) ≤ 100 KB — `npm run measure`로 실측해 보고 (기준 73,270 B)

## 6. Non-goals (이번 버전에서 하지 않음)

- 돈·상점·가격·광고·보상형 광고·분석 스크립트 (`AGENTS.md`; 광고 계획은 `03-economy-plan.md`로 분리)
- 스킨 구매/랜덤 뽑기, 연속 일수(streak), 하루 여러 목표, 서버 시간/리더보드
- 새 캐릭터·새 테마·새 레인 종류, 배경 음악, 오디오 파일, 일시정지
- B2(뒤로 가기 제한), B4(레인 dispose), B7(오프라인 vendor) — 보류
- 가로 모드 폰 최적화, 접근성 전면 개편(색약 등)
- 사람 플레이 데이터 기반 밸런스 확정 (모든 새 수치는 가설)

## 7. 구현 시간 (합계 ≈ 60분, 추정)

| # | 작업 | 분 |
|---|---|---:|
| A | 버그 B1, B3, B8, B9, B10 (+ Playwright 5개) | 10 |
| B | `logic.js`(날짜·목표·해금·제스처·파티클 step) + Vitest | 14 |
| C | 스킨 렌더(tint·왕관·히트박스 검증) + 🎨 선택 + 모달 한 줄 | 9 |
| D | 탭/스와이프 연결 + 모바일 CSS(B5, B6) + 겹침 테스트 | 10 |
| E | 흔들림 4 + 파티클 풀 6(합쳐 10) + 음소거·`playChime` 4 | 14 |
| — | 통합 확인(`npm test`, `npm run test:smoke`, `npm run measure`) | 3 |
| | **합계** | **60** |

위험: 1시간은 낙관적일 수 있다. 밀리면 **C의 왕관(상자 3개 + 머리 높이 표)과 `night` 스킨을 먼저 뺀다** (규칙·테스트는 `gold`만으로 성립). B4/B7은 시간이 남아도 이 문서 범위 밖.

## 8. Systems Index

`docs/design/gdd/systems-index.md` 없음 — 의존 계층 확인 생략. 이 시스템은 추적 기준 아래: quick spec으로 충분. GDD 갱신 필요 없음 (GDD 자체가 없음).

## Decisions taken without asking

1. **일일 목표는 1개, "오늘 누적 60칸"** (target). 연속일수·여러 목표는 `03-economy-plan.md`에 있으나 시간 때문에 제외.
2. **목표 칸 수는 "판의 최대 z 합"**, 보너스·뒤로 걷기 제외 → B2를 고치지 않고도 악용 불가.
3. **날짜는 로컬 `YYYY-MM-DD`**, 자정 넘긴 판은 죽은 시점 날짜, 시계가 과거로 가도 "다르면 새 날".
4. **스킨 3종만**: `gold`(최고 ≥30), `night`(누적 ≥300칸), `crown`(목표 3일). 5캐릭터 전체에 적용되는 tint/모자.
5. **왕관은 플레이어 자식이 아닌 별도 메쉬** — `Box3.setFromObject(this.player)`가 자식을 포함하기 때문 (`game.js:650,729`). 히트박스 불변은 Playwright로 검증.
6. **최고 기록은 기존 `tinydash_highscore` 유지**, 새 진행은 `tinydash_progress` 1개 키 (+ `tinydash_skin`, `tinydash_muted`).
7. **B3는 "점수>0이면 T/배지 무시"**로 해결 (기록 저장 후 리셋보다 단순하고 실수 방지).
8. **B1·B3·B8·B9와 신규 B10(localStorage try/catch 없음)을 수정, B5·B6은 모바일 작업에 포함. B2·B4·B7 보류.** B7은 규칙 미충족 상태로 남음 — 오너 승인 필요한 vendor 파일(603,445 B).
9. **모바일 하단은 세로로 쌓기**(D-pad 아래, 독 위)로 겹침 제거; 가로 모드는 제외.
10. **`logic.js`는 `globalThis.TinyDashLogic`로 노출** (`package.json`이 `"type":"module"`이라 `module.exports` 불가; 브라우저는 일반 `<script>`). Vitest는 파일을 `import`한 뒤 전역에서 읽는다.
11. **튜닝값은 `tuning.js`(JS 상수)에 둠** — 템플릿의 `assets/data/*.json` 대신. 정적 호스팅·빌드 없음 구조에 맞춤.
12. **탭 = 전진, 300ms 이내·30px 이하**; 정확히 30px는 탭(스와이프는 초과만, 기존 규칙 유지).
13. **파티클은 고정 풀 48개**, 흔들림은 `prefers-reduced-motion`이면 0. 소리는 `playChime` 1개만 추가.
14. **모든 새 수치는 target (not measured)** — 사람 데이터 없음, 봇 최고 8점뿐.
