# 별그물(star-net) 첫 개발 세션 요약

- 브랜치: `feat/web-star-net` (origin/main 기준), 소스 커밋 `4290e7c`
- 폴더: `star-net/` 와 이 `signals/` 만 추가. `public/`, 다른 게임, `firebase.json` 은 건드리지 않음.

## 한 일

- Vite 7 + TypeScript(strict) + PixiJS 8 + Vitest + Playwright + Tauri 2 로 플레이 가능한 웹 빌드. `cd star-net && npm install && npm run dev`.
- 한 밤 8경 전체: 4×4 수틀, 별 5종, 무늬 3종(실·무리·고리), 별 고정, 넓게/깊게 보기, 항아리·이슬, 일찍 봉인, 별실 15종, 작업대(진열·다시 진열·풀기), 관측 일지 4종, 해금(별실 10+5, 일지 1+3), 선반 3칸, 도감, 기록, 첫 판 안내, 결과 카드, 끝없는 밤.
- 설정: 한/영, 배경음·효과음 볼륨, 전체 화면, 화면 흔들림, 움직임 줄이기, 저장 초기화 확인 창. 저장 v2 + v1 마이그레이션. 키보드, 게임패드(코드만). 업적 10개 로컬 훅 + Steam no-op 어댑터.
- 그림은 모두 코드(Canvas/SVG), 소리는 Web Audio 합성. 외부 CDN·폰트·에셋 없음.
- 목표 곡선을 단순 봇 시뮬로 조정: 25 → 65 → 160 → 380 → 850 → 1,800 → 3,600 → 7,000 (기획서 예시는 후반 통과 0%). 이슬은 담기 1번당 상한을 둠. 자세한 내용은 `star-net/README.md`.
- Tauri: Linux에서 시스템 라이브러리 설치 뒤 `tauri build --no-bundle` 성공, Xvfb에서 창이 뜨는 것 확인. Windows/macOS 빌드와 설치 파일 묶기는 안 함.

## 테스트 결과 (이 컨테이너에서 실제 실행)

- `npm test`: 6개 파일 71개 통과
- `npm run test:smoke`: 4개 통과 (타이틀→안내→고정·흔들기→담기→작업대/결과, 콘솔 에러 0 / 언어 전환·설정 / 새로고침 후 메타 유지 / 360×640)
- `npm run test:night`: 1개 통과 (시드 16, UI로 새벽까지 → 끝없는 밤 9경)
- `npm run lint`, `npm run typecheck`, `npm run build`: 통과

## 남은 문제

- 사람 플레이 테스트 없음. 난이도는 봇 기준. 이슬비 일지가 봇 기준 가장 어려움(새벽 1.3%).
- 실제 게임패드·실기기·소리는 확인 못 함(헤드리스).
- 한 밤 도중 저장(이어하기) 없음.
- 대표님 결정 필요 항목은 README `## Open questions` (제목, 실이 이름, 가격, 웹 공개 범위, Steamworks 시점, 사운드트랙 등).

## 하지 않은 것 (지시대로)

- main 푸시, PR 생성, 머지 안 함.
- 라이브(game.alt5713.com)·Firebase 배포·프리뷰 안 함. `public/` 복사 안 함.
- 스팀 스토어 등록, Steamworks SDK 설치·로그인·업로드·업적 게시 안 함.
- 광고·결제 SDK, 광고 ID 없음.
