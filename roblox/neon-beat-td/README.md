# 네온 비트 타워디펜스 (Neon Beat Tower Defense)

> 이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.

1~4인 협동 타워디펜스. 오리지널 **비트 유닛**을 배치·업그레이드해 **소음 몬스터** 웨이브를 막는다.
맵 3개, 모드: 일반 / 하드 / 무한. 유닛 수집과 진화가 메타.

## 진행 상황

| Phase | 내용 | 상태 |
| --- | --- | --- |
| 1 | Rojo 셋업 + 로비/매치 플레이스 구조 (TeleportService 스텁) | ✅ |
| 2 | 경로·웨이브·적 시뮬레이션 순수 모듈 + 테스트 | ⏳ |
| 3 | 유닛 배치·사거리·타겟팅·업그레이드 (서버 권위) | ⏳ |
| 4 | 저장·인벤토리·소환(확률 공개)·진화 | ⏳ |
| 5 | 수익화: Game Pass / Developer Product / Premium | ⏳ |
| 6 | 클라이언트 UI: 배치 프리뷰, HUD, 상점, 모바일 | ⏳ |
| 7 | 맵 3개, 하드·무한 모드, 일일 퀘스트 | ⏳ |
| 8 | 보안·성능 (적 200체), 익스플로잇 점검 | ⏳ |
| 9 | 셀프 리뷰 및 개선 | ⏳ |

## 빠른 시작

```bash
cd roblox/neon-beat-td
rokit install                 # rojo / wally / selene / stylua / lune 버전 고정 설치
./scripts/check.sh            # 포맷 → 린트 → 테스트 → Rojo 빌드
# 개별 실행
lune run tests/run_tests.luau            # 전체 테스트
lune run tests/run_tests.luau Waves      # 파일명 필터
rojo build default.project.json -o build/neon-beat-td.rbxl
rojo serve                                # Studio Rojo 플러그인으로 연결
```

> 업로드·publish 명령은 이 저장소에서 실행하지 않는다. 게시는 사람이 Studio 에서 한다 (아래 출시 체크리스트).

## 구조

```
roblox/neon-beat-td/
├─ default.project.json      # Rojo 트리
├─ rokit.toml                # 툴체인 버전 고정
├─ wally.toml                # 개발 의존성(TestEZ) — 런타임 의존성 없음
├─ selene.toml / roblox_lite.yml   # 린트 (오프라인 Roblox std)
├─ stylua.toml
├─ scripts/check.sh
├─ src/
│  ├─ shared/   → ReplicatedStorage.Shared   (순수 로직, 테스트 대상)
│  ├─ server/   → ServerScriptService.Server (서비스, Roblox API 연동)
│  └─ client/   → StarterPlayerScripts.Client (UI, 렌더링)
└─ tests/
   ├─ run_tests.luau         # Lune 진입점
   ├─ lib/TestEZLite.luau    # TestEZ 호환 러너
   ├─ lib/Loader.luau        # Rojo 트리를 흉내 내는 require 로더
   ├─ mocks/                 # Players / DataStoreService / MarketplaceService 등
   └─ specs/*.spec.luau
```

### 로비 / 매치 플레이스

- 같은 빌드를 한 유니버스의 **로비 Place** 와 **매치 Place** 에 올리고 `PlaceConfig.getRole(game.PlaceId)` 로 역할을 정한다.
- PlaceId 를 모르면(Studio 로컬, ID 0) `combined`: 한 서버에서 로비 + 매치를 모두 돌린다.
- 로비에는 맵×모드 9개의 큐 패드가 있다. 1명 이상이면 10초 카운트다운, 4명이 차면 3초로 단축.
- `TeleportStub` 은 실제 텔레포트 대신 같은 서버에서 매치를 시작한다. `TeleportData` 는 매치 서버에서 `PartyQueue.parseTeleportData` 로 재검증(스푸핑 방지).

### 테스트 방식

- 순수 로직은 `src/shared` 에 두고 Roblox 관용구(`require(script.Parent.X)`)를 그대로 쓴다.
- `tests/lib/Loader.luau` 가 파일 트리를 Instance 처럼 보이는 프록시로 감싸 Lune 에서 실행한다.
  `Vector3`/`CFrame`/`Color3` 등은 `@lune/roblox` 의 구현을 주입한다.
- 서버 서비스는 `game:GetService` 를 `tests/mocks` 로 바꿔 끼워 테스트한다.

## 테스트 결과

(각 Phase 커밋 시 갱신)

## Open questions

가정하고 진행한 부분. 제환 확인 필요.

1. **작업 브랜치**: 브리프는 `feat/roblox-neon-beat-td` 를 지정했지만, 이 세션의 개발 브랜치 규칙상 `claude/adoring-wright-of1vct` 에 커밋·push 했다. 필요하면 해당 브랜치로 옮겨 이름만 바꾸면 된다.
2. **TestEZ 설치**: 세션 환경에서 GitHub(Wally 레지스트리) 접근이 막혀 TestEZ 를 받을 수 없었다. 대신 TestEZ 와 같은 API(`describe/it/expect(...).to.equal`)를 가진 경량 러너 `tests/lib/TestEZLite.luau` 를 포함했다. 스펙 파일은 TestEZ 형식이라 Studio 에서 TestEZ 로도 그대로 돌릴 수 있다. (`wally.toml` 에 dev-dependency 로 기재)
3. **Selene Roblox std**: `selene generate-roblox-std` 가 오프라인 환경에서 실패해 최소 글로벌 정의(`roblox_lite.yml`)를 사용했다. 네트워크가 되는 PC 에서는 `std = "roblox"` 로 바꾸면 더 엄격한 검사가 된다.
4. **로비/매치 분리**: 하나의 빌드를 두 Place 에 올리는 방식으로 가정했다. 실제 텔레포트(ReserveServer)는 스텁(`TeleportStub.ENABLE_REAL_TELEPORT = false`).

## 출시 체크리스트

(Phase 9 에서 완성)
