# 수익화 계획: 로블록스 vs 마인크래프트, 템플릿 구조, 첫 30일

> StarRoad 게임개발센터 조사 작업 2 · 작성일 2026-10-27
> 사실 근거는 [roblox-publish-guide.md](./roblox-publish-guide.md), [minecraft-publish-guide.md](./minecraft-publish-guide.md)에 출처와 함께 정리돼 있고, 여기서도 핵심 출처를 다시 달았습니다. 계획 수치(예: "1주차 3개")는 사실 주장이 아니라 **우리 목표값**입니다.

---

## 1. 두 플랫폼 수익 비교표

| 항목 | 로블록스 | 마인크래프트 (개인 기준) |
|---|---|---|
| 개인이 바로 판매 가능? | 가능 (게임 패스·개발자 상품) — [Passes](https://create.roblox.com/docs/production/monetization/passes) | 직접 판매는 사실상 불가. Marketplace는 파트너 심사 필요 — [Partner Program](https://www.minecraft.net/en-us/partner) |
| 크리에이터 몫 | 판매 Robux의 70% — [Monetization 시작 가이드](https://create.roblox.com/docs/get-started/monetization) | Modrinth: 사이트 광고 수익의 75%를 조회·다운로드 비율로 분배 — [Modrinth 리워드](https://modrinth.com/legal/cmp-info) / CurseForge: 1포인트 0.05 USD — [CurseForge FAQ](https://support.curseforge.com/support/solutions/articles/9000197902-reward-program-faq) |
| 현금화 | DevEx, 1 Earned Robux = 0.0038 USD, 최소 30,000 Earned Robux(=114 USD) — [DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange) | Modrinth: PayPal·Venmo·기프트카드 / CurseForge: Tremendous 경유 |
| 지급 주기 | 완료된 DevEx 월 1회, 처리 약 10영업일(첫 회)·5영업일(이후) — 같은 문서 | Modrinth: 월말 + 60일(NET 60) |
| 참여 기반 보상 | Creator Rewards: Active Spender 10분 이상 플레이 시 하루 5 Robux 등 — [Creator Rewards](https://create.roblox.com/docs/creator-rewards) | 조회·다운로드 수 기반 (위와 동일) |
| 미국 세금 | 2026-11-01부터 로열티 분류, 미국 플레이어 몫에 0~30% 원천징수, 서류 미제출 시 24% — [세금 정보](https://create.roblox.com/docs/production/monetization/tax-information) | 이번 조사에서 확인 못 함 |
| 진입 장벽 | 16+ 공개: 나이 확인 + 계정 2일 이상. 16세 미만 공개: 신분증·2FA·구독 또는 수수료·평가 — [Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) | 업로드 즉시 리워드 적립(Modrinth) |
| 양산 제한 | 신규 출시 하루 5개, 템플릿 게임에서 실제 방문 없는 패스 판매는 Earned Robux 제외 — [Release](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-games), [DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange#what-is-earned-robux) | 봇 조회·다운로드 제거, 적발 시 영구 정지 — [Modrinth 리워드](https://modrinth.com/legal/cmp-info) |
| 아동 대상 | Minimal/Mild 라벨 + 평가 통과 시 5–15세 도달 가능 | 플랫폼별 상이(조사 범위 밖) |

**결론**: 매출을 만드는 주력은 **로블록스**. 마인크래프트는 Modrinth·CurseForge에 무료 콘텐츠를 올려 **포트폴리오와 소액 리워드**를 쌓는 보조 트랙으로 둡니다.

---

## 2. "게임 100개를 빠르게" — 먼저 알아야 할 제약

로블록스 문서가 대량 출시를 직접 견제하는 장치들이 있습니다.

1. **하루 신규 출시 5개** → 100개는 최소 20일([Release](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-games)).
2. **실제 유저 방문이 없는 템플릿 게임의 패스 판매는 Earned Robux가 아님** → DevEx로 못 바꿈([DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange#what-is-earned-robux)).
3. 16세 미만 공개는 **게임마다** 구독 또는 1,000 Robux 수수료 + 60일 안에 높은 참여도 플레이어 고유 플레이 **250회**가 필요 → 얇은 게임 100개는 대부분 아동층에 닿지 못함([Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select)). 퍼블리싱 수수료의 목적 자체가 "스팸 계정이 플랫폼을 도배하는 것을 비싸게 만드는 것"이라고 명시돼 있음([Publishing fee](https://create.roblox.com/docs/production/publishing/publish-games-and-places#publishing-fee)).
4. 이름·설명의 키워드 반복은 노출 강등 사유([Metadata best practices](https://create.roblox.com/docs/production/publishing/publish-games-and-places#publish-games)).
5. Creator Rewards의 Daily Engagement는 **10분 이상** 플레이가 조건이고, Audience Expansion은 **평균 DAU 100 이상** 유지가 조건([Creator Rewards](https://create.roblox.com/docs/creator-rewards)) → 잠깐 들렀다 나가는 게임은 보상을 못 받음.

→ 권장 해석: **"100개 = 서로 다른 100개의 게임"이 아니라 "소수의 장르 엔진 × 많은 콘텐츠 변주"** 로 만들고, 성과 데이터로 살릴 게임을 고르는 **웨이브 방식**으로 출시합니다.

---

## 3. 템플릿 구조 제안

### 3-1. 저장소 구조 (Rojo 모노레포)
Rojo는 파일 시스템을 기준으로 프로젝트 전체를 Git으로 관리할 수 있게 해줍니다([External tools](https://create.roblox.com/docs/projects/external-tools)). 하나의 저장소에서 공통 코드와 게임별 설정을 분리합니다.

```
starroad-games/
├─ rokit.toml                 # Rojo 버전 고정
├─ core/                      # 모든 게임 공통 (수정 시 전 게임에 반영)
│  ├─ Monetization/           # ProcessReceipt 처리, 패스 보유 확인, 상품 지급
│  ├─ Data/                   # 저장(DataStore) 래퍼, 세이브 스키마 버전
│  ├─ Shop/                   # 상점 UI (상품 목록은 config에서 읽음)
│  ├─ Analytics/              # 커스텀·경제 이벤트 기록
│  ├─ Safety/                 # 채팅·신고·나이별 분기(PolicyService)
│  └─ Onboarding/             # 첫 1분 튜토리얼 틀
├─ genres/                    # 장르 엔진 (예: obby, tycoon, simulator, puzzle, racing)
│  └─ obby/                   # 장르 고유 로직 + 기본 맵 조각
└─ games/
   ├─ obby-space-01/
   │  ├─ default.project.json # core + genres/obby + 이 게임 assets 묶음
   │  ├─ game.config.json     # 이름, 테마, 난이도, 상품 ID·가격, 등급 목표
   │  └─ assets/              # 이 게임 고유 맵·아트(자체 제작만)
   └─ ...
```

### 3-2. 공통 모듈에 반드시 넣을 것 (근거)
| 모듈 | 이유 | 출처 |
|---|---|---|
| ProcessReceipt 단일 구현 | 개발자 상품 판매 전 영수증 검증·지급·응답이 필수 | [Developer Products](https://create.roblox.com/docs/production/monetization/developer-products#sell-a-developer-product) |
| 패스 보유 확인 + 구매 후 지급 | 패스는 플랫폼 밖(홈·검색)에서도 팔릴 수 있어 입장 시 지급 로직 필요 | [Passes](https://create.roblox.com/docs/production/monetization/passes) |
| 구매 기록 저장 | Roblox는 유저별 패스 구매 이력을 기록하지 않으므로 직접 저장 | 같은 문서 |
| 나이·지역별 콘텐츠 분기 | `PolicyService`로 대상에 맞게 콘텐츠 조정 가능 | [Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity) |
| 분석 이벤트 | 어느 게임을 살릴지 판단할 데이터 | [Analytics](https://create.roblox.com/docs/production/analytics) |
| 관리형 가격(선택) | 가격 테스트·지역별 가격을 한 번에 | [Managed pricing](https://create.roblox.com/docs/production/monetization/managed-pricing) |

### 3-3. 아트·맵 재사용
- 공통 3D 에셋은 Roblox **Packages**로 묶으면 여러 게임에서 재사용하고 자동 업데이트를 걸 수 있습니다([Packages](https://create.roblox.com/docs/projects/assets/packages)).
- 모든 에셋은 **자체 제작 또는 사용권 확인된 것만**. 타사 IP 사용 금지는 Roblox IP 정책상 제재·계정 정지 사유이기도 합니다([IP guidelines](https://create.roblox.com/docs/production/publishing/ip-guidelines)).

### 3-4. 출시 품질 게이트 (게임마다)
1. 설문 전체 작성 → Minimal/Mild 목표
2. 얼리 테스터(가족) 플레이로 첫 10분 흐름 확인 (Creator Rewards 기준 시간)
3. 상품 구매 → 지급 → 재접속 후 유지 테스트
4. 이름·설명 키워드 반복 없는지 확인
5. 아이콘·썸네일 자체 제작 확인

---

## 4. 첫 30일 실행 계획 (2026-10-27 시작)

| 기간 | 목표 | 할 일 | 완료 기준 |
|---|---|---|---|
| **1–4일 (~10/31)** | 계정·세금 | 제환님 계정 이메일 인증·2SV·여권 인증. **Creator Hub → Finances → Taxes에 W-8BEN 정보 제출(10/31 마감)** | Taxes 상태가 Under review 또는 Validated |
| 1–7일 | 개발 환경 | Rokit·Rojo 설치, 모노레포 생성, core/Monetization·Data·Shop 1차 구현 | `rojo serve`로 Studio 연결, 테스트 상품 구매·지급 동작 |
| 8–14일 | 장르 엔진 2개 + 게임 3개 | obby·tycoon 같은 단순 장르 엔진 2개, 그 위에 게임 3개를 config만 바꿔 생성. 비공개 Publish, 가족을 얼리 테스터로 초대(자녀는 Trusted Friends 연결) | 3개 모두 품질 게이트 통과 |
| 15–21일 | 첫 공개 | 3개를 16+ 공개. 게임당 패스 1–2개, 개발자 상품 2–3개. 분석 이벤트 확인 | 실제 외부 유저 방문 발생 |
| 15–21일 (병행) | 마인크래프트 보조 트랙 | 자체 제작 리소스팩 또는 데이터팩 1개를 Modrinth·CurseForge에 무료 업로드, CurseForge 리워드 옵트인, PayPal 연결 | 두 사이트 게시 완료 |
| 22–28일 | 데이터로 고르기 | 게임별 방문·체류·구매 비교. 상위 1개에 업데이트 집중, 하위는 보류. 다음 웨이브로 같은 엔진 위 변주 최대 5개/일 범위에서 추가 | 다음 웨이브 목록 확정 |
| 29–30일 | 회고 | 실제 걸린 시간을 roblox-publish-guide.md 12장 "문서 없음" 칸에 기록. 16세 미만 확장(구독 또는 수수료) 여부 결정 | 회고 문서 작성 |

### 30일 안에 하지 않을 것
- 16세 미만 공개용 50,000 Robux 빠른 심사
- 마인크래프트 자체 서버 유료화
- 18+ 대상(Restricted) 콘텐츠 — 한국에서는 Restricted 게임이 플레이되지 않음([Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity))
- 가족 계정으로 방문·구매를 부풀리는 행위
