# 스타 무대 타이쿤 (Stage Tycoon)

> 이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.
> 모든 캐릭터·곡명·아트는 오리지널이며, 실존 인물·그룹·로고·가사를 사용하지 않습니다.

빈 공터에서 연습실 → 소극장 → 돔 공연장까지 무대를 짓는 Roblox 타이쿤/증분 시뮬레이션.
오리지널 연습생 NPC를 모아 공연을 열면 팬(재화)이 쌓이고, 리버스(재데뷔)로 배수를 올린다.

## 개발 환경

| 도구 | 버전(`rokit.toml`) | 용도 |
| --- | --- | --- |
| Rojo | 7.7.1 | 파일 ↔ Studio 동기화, `.rbxl` 빌드 |
| Wally | 0.3.2 | 패키지(TestEZ — Studio 실행용 dev 의존성) |
| Selene | 0.31.0 | 린트 |
| StyLua | 2.3.0 | 포맷 |
| Lune | 0.11.1 | 헤드리스 테스트 실행 |

```bash
rokit install            # 도구 설치
wally install            # (선택) Studio 에서 TestEZ 를 쓸 때
./scripts/ci.sh          # 포맷 검사 + 린트 + 테스트 + 빌드
./scripts/ci.sh --fix    # 포맷 자동 수정 후 같은 검사
lune run tests/run_tests.luau [이름패턴]   # 테스트만
rojo build default.project.json -o build/stage-tycoon.rbxl   # 빌드만 (build/ 는 커밋 제외)
rojo serve               # Studio Rojo 플러그인과 연결
```

업로드·publish 명령은 이 저장소의 스크립트에 없다(의도적으로 금지).

### 폴더 구조

```
src/shared  → ReplicatedStorage.Shared      순수 로직(경제·계산식·확률·검증), 설정, 문자열
src/server  → ServerScriptService.Server    Main.server.luau + Services/(Roblox API) + Lib/(주입식, 테스트됨)
src/client  → StarterPlayerScripts.Client   HUD·상점 등 UI
tests/specs                                 TestEZ 스펙 (*.spec.luau)
tests/mocks                                 DataStore·Marketplace 등 Roblox API 목
tests/lib/VirtualGame.luau                  Lune 용 가상 DataModel (instance require 지원)
tests/vendor/testez                         TestEZ 0.4.1 사본 (Roblox/testez@26a5247, Apache-2.0, LICENSE 포함)
```

### 헤드리스 테스트 방식

`tests/run_tests.luau` 는 `test.project.json` 을 Rojo 와 같은 규칙으로 읽어 **가상 DataModel** 을 만든다.
모든 모듈은 `script` 와 instance 방식 `require` 가 주입된 환경에서 로드되므로, 게임 코드는 Studio 와 똑같이
`require(script.Parent.Foo)` / `require(ReplicatedStorage.Shared.X)` 를 쓰고, 스펙도 그대로 Studio 에서 돌릴 수 있다.
러너는 실제 TestEZ(`TestBootstrap:run`)를 쓰며, 실패가 있으면 종료 코드 1 을 낸다.

## 진행 현황

- [x] Phase 1 — 툴체인·CI 스크립트·빈 플롯 배정 (`PlotAllocator`, `PlotService`)
- [x] Phase 2 — 플롯 시스템(서버 권위), 건설 버튼·드로퍼·컨베이어 경제 모델

## 게임 구조

### 경제 모델 (Phase 2)

`src/shared/Config/Buildings.luau` 의 카탈로그(**예시 데이터**)를 순서대로 짓는다. 연습실 → 소극장 → 콘서트홀 → 아레나 → 돔 공연장의 5단계.

| 종류 | 동작 |
| --- | --- |
| `stage` 무대 | `buildSeconds` 동안 건설(동시에 1개). 다음 단계 아이템의 선행 조건 |
| `dropper` 드로퍼 | `interval` 초마다 `value` 짜리 팬 티켓 1장 |
| `conveyor` 컨베이어 | 레일 위 티켓 가치 × `multiplier` |
| `upgrade` 업그레이드 | 수집기 배수 × `multiplier` |

- 초당 팬 = Σ(드로퍼 value / interval) × Π(컨베이어·업그레이드 배수) × 외부 배수(리버스·패스·Premium·합동 공연)
- 서버가 1초마다 `Income.step` 으로 이산 시뮬레이션 → 수집기(`pending`)에 적립. 수집기 상한은 15분치(최소 100).
- 플레이어는 플롯의 수집기 패드(ProximityPrompt) 또는 HUD 버튼으로 수집한다. 자동 수집 패스는 바로 입금.
- 건설 버튼은 플롯 앞쪽에 다음 3개까지 ProximityPrompt 패드로 표시된다(모바일·콘솔 동일 조작).
- 모든 판정은 `BuildRules`(서버). 클라이언트는 `StateSync` 스냅샷만 받는다.
