# 앱인토스 수익화·출시 검토 (2026-11-02 밤 작성)

> **신뢰도 표기**: ✅ = 이 세션에서 직접 확인(SDK 패키지 `@apps-in-toss/web-framework@3.9.0` 타입/CLI, 레포 코드),
> ⚠️ = 확인 못 함(토스 공식 문서 도메인이 이 세션 네트워크에서 막혀 있어 정책·수수료·심사기준은 **미확인**).

## 1. "무료 앱 + 광고 수입" 가능한가?

**SDK 기능으로는 가능해 보임 ✅**
- 배너: `TossAds.attachBanner(adGroupId, target)`
- 전면/보상형: `loadFullScreenAd` / `showFullScreenAd`, `loadAppsInTossAdMob` / `showAppsInTossAdMob`
- 인앱결제: `createOneTimePurchaseOrder`, `getProductItemList`
- 게임용: `submitGameCenterLeaderBoardScore` / `openGameCenterLeaderboard`, `getUserKeyForGame`, `grantPromotionRewardForGame`
- 바이럴: `share`, `getTossShareLink`, `contactsViral`

**⚠️ 미확인(콘솔에서 반드시 확인)**: 광고 단가(eCPM)·수익 배분율·정산 조건(최소 지급액, 사업자 요건), 광고 그룹 ID 발급 절차,
광고 노출 심사 기준, 무료 앱도 사업자 등록이 필요한지.

수익 구조는 **광고 수익 = 순 사용자 수 × 1인당 광고 노출 수 × eCPM** 이라서, 트래픽이 있어야 의미가 생김.
보상형 광고(예: "광고 보고 힌트/부활")를 게임 루프에 넣는 게 일반적으로 노출 대비 단가가 좋음. 배너만 붙이면 수익이 매우 작을 가능성이 큼.

## 2. 수익화 방식 (다각도)

| 방식 | 적합한 앱 | 메모 |
|---|---|---|
| 보상형/전면 광고 | 퍼즐·캐주얼 게임 | 가장 현실적. 힌트·부활·재시도에 연결 |
| 배너 광고 | 타자, 계산·도구 | 단가 낮음, 구현 쉬움 |
| 인앱결제(IAP) | 광고 제거, 아이템, 프리미엄 콘텐츠 | 외부 결제(PayPal·마플 링크) **금지 가능성 큼 ⚠️** → 반드시 IAP로 교체 |
| 프로모션 리워드 | 유저 획득/재방문 | 토스 포인트 지급 기능. 비용 구조 ⚠️ 확인 필요 |
| 리더보드·공유 | 게임 | 직접 수익은 아니지만 유입(바이럴)에 중요 |
| 앱 밖 수익 | 사이트 광고, 제휴, 콘텐츠 | 앱인토스 유입 → 자체 채널 유도는 정책상 제한 가능 ⚠️ |

## 3. 후보 평가

**A. 바로 출시 후보 (빌드 완료 ✅, 토스 안 실기기 테스트는 아직 ❌)**
| 앱 | 상태 | 수익화 아이디어 |
|---|---|---|
| tiny-dash (3D 러너) | `.ait` 빌드 OK, three.js 로컬화 완료 | 보상형 부활, 광고 제거 IAP |
| merge-defense | 빌드 OK | 보상형 아이템/배속 |
| beat-conveyor | 빌드 OK | 보상형 재시도, 리더보드 |
| starroad-survivor | 빌드 OK | 보상형 부활/업그레이드 |
| K-POP 타자 (STARROAD-K-POP-Typing) | 빌드 OK (4.7MB), **PayPal 결제 코드가 있음** | 앱인토스 판은 PayPal 제거 → 광고+IAP. Firebase 로그인도 토스 로그인(`appLogin`)과 정리 필요 |

**B. 추가 가공 필요**
- **StarRoad-KDrama** (K-드라마 타자): K-POP 타자와 같은 코드베이스(`VITE_APP_DOMAIN=kdrama`). 같은 방식으로 래핑 가능(미실행).
- **퍼즐 게임**: `sudoku-game`, `one-hand-game`, `stress-relief-game`, `crossy-road-friends` 등 → 코드 미검토. 퍼즐은 보상형 광고 궁합이 가장 좋음.
- **생일카페 소개**(kstarroad/cafe): 정적 사이트 + 이벤트 JSON 94건. 래핑은 쉬우나 "토스 사용자 수요"는 불확실(K-POP 팬 중심). 수익은 배너 정도.
- **live-interpreter**: README 한 줄뿐, 개발 중. 온디바이스 실시간 번역 오버레이라 WebView 미니앱으로는 기술적으로 맞지 않을 가능성(마이크 권한은 가능하나 오버레이 불가).
- **일본여행 계획 앱**: 레포 미발견. 새로 만들어야 함.

**C. 보류/주의**
- **스티커상회/굿즈상회**: 현재 결제 코드 없음, 마플 외부 링크 방식(`marppleUrl` 전부 빈 값). 토스 안에서 외부 사이트로 구매를 유도하는 건 막힐 가능성이 높고 ⚠️,
  실물 굿즈 판매는 커머스 입점 정책·사업자·통신판매업 신고가 걸릴 수 있음 ⚠️. **디지털 이모티콘/스티커를 IAP로 판매하는 형태**가 맞을 수 있으나 정책 확인 전엔 비추천.
- **트레이딩 봇류**(okx, minervini, auto-trading 등): 금융·투자 자문 관련 규제 이슈, 앱인토스 심사 통과 가능성 낮음 ⚠️. 토스 앱에 올리는 건 비추천.
- `Windows: F:\...` 설명이 붙은 번호 레포 다수: 연습/실습 프로젝트로 보임. 내용 미검토.

## 4. 내 판단 (우선순위)

1. **퍼즐·캐주얼 게임 3~5개 + 보상형 광고** (가장 빠르고, 이미 4개는 `.ait`까지 나옴)
2. **한글/K-POP/K-드라마 타자**: 타자는 반복 사용 앱이라 배너+광고 제거 IAP 모델 가능. 단 PayPal·Firebase 정리 필요
3. **토스 사용자 불편 개선형 신규 앱**: 이 부분은 오늘 밤 **못 했음**. 토스 안의 인기 앱·리뷰를 볼 수 없었음(도메인 차단).
   네트워크 허용 후 인기 카테고리(운세·타로·계산기·루틴 등)의 후기 조사 필요
4. 스티커/굿즈: 정책 확인 후 결정

## 5. 사람이 해야 하는 일 (아침에)

1. 토스 앱인토스 콘솔 가입, 워크스페이스·앱 등록 (appName을 콘솔 등록명과 맞출 것)
2. `ait token add` → `ait deploy` (또는 콘솔에 `.ait` 업로드)
3. 광고 그룹 ID 발급, 수익/정산 조건 확인 (사업자 필요 여부 포함)
4. 세션 네트워크에서 `toss.im`, `developers-apps-in-toss.toss.im` 허용 → 정책·심사 기준 재확인
5. 토스 앱(샌드박스)에서 실기기 테스트

## 6. 지금 상태

- `alt5713/games` 브랜치 `claude/gifted-noether-rbljln`: `toss/wrap.sh` + 게임 4종 `.ait` 설정
- `alt5713/STARROAD-K-POP-Typing` 같은 이름 브랜치: `apps-in-toss.config.ts` 추가, `.ait` 빌드 확인
- **광고·IAP 코드는 아직 어디에도 넣지 않음**. 광고 그룹 ID가 있어야 하고 정책 확인이 먼저.
