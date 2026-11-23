# 별길 달리기 (Star Run)

장애물 달리기(Obby). 광장에서 출발해 3구역 24스테이지를 지나 달빛 정원 꼭대기까지 올라간다.

## 지금 범위(2026-11-23 퀄리티 개선)
- 3구역 × 8스테이지: **별밭**(해 질 녘, 아주 쉬움) → **구름다리**(낮, 가끔 떨어짐) → **달빛 정원**(밤, 보통)
- 장애물 11종: 움직이는 발판(앞뒤·옆·위아래·대각선), 사라졌다 나타나는 발판, 회전 막대, 용암(틈·바닥),
  점프 패드, 속도 패드, 컨베이어, 좁은 빔, 쐐기 경사로, 사다리(트러스), 원기둥 징검다리
- 스테이지마다 새 장애물이나 변형 1개, 쉬운 칸 → 도전 칸 → 넓은 쉬는 칸(체크포인트 앞) 리듬
- 구역 테마: 색·재질(구역마다 7~12종)·조명 프리셋(구역에 들어가면 3초 동안 바뀜), 얇고 밝은 테두리,
  풀섬·별 조각·뭉게구름·무지개·등불·나무·달 소품(모두 충돌 끔), 체크포인트 빛 고리, 구역 문
- 맵은 미리 구워 rbxl 에 들어 있다(Studio 편집 화면에서 보임)
- 조작감: 패드 손맛(튕김·가속·반짝임·소리), 떨어짐·용암 모두 0.3초 페이드 리스폰, R15·R6 발 높이 계산
- 화면: 구역 진행 막대, 타이머(전체·구역)·최고 기록, 클리어 결과 화면(다시 하기), 소리 버튼
- 저장(DataStore): 이어 할 체크포인트·최고 체크포인트·최고 기록·구역 최고 기록·소리 설정
- 없음: 결제·게임패스·상품·광고, 별 코인·상점·랭킹 판

## 파일
- `src/shared/Physics.luau` 점프 물리(중력 196.2, 속도 18, 점프력 55, 패드 세기)
- `src/shared/Course.luau` 코스 데이터·이음 계산·난이도 점수·떨어짐 기준(순수 계산)
- `src/shared/Theme.luau` 구역 색·재질·조명 프리셋 / `Decor.luau` 꾸밈 배치(순수 계산)
- `src/shared/WorldBuilder.luau` 데이터 → Roblox 파트(서버와 굽기 스크립트가 같이 씀)
- `src/shared/Records.luau` 타이머·기록·저장 데이터 정리 / `Body.luau` 발 높이 / `SoundConfig`·`MusicConfig` 소리
- `src/server/Main.server.luau` 체크포인트·되돌리기·기록·저장 연결 / `Mechanics.luau` 움직이는 장애물 / `SaveStore.luau` DataStore
- `src/client/` `Main`(묶기)·`Hud`(화면)·`Feel`(패드·페이드·카메라)·`Ambience`(조명)·`Sfx`·`Soundscape`(소리)
- `scripts/bake.luau` 맵 굽기, `map/` 구운 맵(자동 생성 — 직접 고치지 않는다)
- `tests/` `syntax`(문법)·`run`(순수 계산)·`smoke`(rbxl 안 코드 실행), `tests/tools/course-report.luau`(점프 표)

## 난이도 기준(tests/run.luau 가 검사)
- 모든 점프가 물리상 갈 수 있는 거리·높이의 83% 이하(여유 20% 이상). 패드·컨베이어 보정 포함
- 구역별 가장 빠듯한 점프 0.54 / 0.67 / 0.73, 구역 평균 난이도 점수 2.8 / 5.2 / 6.0
- 깜빡 발판은 2.4초 이상 보임, 컨베이어는 걷는 속도의 45% 이하, 회전 막대는 낮고(윗면 +2.5 이하) 느리게, 빔 폭 2 이상
- 꾸밈은 머리 위 공간(9)·점프 통로·사다리 앞을 막지 않는다. 전체 파트 1,500개 이하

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

Studio 실플레이 확인은 아직 하지 않았다(이 작업 환경에는 Studio 가 없다). `TEST_GUIDE_KO.md` 체크리스트로 확인한다.
