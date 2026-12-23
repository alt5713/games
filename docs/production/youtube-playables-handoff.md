# YouTube Playables 인수인계서

다른 에이전트나 사람이 이어서 작업할 수 있게 쓴 문서. 저장소 규칙은 `AGENTS.md`가 우선이다.

## 한 줄 요약
Tiny Dash와 Lantern Pass의 Playables 번들(ZIP)과 점검 도구는 끝났다. 제출은 Playables 쪽 승인 대기 중이라 아직 못 했다.

## 현재 상태 (2026-12-23 기준)
- 브랜치: `feat/youtube-playables` (origin/main `e599ddb` 위). main에는 머지하지 않았다. PR도 없다.
- 신청 단계: 공개 Playables Interest Form(대기 신청)에 Tiny Dash와 Lantern Pass로 응답을 제출했다. 응답 내용: 독립 개발자, 게임 두 개(웹판 공개 주소), 출시 예정 5개, 월간 사용자 1~100명. 연락은 신청자 이메일로 온다.
- 포털: `https://www.youtube.com/playables_portal`에 신청 계정으로 들어가면 "Unauthorized. Your channel is not authorized"가 나온다. 승인(초대) 전이라 정상이다. 초대 전에는 업로드할 수 없다.
- 이 상태를 바꾸는 것은 Playables 팀의 연락뿐이다. 에이전트가 할 수 있는 일은 없다. 포털 로그인과 IARC 설문, 최종 제출은 소유자(제환)가 자기 계정으로 직접 한다.

## 만들어 둔 것
| 경로 | 내용 |
|---|---|
| `playables/build.mjs` | `public/<game>/`을 복사해 번들용으로 고치고, 검사한 뒤 ZIP까지 만든다 (`npm run build:playables`, `--dry-run`, `--json`) |
| `playables/src/yt-core.js` | SDK 호출 모음: firstFrameReady/gameReady 순서, loadData/saveData, 소리, 일시정지 중 입력 차단 |
| `playables/src/yt-bridge-tiny-dash.js` | 메모리 저장소(localStorage 대체), 루프 정지·재개, 소리 고정, 로딩 후 게임 생성 |
| `playables/src/yt-bridge-lantern-pass.js` | loadData 한 번 호출 |
| `playables-bundles/*.zip` | 업로드용 ZIP (커밋됨, 같은 입력이면 같은 바이트) |
| `playables/test-suite.mjs` | 공개 Test Suite 페이지에 로컬 번들을 넣어 결과 저장 (외부 네트워크 필요) |
| `playables/thumbnails.mjs`, `playables/thumbnails/` | 비율별 썸네일 |
| `playables/reports/` | Test Suite 캡처·결과, Lantern Pass 첫 로딩 크기 |
| `tests/playables/`, `playwright.playables.config.js` | 모의 SDK + YouTube CSP 테스트 (`npm run test:playables`, 10개) |
| `signals/youtube-playables.summary.md` | 작업 결과 전체 요약(측정값, 결정 사항) |
| `docs/production/youtube-playables-submission.md` | 포털에 넣을 제목·설명·썸네일·절차 |

## 핵심 설계
- 웹판(`public/`)은 한 줄도 바꾸지 않았다. 번들 전용 변경은 `build.mjs`의 `patch()`가 복사본에만 적용한다. 대상 문자열이 정확히 한 번 없으면 빌드가 실패하니, 웹판 코드를 고치면 `build.mjs`의 패치 문자열도 맞춰야 한다.
- Tiny Dash 번들: `localStorage` 대신 `window.ytStore`(메모리) → `saveData`. `js/main.js`는 빼고 `yt-bridge.js`가 게임을 만든다. `visibilitychange` 줄 제거, `#mute-btn` 숨김, M 키 차단, 로딩 오버레이 `#yt-load` 추가.
- Lantern Pass 번들: 저장 없음. `#bm` 숨김, 루프에 `YTB.paused` 검사, 크레딧 링크는 `<span>`으로 교체(문구 유지).
- 광고·결제는 계속 꺼져 있고 SDK 광고 API는 부르지 않는다.

## 측정값
- Tiny Dash: 17파일, 0.70 MiB, ZIP 0.20 MiB, Test Suite 초기 번들 194.73 KiB, 필수 5/5.
- Lantern Pass: 77파일, 15.55 MiB, ZIP 3.11 MiB, 첫 로딩 압축 전 15.20 MiB / 전송 3.05 MiB. 필수 5/6 표시(저장 호출이 없어 "Cloud save" 항목이 미판정).
- 측정은 모두 SwiftShader(소프트웨어 렌더) 환경이라 실제 기기 성능이 아니다.

## 열려 있는 결정 (소유자 몫)
1. Lantern Pass 첫 로딩이 압축 전 기준 15 MiB 권장을 조금 넘는다. 소유자는 이대로 진행하기로 했다(모델 축소 안 함).
2. Test Suite에서 Lantern Pass의 "Cloud save" 항목이 회색인 점을 받아들일지.
3. Lantern Pass 크레딧에서 외부 링크를 뺀 것이 CC BY 4.0 표기로 충분한지, 설명란에 크레딧을 넣을지.
4. 포털 썸네일의 정확한 비율·크기와 장르(제출 자료의 값은 추정).

## 승인 후 해야 할 일 (초대가 오면)
1. `npm install && npm run build:playables`로 ZIP을 다시 만들고 `npm run test:playables`가 통과하는지 확인한다.
2. 새 SDK나 요구사항이 바뀌었는지 문서를 확인한다: developers.google.com/youtube/gaming/playables 아래 certification(연동·안정성·개인정보·디자인 요구사항), reference/sdk, reference/test_suite_guide.
3. `node playables/test-suite.mjs <game>`을 다시 돌려 필수 항목을 확인한다.
4. 소유자가 포털에서 ZIP 업로드 → 메타데이터(제출 자료 문서) → 미리보기로 4개 플랫폼 확인 → IARC → 제출.
5. 디자인 요구사항: 모든 화면 비율(9:32 ~ 32:9)에서 플레이 가능해야 한다. 이번에는 이 범위를 따로 자동 검증하지 않았다. 제출 전에 극단 비율에서 확인하는 것이 좋다.

## 금지·주의 (AGENTS.md와 지시서에서)
- main 푸시, PR 열기·머지, 배포, `firebase.json`·`.firebaserc`·`.github/workflows/` 수정은 소유자가 말로 요청할 때만.
- Playables 포털 업로드·제출은 소유자만. 비밀값은 저장소에 넣지 않는다.
- 게임 화면과 번들 파일에 `공식`, `official`, `crossy`, `길건너`, `grok`, `그록`, `collab`을 쓰지 않는다.
- 기존 `npm test`에서 `guards.test.js` 1건이 실패한다(다른 게임 phaser 번들이 localStorage 직접 호출 검사에 걸림). origin/main에서도 동일해 이번 작업과 무관하다.

## 자주 쓰는 명령
```bash
npm install
npm run build:playables
npm run test:playables
npm run test:smoke
node playables/test-suite.mjs tiny-dash
node playables/thumbnails.mjs
```
