# YouTube Playables 번들

`public/<game>/`(웹판)은 건드리지 않고, 복사본을 고쳐 Playables용 번들을 만든다.

```bash
npm run build:playables
```

- 결과 폴더: `playables/out/<game>/`, ZIP: `playables-bundles/<game>.zip` (루트에 `index.html`, 같은 입력이면 같은 바이트)
- 빌드 중 검사: SDK 태그가 첫 스크립트, 파일 이름 문자, 절대 경로, 외부 URL, 클릭 링크, 금지어, 용량·파일 수
- `playables/src/yt-core.js`: SDK 호출(firstFrameReady/gameReady, 저장, 소리, 일시정지)과 일시정지 중 입력 차단
- `playables/src/yt-bridge-*.js`: 게임별 연결. Tiny Dash는 메모리 저장소와 `loadData`/`saveData`, Lantern Pass는 `loadData` 한 번

```bash
npm run test:playables
node playables/test-suite.mjs tiny-dash
node playables/test-suite.mjs lantern-pass --wait=45
```

- `test:playables`: 모의 SDK와 YouTube CSP 헤더로 순서·저장·소리·일시정지·외부 요청 점검
- `test-suite.mjs`: 공개 Test Suite 페이지(developers.google.com)에 로컬 번들을 넣고 결과를 `playables/reports/`에 저장. 외부 네트워크 필요
