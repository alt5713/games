# 별길 달리기 (Star Run) — 1단계

쉬운 난이도의 장애물 달리기(Obby). 광장에서 출발해 노란 별 깃발 체크포인트를 따라 위로 올라간다.

## 1단계 범위
- 광장 + 1구역 "별밭" 10스테이지(발판 67개, 정상 높이 약 54)
- 해 질 녘 별밭 분위기: 스테이지마다 다른 파스텔 색 발판 + 어두운 테두리, 금색 체크포인트와 별 깃발, 정상 도착 문, 광장 "별길 달리기" 제목 판·"출발!" 문, 하늘의 별, 아래 구름 바다, Atmosphere·Bloom·색보정
- 체크포인트 저장(앞으로만 늘어남), 떨어지면 마지막 체크포인트 위로 바로 되돌림
- 화면 안내: 진행도, 다음 목표, 다음 체크포인트 방향 화살표와 거리, 처음 조작법 안내(PC·휴대폰 문구 구분, "알겠어요!" 로 닫으면 이번 접속 동안 다시 안 뜸)
- 손맛: 처음 카메라 거리 18, 착지 반짝임, 체크포인트·클리어 반짝임과 기본 효과음(rbxasset://sounds/)
- 플레이어끼리 부딪히지 않음, 클리어 후 파란 "광장으로 돌아가기" 발판
- 아직 없음: 저장(DataStore), 별 코인, 상점, 랭킹, 2~5구역

## 파일
- `src/shared/StageData.luau` 코스 발판 배치와 쉬움 규칙 검사(순수 계산)
- `src/shared/Decor.luau` 꾸밈 배치(순수 계산) — 모두 충돌 끔, 머리 위 공간·점프 통로 밖
- `src/server/Main.server.luau` 맵·조명 생성, 체크포인트, 떨어짐 처리, 광장 귀환
- `src/client/Main.client.luau` 한국어 HUD, 카메라, 효과

## 쉬움 기준
- 이동 속도 18, 점프력 55 (`default.project.json`)
- 발판 가장자리 간격 ≤ 4.5, 한 번에 오르는 높이 ≤ 2.5, 발판 크기 ≥ 5
- 내려가는 구간 없음, 다른 구간 발판과 위아래 9 이상 떨어짐
- 꾸밈은 발판 윗면 위 9 높이와 이어지는 발판 사이 통로를 침범하지 않음

## 빌드·검사
```bash
lune run tests/syntax.luau
```
```bash
lune run tests/run.luau
```
```bash
rojo build default.project.json -o dist/star-run.rbxl
```
```bash
lune run tests/smoke.luau
```
`smoke.luau` 는 빌드된 rbxl 을 Lune 으로 열어 서버 맵 생성·HUD 생성 코드를 실제 Roblox 클래스로 실행해 본다(물리·이벤트 제외).
`dist/star-run.rbxl` 은 바로 열어 볼 수 있게 커밋해 둔 빌드 결과다.

Studio 에서 직접 플레이한 확인은 아직 하지 않았다. `TEST_GUIDE_KO.md` 참고.
