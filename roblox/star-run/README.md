# 별길 달리기 (Star Run) — 1단계

쉬운 난이도의 장애물 달리기(Obby). 광장에서 출발해 노란 체크포인트를 따라 위로 올라간다.

## 1단계 범위
- 광장 + 1구역 "별밭" 10스테이지(발판 67개, 정상 높이 약 54)
- 체크포인트 저장, 떨어지면 마지막 체크포인트에서 1초 뒤 다시 시작
- 화면 안내: 진행도, 다음 목표, 다음 체크포인트 방향 화살표와 거리, 처음 조작법 안내(PC·휴대폰 문구 구분)
- 플레이어끼리 부딪히지 않음, 클리어 후 "광장으로 돌아가기" 발판
- 아직 없음: 저장(DataStore), 별 코인, 상점, 랭킹, 2~5구역

## 쉬움 기준 (`src/shared/StageData.luau`)
- 이동 속도 18, 점프력 55 (`default.project.json`)
- 발판 가장자리 간격 ≤ 4.5, 한 번에 오르는 높이 ≤ 2.5, 발판 크기 ≥ 5
- 내려가는 구간 없음, 다른 구간 발판과 위아래 9 이상 떨어짐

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
`dist/star-run.rbxl` 은 바로 열어 볼 수 있게 커밋해 둔 빌드 결과다.

Studio 에서 직접 플레이한 확인은 아직 하지 않았다. `TEST_GUIDE_KO.md` 참고.
