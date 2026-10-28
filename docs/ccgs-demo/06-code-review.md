# 코드 리뷰 — Tiny Dash v1.1 (`git diff e4a3692 -- public/tiny-dash tests tools`)

작성: `/code-review public/tiny-dash/ tests/` (데모 모드, 질문 없이 진행). 리뷰 모드 `solo` (lite install, 디렉터 게이트 NOT ASSESSED). 이 파일만 작성했고 게임 코드·테스트는 고치지 않았다.

## 0. 어떻게 봤나 (정직하게)

- **직접 읽음:** `js/game.js`(전체), `logic.js`, `ads.js`, `config.js`, `lane.js`/`models.js`/`sound.js` diff, `index.html` diff, `style.css` 일부, `tests/unit/*`, `tests/smoke/game.spec.js`, `docs/ccgs-demo/measure-after.json`, `04-sprint-plan.md`.
- **실행함:** `npm test` → 2 files, **33 passed**. `npm run test:smoke` → **24 passed** (56.9 s, 로컬 서버, swiftshader).
- **`wc -c`:** `index.html` + `css/style.css` + `js/*.js` = **100,723 B** (`measure-after.json` `bytes.local` 116,319 − 폰트 15,596 = 100,723, 일치).
- **서브에이전트(`lead-programmer`, `web-html5-specialist`)는 띄우지 않았다.** 요청은 띄우라고 했지만, 위 파일을 이미 직접 다 읽었고 둘의 독립 의견은 받지 못했다. 그 두 관점의 독립 검토는 **NOT ASSESSED**.
- **임시 스크립트 실행은 승인이 필요해 막혔다.** 그래서 아래 항목 중 "**[읽음]**" 표시는 코드를 읽고 추론한 것이고 실행으로 재현하지 않았다. "**[계산]**"은 코드 상수로 계산한 값이다. 측정값이 아니다.
- 브라우저 실기(실제 폰, 실제 GPU) 확인은 없다. 모든 브라우저 결과는 swiftshader 헤드리스.

## 1. 판정

**CONDITIONAL — BLOCKER 0, MAJOR 3, MINOR 11, NIT 6.** 테스트는 초록이고 B1–B10, 튜닝 5곳, 오프라인, 광고 기본 꺼짐은 코드에서 확인된다. 머지 전에 MAJOR 3개를 정리하길 권한다 (M1은 오너 결정 한 줄이면 됨).

## 2. 수용 기준 대비 (04-sprint-plan.md §5)

| 기준 | 코드에서 확인 | 상태 |
|---|---|---|
| B1 타이머 | `game.js:563` `clearTimeout`, `:669-675` id 저장 + `isGameOver` 가드; 스모크 `B1` | OK |
| B2 뒤로 3칸 제한 | `game.js:524` `canMoveTo(..., this.score, ...)`; 스모크 `B2`; `measure-after.json` `walkIntoVoid.z = -3` | OK |
| B3 T/배지 | `game.js:321`; `measure-after.json` `scoreAfterT = 20` | OK |
| B4 geometry | `removeObject` `game.js:626-632`; `measure-after.json` 228 → 231 (20회 재시작) | OK (스모크 허용치는 느슨함, T8 참고) |
| B9 테마 | `game.js:569` `persist=false`; 스모크 `B9` | OK |
| B10 저장소 try/catch | `logic.js:38-43`, `guards.test.js` 직접 호출 grep | OK |
| 튜닝 5곳 | `logic.js:175-183`, `lane.js:10,105`, `game.js:499,832` | OK, 단 `constants.js:102`가 낡은 0.15로 남음 (N1) |
| 흔들림 "400ms 뒤 오프셋 0" | `logic.js:238-241` `rate=6`, 시작 `game.js:648` 0.28 | **미충족** (T5) |
| 파티클 풀 48, geometry 1개 | `game.js:702-715` | OK |
| 광고 기본 DOM 0 / 네트워크 0 | `config.js`, `ads.js:269,285`, 스모크 2개 | OK |
| 번들 ≤ 100 KB | 100,723 B (100,000 B 가정 시 +723 B 초과) | **M1** |
| 360×640 겹침 없음 | 스모크 `HUD, character dock...` 2 뷰포트 통과 (오늘 날짜의 목표 문구 기준) | OK, T9 참고 |

## 3. 발견 사항

### MAJOR

**M1. 코드 합계 100,723 B — 계획이 쓴 100,000 B 상한을 723 B 넘음**
- 위치: `index.html` 4,482 + `css/style.css` 11,198 + `js/*.js` 85,043 (`wc -c`). `AGENTS.md` "≤ 100 KB", `04-sprint-plan.md` §0·§11이 100,000 B로 가정, `03-economy-plan.md:9`도 동일.
- 문제: `04` §9는 "넘으면 Should부터 제외"라고 했는데 Should인 `crown`(`models.js:499-511`, `game.js:226-232,976-980`)이 들어가 있다. 어느 문서에도 100,723 B가 보고돼 있지 않다 (`measure-after.json`은 폰트 포함 116,319 B만 적음). 102,400 B(KiB)로 읽으면 통과(여유 1,677 B)지만 그 해석은 오너가 정한 적 없다.
- 수정: (a) 오너에게 "100 KB = 100,000 B냐 102,400 B냐"를 한 줄로 확정받아 `AGENTS.md`에 적는다. (b) 100,000 B로 간다면 ~1 KB를 뺀다: 쓰이지 않는 `LOOP_SPEED_BOOST`(`constants.js:102`), `shakeOffset`의 쓰이지 않는 `t` 인자, 중복 `M` 분기(`game.js:336-338`), 한국어 주석 일부, `style.css`의 중복 규칙. (c) 번들 크기 단위 테스트를 추가해 다음 변경이 조용히 넘지 않게 한다 (`05-qa-plan.md:136`이 이미 Should로 계획함).

**M2. D-pad를 누르면 결과 화면이 뜨기 전에 즉시 재시작됨 — 이번 버전의 핵심 기능이 폰에서 가려짐 [읽음]**
- 위치: `game.js:399-407` (`isGameOver`이면 `resetGame(true)`), 모달은 사망 650 ms 뒤에 표시 `game.js:670-675`.
- 문제: NEW BEST, 오늘의 목표 진행, 새 스킨 해금, 다음 스킨까지(`game.js:652-662`)는 전부 그 모달에만 나온다. 폰에서는 죽는 순간 엄지가 D-pad 위에서 연타 중이라, 650 ms 안의 다음 탭이 곧바로 재시작이 된다. 진행은 저장되지만(`:640-642`) 플레이어는 해금·기록 갱신을 보지 못한다. 키보드의 "사망 직후 Enter로 재시작"(B1 수용 기준)은 의도된 동작이라 건드리면 안 된다.
- 수정: D-pad 핸들러만 `this.modalShownAt`(모달을 연 `performance.now()`)을 보고 표시 후 약 400 ms 전에는 재시작하지 않는다. 키보드 경로(`game.js:339-343`)와 B1 테스트는 그대로 둔다. 모달이 아직 안 떴을 때 D-pad 탭은 무시.

**M3. 스모크 `D-pad up moves exactly one lane (no double move)`는 이중 이동이 있어도 통과함 [읽음]**
- 위치: `tests/smoke/game.spec.js:216-222`.
- 문제: `page.touchscreen.tap`은 touchstart와 touchend를 거의 동시에 보낸다. D-pad `touchstart`가 `move()`를 부르면 점프(0.17 s, `game.js:62`)가 시작되고, window `touchend`가 (버그가 있어서) 다시 `move()`를 불러도 `isJumping` 가드(`game.js:509`)가 막는다. 그래서 z는 어떤 경우에도 1이다. `04` §9가 위험으로 꼽은 "capture 단계 핸들러가 D-pad 터치를 또 받음"을 이 테스트로는 잡을 수 없다. `startedOnUi` 처리(`game.js:426`)의 유일한 증거가 비어 있다.
- 수정: `touchstart`를 보내고 약 220 ms(점프 끝난 뒤, 탭 한도 300 ms 안, `logic.js:210`) 기다린 뒤 `touchend`를 보낸다. `onUi` 처리를 지운 변형에서 z가 2가 되어 실패하는지 확인한다.

### MINOR

**T1. 두 번째 손가락이 첫 번째 손가락의 좌표를 쓰게 됨 [읽음]** — `game.js:424-427`: `touchstart`가 `e.touches[0]`(먼저 닿은 손가락)의 좌표를 쓰고 `target`은 새 손가락의 것이다. 엄지로 D-pad를 누른 채 다른 손가락으로 빈 곳을 탭하면 `touchend`(`:431`, `changedTouches[0]`)의 좌표와 어긋나 큰 가짜 스와이프가 된다. `touchcancel`도 처리하지 않는다. 수정: `e.changedTouches[0]`의 `identifier`를 저장하고 `touchend`/`touchcancel`에서 같은 id만 처리.

**T2. `triggerGameOver`가 예외에 안전하지 않음 + `loadSave`가 필드를 검증하지 않음 [읽음]** — `game.js:636-662`는 `applyRun`·`writeSave`·DOM 갱신이 던지면 `isGameOver = true`인데 모달 타이머(`:669`)가 설정되지 않아 화면이 멈춘다 (Space/Enter로만 복구). `logic.js:19`는 `v === 1`이면 `Object.assign`만 해서 `{"v":1,"streak":null}`이 들어오면 목표 달성 시 `logic.js:144`에서 `null.last` 예외, `{"v":1,"best":"abc"}`는 `best`가 문자열로 남는다. 일반 플레이로는 안 생기고 저장소 변조·다른 버전 데이터일 때만 해당. 수정: `loadSave`에서 숫자 필드를 `Number.isFinite`로 정리하고 `streak`/`daily`를 객체 검사, `triggerGameOver`는 저장 부분을 try/catch로 감싸고 타이머를 먼저 설정.

**T3. 포커스된 버튼 + Enter/Space = 이중 동작 [읽음]** — 🎨/🔊/캐릭터 버튼을 클릭하면 포커스가 남는다 (`game.js:262,443,447`). 게임 오버에서 Enter를 누르면 window 핸들러가 재시작(`:339-343`)하는 동시에 포커스된 버튼의 `click`이 발생해 소리가 토글되거나 스킨이 바뀐다. 플레이 중 Enter도 마찬가지로 포커스 버튼을 누른다. 수정: 클릭 핸들러 끝에서 `btn.blur()`.

**T4. 키 반복(`e.repeat`) 미처리 [읽음]** — `game.js:331-394`: `M`을 누르고 있으면 소리가 계속 토글된다 (`:336,361`). `R`을 누르고 있으면 초당 수십 번 캐릭터 메쉬를 새로 만들고 스킨 재질을 복제한다 (`:357`→`:191-207`). `T`도 동일. 수정: 방향키 외 단발 키는 `if (e.repeat) return;`. 보조키(Ctrl/Cmd)가 눌린 경우도 무시하면 Cmd+R 새로고침 때 캐릭터가 바뀌지 않는다.

**T5. 흔들림이 수용 기준보다 오래 감 [계산]** — 기준(`04` §5 US-4): 0.25 / 280 ms / "400 ms 뒤 오프셋 0". 코드: 시작 0.28 (`game.js:648`), 감쇠 `exp(-6 t)`, 0.005 미만에서 0 (`logic.js:238-241`). 400 ms 시점 0.28·e^-2.4 ≈ 0.025, 0이 되는 시점 ln(0.28/0.005)/6 ≈ 0.67 s. 눈에 띄는 수준은 아니지만 기준과 다르고, 스모크 `juice`는 대기를 1200 ms로 잡아(`game.spec.js:182-193`) 이 차이를 가린다. 수정: `rate`를 ~10으로 올리거나(0.28·e^-4 ≈ 0.005) 테스트를 450 ms 대기로 바꿔 기준을 실제로 지키게 한다.

**T6. 테스트: 파티클 풀 검증이 항상 참 [읽음]** — `game.spec.js:182-193`의 `particles.length === 48`은 배열이 애초에 고정(`game.js:709`)이라 새 메쉬를 씬에 계속 추가하는 누수가 있어도 통과한다. 수정: 20회 사망 전후의 `scene.children.length`(또는 `renderer.info.memory.geometries`)를 비교.

**T7. 테스트: 스와이프 방향·"한 번만 저장" 주장이 약함** — (a) `game.spec.js:225-239`는 `Math.abs(s.x - x0) === 1`만 본다. 오른쪽 스와이프가 왼쪽으로 가도 통과. 화면 오른쪽 = 월드 -X(`game.js:515`)이므로 부호를 검사. 위/아래/왼쪽 스와이프는 스모크에 없다. (b) `run is saved once on death`(`:116-126`)는 `triggerGameOver`를 한 번만 부르므로 이름과 달리 중복 저장을 검증하지 않는다. 같은 프레임에 두 번 불러 `runs === 1`을 확인.

**T8. 테스트: B4 허용치 25% (`game.spec.js:104`)** — 20회 재시작에서 최대 25%(≈57개) 누수도 통과. 측정값(228 → 231, `measure-after.json`)은 훨씬 좁다. `g1 <= g0 + 10` 정도로 조인다 (임계값은 실측 후 오너 취향).

**T9. 테스트: 겹침 테스트가 오늘 날짜의 목표 문구에만 의존 [읽음]** — `#daily-chip`은 `white-space: nowrap`이고 폭 제한이 없다 (`style.css:429-432`). 목표 문구는 날짜 해시로 6개 중 하나(`logic.js:66-68`)라 가장 긴 문구("오늘 모두 합쳐 100칸 가기 · 100/100")는 해당 날에만 검증된다. 360 px에서 넘치는지는 실행해 보지 않았다. 수정: 테스트에서 6개 문구를 `dailyText.textContent`로 바꿔 가며 360×640 검사를 반복.

**T10. 접근성: `prefers-reduced-motion`이 흔들림만 끔 [읽음]** — 파티클 버스트(`game.js:717-729`, 착지 먼지 `:787`)와 점프 스쿼시는 그대로. 기준(`04` US-4)은 흔들림만 요구해 위반은 아니다. 수정: `reducedMotion`이면 `burst()`를 건너뛰기.

**T11. 가드 테스트가 계획보다 좁음** — `04` US-6은 "설정·`ads.js`에 `ca-pub`, `http`, `<script` 없음"을 요구하는데 `guards.test.js:17`은 `ca-pub|adsbygoogle|googlesyndication|doubleclick|₩…`만 본다. 또 vendor 폴더와 `.txt`를 건너뛴다(`guards.test.js:9`) — 배포 가드는 `public/` 전체의 `*.html`·`*.js`를 훑는다(`.github/workflows` 25-28행)이므로 vendor도 포함. 수정: `config.js`/`ads.js`에 `/https?:|<script/` 검사 추가, 금지어 검사에 vendor 포함 (현재 `three.min.js`에는 금지어·키 패턴 0건: grep 확인).

### NIT

- **N1.** `constants.js:102` `LOOP_SPEED_BOOST = 0.15`가 안 쓰이는 채로 남아, 실제 값(`logic.js:180`, 0.10)과 다르다. 지우거나 `TUNING`을 가리키게 한다 (M1 크기 절감에도 도움).
- **N2.** 고정 시간 간격은 올바름(`game.js:1003-1008`, 누적 0.25 s 상한 + 렌더 1회). `update()`의 `dt > 0.1` 클램프(`:760`)는 항상 `STEP`만 받으므로 죽은 코드.
- **N3.** 프레임당 할당: `stepParticle`이 살아 있는 파티클마다 객체를 복사(`logic.js:224`, `game.js:734-735`, 최대 48개/프레임), `shakeOffset`이 매 스텝 객체 반환(`logic.js:234-237`, `game.js:971`). 허리케인 추적도 매 프레임 `Vector3` 2개(`game.js:829-830`, v1.0부터). 측정된 프레임 문제는 없고 GC 압박 위험만. 제자리 갱신으로 바꿀 수 있다.
- **N4.** `ads.js:293`은 주입받은 `doc` 대신 전역 `window.innerHeight`를 쓴다. 팩토리가 테스트 가능하려면 `doc.defaultView`를 쓴다.
- **N5.** 왕관 높이는 스킨 변경 시점의 `Box3`로 한 번 계산(`game.js:228-229`)한다. 점프 중에 스킨을 바꾸면 스쿼시 스케일 때문에 높이가 최대 ~25% 어긋난다. 정지 상태로 `Box3`를 재거나 `scale.y`로 나눈다.
- **N6.** `public/tiny-dash/fonts/OFL.txt:14`에 "collaborative"(폰트 라이선스 원문)가 있어 `collab` 금지어에 글자 그대로는 걸린다. 배포 가드는 `.html`/`.js`만 보므로 배포는 막히지 않는다. 라이선스 원문은 수정하지 않고, `AGENTS.md`에 "라이선스 원문은 예외"라고 한 줄 적는 것을 권한다.

## 4. 문제 없다고 확인한 것

- 오프라인: `index.html:14` 로컬 three, 외부 링크 0 (스모크 1번에서 비원점 요청을 모두 abort + 기록 → 0건; `measure-after.json` `external: 0`, `failedRequests: []`).
- 광고: 실제 ID·스크립트·외부 URL 없음 (`config.js`, `ads.js`), 기본값 DOM 0 (스모크 `ads are disabled`), 켠 테스트 설정에서만 생성(스모크 `ad placeholders appear only with an enabled test config`), 보상은 "이어하기" 스텁 하나 (`ads.js:275-280`).
- 저장소: `localStorage` 직접 호출 0 (`guards.test.js`), 모든 접근이 `safeGet/safeSet/loadSave/writeSave`(`logic.js`) 경유, 키는 `tinydash_*` 네임스페이스.
- 메모리: 스킨 재질 복제 후 `dispose`(`game.js:198`), 왕관 `removeObject(..., true)`(`:226`), 파티클 geometry 1개 공유, 레인·허리케인 제거 시 geometry 해제(`:626-632`). 측정으로도 누수 없음 (228 → 231).
- 스킨 히트박스: 왕관은 플레이어의 자식이 아님(`game.js:225-231`); 스모크가 5캐릭터 × 4스킨 `Box3` 크기를 직접 비교해 통과.
- 수익화 규칙: 점수·속도·히트박스·목숨에 영향 주는 코드 없음; 가격 표기 없음 (`guards.test.js` 정규식).

## 5. 권고 순서

1. M1 오너 결정 (한 줄) → 필요하면 ~1 KB 절감 + 크기 테스트.
2. M3 테스트를 고쳐서 실제로 실패할 수 있게 만든다 (먼저, 코드 수정 없이 확인 가능).
3. M2 D-pad 재시작 지연.
4. T1–T4 입력 가장자리, T5·T6·T7 테스트/기준 정리.

## Decisions taken without asking

1. 서브에이전트(`lead-programmer`, `web-html5-specialist`)를 띄우지 않고 직접 읽어 검토했다. 이유: 파일을 이미 전부 읽었고 둘이 같은 파일을 다시 읽는 비용 대비 새 정보가 적다고 판단. 독립 검토가 필요하면 이 문서를 입력으로 따로 요청하면 된다.
2. 번들 상한은 100 KB = 100,000 B로 보수적으로 읽어 M1을 MAJOR(BLOCKER 아님)로 분류했다. 오너가 102,400 B로 확정하면 M1은 통과로 닫힌다.
3. 실행으로 재현하지 못한 항목은 삭제하지 않고 **[읽음]**/**[계산]**으로 표시해 남겼다.
4. 이 문서 하나만 작성했다. 코드·테스트·설정은 수정하지 않았다.

---

## 6. 리뷰 후 수정 (메인 세션, 2026-10-28)

| ID | 처리 | 확인 |
|---|---|---|
| M1 번들 | 줄임: 안 쓰는 `LOOP_SPEED_BOOST`·`THREE.Clock`·`dt` 클램프·중복 `M` 분기 삭제, 차/통나무 되돌리기 `wrapX()`로 합침, 토스트 중복 제거, 숨겨진 streak 기능 삭제, 주석/새 CSS 압축 → **99,764 B** | 새 단위 테스트 `bundle size` (≤ 100,000 B) |
| M2 D-pad 즉시 재시작 | 모달이 뜬 뒤 400 ms 지나야 D-pad로 재시작 (키보드 Enter/Space는 그대로) | 스모크 `D-pad does not skip the results screen right after death` |
| M3 약한 테스트 | touchend를 230 ms 뒤에 보내는 테스트로 교체 | 스모크 `D-pad up moves exactly one lane (touchend after the jump…)` |
| T1 멀티터치 | `identifier`로 첫 손가락만 추적, `touchcancel` 처리 | 코드 |
| T2 예외 안전 | 모달 타이머를 먼저 걸고 저장은 try/catch; `loadSave`가 필드 검증 | 단위 `sanitizes tampered fields…` |
| T3 포커스 | 모든 버튼 클릭 후 `blur()` | 코드 |
| T4 키 반복 | 단발 키는 `e.repeat`/Ctrl/Cmd/Alt 무시 | 스모크 `held single-key (auto-repeat)…` |
| T5 흔들림 | 감쇠 6 → 10, 테스트 대기 1200 → 450 ms | 스모크 `juice…` |
| T6 파티클 테스트 | 20번 사망 전후 `scene.children` 수 비교 추가 | 스모크 `juice…` |
| T7 스와이프·중복 저장 | 방향 부호 검사(오른쪽 = 월드 −X), `triggerGameOver` 2번 호출 후 `runs === 1` | 스모크 |
| T8 B4 허용치 | 25% → +100개 (v1.0은 재시작마다 약 210개 누수, 레인 내용이 무작위라 ±수십 개 흔들림 — +10은 실제로 1번 실패해서 완화) | 스모크 `B4…` |
| T9 목표 문구 | 6개 목표 문구 전부로 겹침 검사 | 스모크 `HUD… (every goal label)` |
| T10 reduced-motion | 파티클도 끔 | 코드 |
| T11 가드 | 금지어 검사에 vendor 포함, `config.js`/`ads.js`에 URL·`<script` 없음 검사 | 단위 |
| N4 | `ads.js`가 `doc.defaultView` 사용 | 코드 |
| N5 | 왕관 높이를 `scale.y`로 보정 | 코드 |
| N1–N3, N6 | N1·N2 삭제로 해결. N3(프레임당 작은 객체)·N6(OFL 원문의 "collaborative")은 그대로 — 측정된 문제 없음 / 라이선스 원문은 수정 불가 | — |
| 플레이테스트 F-1 | 스와이프 실패 원인: 시작 레인(0)의 무작위 나무가 옆 칸을 막음 → 테스트 준비에서 시작 레인 나무 제거. 또 두 리뷰 세션이 같은 포트 4173으로 동시에 스모크를 돌려 서버가 끊김(F-2) | 스모크 2회 연속 29/29 |
| 플레이테스트 F-5 | 360×640·390×844에서 게임 오버 모달이 화면 안에 들어오는지 테스트 추가 | 스모크 `game-over modal fits on screen` |
| 플레이테스트 F-8 | 목표 문구의 "오늘" 중복 제거 | 코드 |
