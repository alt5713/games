# YouTube Playables 제출 준비 자료

포털 입력 시 복사해서 쓴다. 포털 필드와 썸네일 비율은 포털 화면이 기준이며, 아래 비율은 추정이다.

## 공통 규칙 (YouTube가 공개한 디자인 요구사항 문서 기준)
- 제목·설명·썸네일에 브랜드나 로고를 넣지 않는다. 썸네일은 글자 없는 게임 화면만 쓴다.
- 포털 광고 설정: 시작 전 광고는 끌 수 없고 켜짐. 게임이 SDK 광고 API를 부르지 않으므로 중간·보상형 광고는 나오지 않는다. 우리 쪽 광고·결제는 계속 꺼 둔다.
- 번들: `playables-bundles/tiny-dash.zip`, `playables-bundles/lantern-pass.zip`, 진입점 `index.html`.

## Tiny Dash
- 제목: Tiny Dash
- 장르(추정, 포털에서 확인): 아케이드 / 캐주얼
- 설명(한국어): 귀여운 복셀 동물과 함께 차도, 강, 철길을 뛰어넘어 최고 기록에 도전하는 3D 캐주얼 게임. 방향키나 화면을 밀어서 한 칸씩 이동하고, 너무 오래 머뭇거리면 허리케인이 찾아와요.
- 설명(영어): A casual 3D arcade game. Hop across roads, rivers and rail tracks with cute voxel animals and chase your best score. Don't wait too long, or a hurricane comes for you.
- 썸네일: `playables/thumbnails/tiny-dash-*.png`

## Lantern Pass
- 제목: Lantern Pass
- 장르(추정, 포털에서 확인): 전략 / 타워 디펜스
- 설명(한국어): 저절로 싸우는 로우폴리 타워 디펜스 디오라마. 가만히 두면 자동 지휘로 지켜 주고, 건설 자리를 누르면 직접 포탑을 세워 웨이브를 막을 수 있어요.
- 설명(영어): A low-poly tower defense diorama that plays itself until you step in. Tap a build spot to take command and hold back every wave.
- 크레딧(설명란에 넣을지 대표님 결정): 3D models by Polyfork (https://polyfork.dev), CC BY 4.0. 번들 안 `CREDITS.md`에 모델별 크레딧 58줄이 있고, 게임 화면 아래에도 "3D models: Polyfork (CC BY 4.0)"가 표시된다. 외부 링크는 Playables 규칙 때문에 뺐다.
- 썸네일: `playables/thumbnails/lantern-pass-*.png`

## 썸네일 파일
- 비율: 16x9(1920x1080), 9x16(1080x1920), 1x1(1080x1080), 4x3(1440x1080), 3x4(1080x1440)
- 다시 만들기: `node playables/thumbnails.mjs [tiny-dash|lantern-pass]` (UI 숨김, 모의 SDK, Lantern Pass는 12초 대기)
- 포털이 요구하는 정확한 비율·크기가 다르면 같은 스크립트의 `SIZES`만 바꿔 다시 뽑는다.
- Tiny Dash 시작 화면은 캐릭터가 나무 뒤에 가려 작게 보인다. 더 좋은 장면이 필요하면 캡처 전에 몇 칸 이동시키는 단계를 추가한다.

## 포털 절차
Details(ZIP, 진입점, 메타데이터, 썸네일, 언어, 광고, 접근성) → Test(미리보기 링크·QR로 데스크톱, 모바일 웹, Android, iOS 확인) → Age rating(IARC 설문) → Review & publish. 중간에 "Save and exit"로 저장 가능.
