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

## 소리
- 효과음: `src/shared/SoundConfig.luau`. Roblox 클라이언트에 들어 있는 기본 파일(`rbxasset://sounds/`)만 쓴다.
  쓴 파일: volume_slider.ogg(체크포인트·구역 도착), impact_explosion_03.mp3(클리어), action_falling.ogg(떨어짐),
  impact_water.mp3(용암), action_jump.mp3(점프 패드), action_swim.mp3(속도 패드), action_get_up.mp3(사라지는 발판 경고),
  action_jump_land.mp3(버튼).
- 배경음악: `src/shared/MusicConfig.luau`. **기본은 꺼짐, 음원 ID 는 비어 있다.** 채우는 방법:
  1. 쓸 음원의 사용 허락(라이선스)을 사람이 먼저 확인한다. 다른 게임·회사의 음악은 넣지 않는다.
  2. 구역마다 `soundId = "rbxassetid://숫자"` 를 넣는다(이 게임에서 쓸 수 있는 음원이어야 한다).
  3. `MusicConfig.enabled = true` 로 바꾸고 `lune run tests/run.luau` 로 형식을 검사한다.
- 화면 오른쪽 위 소리 버튼으로 효과음·음악을 함께 끄고 켠다(설정은 저장된다).

## 빌드·검사
맵은 미리 구워서 rbxl 에 넣는다. 그래서 Studio 편집 화면에서도 코스가 보인다.

1. 맵 굽기(코스·꾸밈·테마 소스를 바꿨을 때만 필요):
```bash
lune run scripts/bake.luau
```
   `map/StarRunWorld.rbxm`(Workspace 코스), `map/lighting/*.rbxm`·`map/Lighting.project.json`(1구역 조명)을 만든다.
2. rbxl 빌드(Rojo 가 `map/` 을 Workspace·Lighting 에 넣는다):
```bash
rojo build default.project.json -o dist/star-run.rbxl
```
3. 검사:
```bash
lune run tests/syntax.luau
```
```bash
lune run tests/run.luau
```
```bash
lune run tests/smoke.luau
```
한 번에: `scripts/build.sh`

- `tests/run.luau` 는 구운 맵이 최신인지(소스 해시)도 본다. 실패하면 1번을 다시 한다.
- 이미 만든 rbxl 에 직접 넣고 싶으면 `lune run scripts/bake.luau 파일.rbxl` (열어서 Workspace·Lighting 에 넣고 저장).
- 서버는 Workspace 에 같은 지문(Fingerprint)의 `StarRunWorld` 가 있으면 다시 만들지 않고 움직임·판정만 연결한다. 없거나 다르면 그 자리에서 새로 만든다.
- `smoke.luau` 는 빌드된 rbxl 을 Lune 으로 열어 서버 맵 생성·HUD 생성 코드를 실제 Roblox 클래스로 실행해 본다(물리·이벤트 제외).
