# YouTube Playables 준비 요약

## 1. 브랜치
- `feat/youtube-playables` (origin/main `e599ddb` 위). 코드 커밋 `1721ae6`, 이 요약·신호 파일은 그 다음 커밋.
- 이 환경 지침의 기본 브랜치는 `feat/web-star-net`이었지만, 지시서가 명시한 `feat/youtube-playables`를 따랐다.

## 2. 번들
- ZIP: `playables-bundles/tiny-dash.zip`, `playables-bundles/lantern-pass.zip` (루트에 `index.html`, 두 개 합계 3.3 MiB라 커밋함)
- 푼 폴더: `playables/out/<game>/` (git 제외)
- 다시 만들기: `npm run build:playables` (빌드 → 검사 → ZIP, 같은 입력이면 ZIP 바이트도 같음)

## 3. 크기 (측정: 빌드 스크립트 `playables/out/report.json`, 첫 로딩은 Playwright 중 로컬 서버가 응답한 바이트를 gameReady 시각까지 합산)
| | Tiny Dash | Lantern Pass |
|---|---|---|
| ZIP | 0.20 MiB (205,456 B) | 3.11 MiB (3,256,674 B) |
| 푼 원본 합계 | 0.70 MiB (731,704 B) | 15.55 MiB (16,302,247 B) |
| 파일 수 | 17 | 77 |
| 파일별 gzip 합계 | 0.19 MiB | 3.10 MiB |
| 첫 로딩 원본 | 0.70 MiB 이하(모든 파일을 시작 때 받음, 별도 측정 안 함) | 15.20 MiB (15,940,538 B, 74개) |
| 첫 로딩 gzip 전송 | Test Suite 표시 194.73 KiB | 3.05 MiB (3,198,134 B), Test Suite 표시 3.05 MiB |
- 512 KiB 초과 파일: Tiny Dash `vendor/three.min.js`(603,445 B). Lantern Pass `assets/tarantula-base.glb` 1,744,636, `bat-65af1a.glb` 1,674,648, `skeleton-warrior-8d22eb.glb` 1,460,280, `dungeon-rat-cbb03c.glb` 1,363,272, `leopard-slug-base.glb` 1,238,600, `village-guard-5f0f6f.glb` 958,492, `orc-brute-08c6ca.glb` 614,316, `vendor/three.module.js` 1,272,972
- 파일 수·총량·파일당 30 MiB 기준은 모두 충족

## 4. 게임별 SDK 연결
- 공통(`playables/src/yt-core.js`): SDK 태그가 `<head>` 첫 스크립트. `firstFrameReady`는 DOMContentLoaded 후 두 프레임 뒤 한 번, `gameReady`는 한 번만(그 전에 firstFrameReady 보장). 소리는 `isAudioEnabled`/`onAudioEnabledChange`, `onPause` 동안 캡처 단계에서 키·터치·마우스 입력 차단.
- Tiny Dash: 로딩 오버레이(`#yt-load`)를 넣어 firstFrameReady를 그 화면에서 호출. `loadData` 완료 → 메모리 저장소에 복원 → 게임 생성 → 오버레이 제거 → 두 프레임 뒤 `gameReady`. `localStorage` 대신 메모리 저장소(`window.ytStore`), 값이 바뀌면 같은 틱에서 묶어 `saveData`, `onPause`에서 즉시 저장. 소리는 `sound.isMuted`를 YouTube 상태로 고정(setter 무시), `#mute-btn` 숨김, M 키 차단. 루프는 `onPause`에서 멈추고 `onResume`에서 시간 기준을 초기화해 재시작. `visibilitychange` 줄 제거.
- Lantern Pass: `loadData` 한 번 호출(저장할 진행도가 없어 `saveData`는 안 부름). 첫 프레임 후 `gameReady`. `#bm` 숨김, 첫 터치 소리 켜기는 YouTube가 켜 있을 때만, 음소거 중에는 AudioContext를 만들지 않음. 루프는 `onPause`에서 멈추고 `onResume`에서 재시작(기존 `#bp` 일시정지와 별개 변수). 크레딧 `<a>` 두 개를 `<span>`으로 교체.

## 5. 테스트
- 기존 단위 `npm test`: 59/60 통과. 실패 1개는 `guards.test.js`의 "localStorage 직접 호출 없음"으로 `public/beat-conveyor`, `merge-defense`, `starroad-survivor`의 phaser 번들이 걸린 것. 내 변경을 stash한 origin/main에서도 같은 1개가 실패함(기존 문제).
- 기존 스모크 `npm run test:smoke`: 39/39 통과
- 새 `npm run test:playables`: 10/10 통과. 내용: SDK 첫 스크립트·금지어·링크 없음(2), Page Visibility/Storage 미사용, 크레딧 유지, 호출 순서·1회씩, 로딩 완료 전 저장 없음, 복원, 깨진 데이터·로드 실패 시 기본값과 저장 없음, 소리(음소거 시작·키·터치로 못 켬·중간 변경), 일시정지 중 루프·입력·소리 정지와 재개, Lantern Pass 전체 흐름
- CSP(위 지시서 문자열을 응답 헤더로 부착): 두 게임 모두 위반 0건(`securitypolicyviolation` 기록), 콘솔 오류 0
- 외부 요청: 두 게임 모두 SDK 주소 1개뿐(Playwright `request` 기록). `localStorage`·`sessionStorage` 길이 0

## 6. Playables Test Suite (실제 페이지, SDK 1.20261207.0100)
- 방법: `node playables/test-suite.mjs <game>`. developers.google.com의 Test Suite 페이지를 열고 Game URL에 로컬 서버(CSP 헤더 부착) 주소를 넣음. 로그인 불필요. 증거는 `playables/reports/test-suite-*.png/json`.
- Tiny Dash: MUST 5/5 통과 (SDK 선행, 초기 번들 194.73 KiB, firstFrameReady→gameReady, gameReady 호출, 저장 44 B). SHOULD: gameReady 1.03초 통과, sendScore는 호출 안 함(미충족, 필수 아님).
- Lantern Pass: MUST 5/6 표시. 통과 5개: SDK 선행, 초기 번들 3.05 MiB, firstFrameReady 순서, gameReady, JS 힙 92.89 MiB. "Cloud save data < 3 MiB"는 저장 호출이 없어 판정되지 않은 채 회색으로 남음(매번 처음부터 하는 게임은 저장 요구 제외로 이해했으나 Test Suite 화면상 미통과 표시). SHOULD: gameReady 1.74초 통과, sendScore 미호출.
- Test Suite의 일시정지/재개·소리 버튼 눌렀을 때 SDK 이벤트(pause, mute, resume)가 게임에 전달되는 것까지 확인. 일시정지 중 게임 정지는 모의 SDK 테스트로 검증했고 Test Suite 화면에서 사람이 직접 보지는 않음.
- 이 점검은 위 SwiftShader(소프트웨어 렌더) 환경이라 프레임 속도는 실제 기기를 대표하지 않음.

## 7. 크레딧 확인 (Lantern Pass ZIP을 풀어서 확인)
- `index.html:64` "3D models: Polyfork (CC BY 4.0) · credits" 문구 유지(링크만 제거)
- `CREDITS.md:3` "3D models by Polyfork (https://polyfork.dev), used under CC BY 4.0." 유지, 모델별 CC BY 4.0 줄 58개(`grep -c`로 확인) 그대로 (CC BY 4.0 포함 줄은 총 59)
- `game.js:1` 주석에 Polyfork 언급 유지

## 8. 웹판
- `git diff origin/main -- public/` 비어 있음(`public/`은 한 줄도 안 바뀜). 번들은 모두 빌드 시 복사본을 고쳐 만듦.

## 9. 스스로 정한 것
- Tiny Dash는 로딩 화면이 없어 번들에만 짧은 로딩 오버레이를 추가하고 그 시점에 firstFrameReady 호출(원래 화면에는 로딩 상태가 없어 "로딩 중 gameReady 금지" 규칙을 안전하게 지키려고).
- `loadData`가 실패하면 기존 저장을 덮어쓰지 않으려고 그 세션에서는 `saveData`를 부르지 않음.
- 로딩 완료 직후 게임이 시작 상태를 한 번 저장함(테마 키 등, 44 B). `loadData` 이후라 규칙 위반은 아님.
- Lantern Pass 크레딧은 요구대로 글자는 남기고 링크만 뺐다. 그래서 게임 안에서 `CREDITS.md`를 눌러 열 방법은 없고 번들 안 파일로만 존재함.
- ZIP은 Node 내장 zlib으로 직접 만들었고 새 의존성은 없음.

## 10. 막힌 점
- 없음. 다만 이 환경은 실제 모바일·GPU가 아니라 성능 수치는 참고용.

## 11. 대표님 확인·승인 필요
- Lantern Pass 첫 로딩이 압축 전 기준 15.20 MiB로 "15 MiB 미만 권장"을 약간 넘고, 전송(gzip) 기준 3.05 MiB는 충족. 이 기준을 어느 쪽으로 볼지, 모델 압축·축소를 할지 결정 필요(이번에는 모델을 건드리지 않음).
- Lantern Pass의 "Cloud save" 항목이 Test Suite에서 회색인 점을 인정할지, 의미 없는 저장 1회를 넣을지 결정 필요.
- Lantern Pass 크레딧에서 외부 링크가 없어진 점이 CC BY 4.0 표기로 충분한지 확인 필요(화면에는 이름과 라이선스, 번들에는 전체 `CREDITS.md`).
- 기존 `guards.test.js` 실패 1건(다른 게임의 phaser 번들)은 이번 범위 밖이라 그대로 둠.
- main 머지, 배포, 개발자 포털 업로드·제출은 하지 않았다. 모두 대표님 승인 후.
