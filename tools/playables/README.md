# YouTube 게임 룸(Playables) 빌드

허브용 `public/<game>/`은 그대로 두고, Playables 제출용 사본을 `dist/playables/<game>/`에 만든다.

```bash
node tools/playables-pack.mjs pack all            # tiny-dash, lantern-pass
node tools/playables-pack.mjs pack tiny-dash --dry-run --json
node tools/playables-pack.mjs check dist/playables/lantern-pass
```

사본에 들어가는 것
- `index.html` 맨 앞에 SDK 태그(`https://www.youtube.com/game_api/v1`)와 `yt-shim.js`.
- `yt-shim.js`: `firstFrameReady`/`gameReady`, `localStorage` → `loadData`/`saveData`, `onPause`/`onResume`(rAF 보류 + 입력 차단 + 오디오 정지), `isAudioEnabled`/`onAudioEnabledChange`(오디오 정지).
- 게임별 패치: Page Visibility API 제거, 게임 안 음소거 버튼 숨김, 외부 링크 제거. 패치 대상 문자열이 정확히 1번 나오지 않으면 실패한다.
- SDK가 없거나 Playables 밖에서는 shim이 아무 것도 하지 않는다(로컬 실행 그대로).

`check`는 파일 이름·개수·크기, 절대 경로, 외부 링크, SDK 태그 위치, Page Visibility API를 검사한다. 크기 한도는 파일 30MiB(권장 512KiB), 초기 번들 30MiB(권장 15MiB), 전체 250MiB.

제출(개발자 포털 온보딩, 메타데이터, 썸네일)은 소유자가 직접 한다.
