# 로블록스 게임 출시·수익화 가이드 (한국 거주 개인 기준)

> StarRoad 게임개발센터 조사 작업 2 · 작성일 2026-10-27
> 근거: Roblox 개발자 문서(create.roblox.com/docs), Roblox 도움말(en.help.roblox.com), Rojo 개발자 문서(rojo.space), IRS 자료.
> 개발자 문서 본문은 Roblox가 GitHub에 공개한 원문 저장소(https://github.com/Roblox/creator-docs, 2026-10-27 기준 최신 커밋)에서 확인했고, 아래 링크는 그 원문이 게시되는 create.roblox.com 주소로 적었습니다.
> 이 문서는 세무 자문이 아닙니다. Roblox 자신도 "세무 자문을 제공하지 않는다"고 밝힙니다([DevEx 세금 정보](https://create.roblox.com/docs/production/monetization/tax-information)).

---

## 0. 한눈에 보기 — 2026년 10월 현재 바뀐 점

조사하면서 확인한, 예전 블로그 글과 다른 최신 규칙입니다. 이 문서 전체가 이 규칙을 전제로 합니다.

| 변경 | 내용 | 출처 |
|---|---|---|
| 공개 범위가 나이로 나뉨 | 설문 첫 질문만 답하면 "Content May Vary" 라벨 → **나이 확인된 16세 이상**에게만 공개. 16세 미만(Roblox Kids 5–8세, Select 9–15세)에게 열려면 추가 요건 필요 | [게임 출시](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-requirements), [Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) |
| Premium Payouts 종료 | 2025-07-24부로 Engagement-Based Payouts(=Premium Payouts) 폐지, **Creator Rewards**로 대체 | [Engagement-based payouts](https://create.roblox.com/docs/production/monetization/engagement-based-payouts) |
| DevEx 환율 인상 | 1 Earned Robux당 **0.0038 USD** (2025-09-05 이전 적립분은 0.0035) | [DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange) |
| DevEx 세금 분류 변경 | **2026-11-01부터 DevEx 지급액이 로열티로 분류**, 미국 원천징수 적용 가능. **세금 정보 제출 권장 마감 2026-10-31** | [DevEx 세금 정보](https://create.roblox.com/docs/production/monetization/tax-information) |
| 신규 출시 수 제한 | 처음 출시하는 게임은 **하루 최대 5개** | [게임 출시](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-games) |

---

## 1. 계정 준비

### 1-1. 계정·이메일 인증
- DevEx 자격 요건에 **Roblox에서 인증된 이메일 주소**가 포함됩니다([DevEx 자격 요건](https://create.roblox.com/docs/production/monetization/developer-exchange#eligibility-requirements)).
- 2단계 인증(2SV)을 켜려면 먼저 인증된 이메일이 필요하며, 계정 설정 → Security 탭에서 켭니다. 이메일 방식과 인증 앱 방식 중 하나만 동시에 쓸 수 있습니다([Roblox 도움말: 2-Step Verification](https://en.help.roblox.com/hc/articles/212459863)).
- 16세 미만 대상 공개를 하려면 2FA가 **필수**입니다([Kids and Select 요건](https://create.roblox.com/docs/production/publishing/kids-and-select#for-all-ages-including-kids-and-select-accounts)).

### 1-2. 나이 확인(age check)과 신분증 인증
- **16세 이상 공개** 요건: 계정이 정상 상태이고 **생성 후 2일 이상**, 얼굴 나이 추정 또는 정부 발급 신분증으로 나이 확인([출시 요건](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-requirements)).
- **전체 연령 공개** 요건: 위 조건 + 18세 이상은 **정부 발급 신분증 인증** 필수 + 2FA + (Roblox Plus 또는 Premium 2개월 연속 구독 **또는** 게임당 환불형 수수료) + 평가 통과 + 설문 전체 작성 후 Minimal/Mild/Moderate 등급([출시 요건](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-requirements)).
- 신분증 인증 조건: 13세 이상, 얼굴 사진이 있는 정부 발급 신분증(운전면허증·여권·거주 허가증 등), 카메라 있는 모바일 기기([계정 인증](https://create.roblox.com/docs/production/publishing/account-verification#verify-through-government-id)).
- 절차: Settings → **Account Info** → 생일 아래 **Continue with ID** → 카메라 허용 → 신분증 촬영(뒷면 바코드가 있으면 뒷면도) → 본인 얼굴 촬영. 문서상 "몇 분" 걸릴 수 있음([계정 인증](https://create.roblox.com/docs/production/publishing/account-verification#verify-through-government-id)).
- 한국 거주자 메모: 위 문서가 예시로 든 신분증 종류는 운전면허증·여권·거주 허가증입니다. 주민등록증 인식 여부는 문서에 명시돼 있지 않으므로 **여권 사용을 권장**합니다(DevEx 실명과 일치시키기 쉬움).

### 1-3. 실명 일관성
- DevEx 신청서에는 **법적 실명만** 써야 하며, 별명·가족·친구 이름 등은 자격 박탈이나 심사 지연 사유입니다([DevEx 신청](https://create.roblox.com/docs/production/monetization/developer-exchange#submit-a-devex-request)).
- 이름 불일치로 거절되면 재신청하지 말고 Support 양식으로 문의해야 하며, 신분증 인증 절차를 거치게 될 가능성이 큽니다(같은 문서 FAQ).
- 결론: **수익을 받을 계정 = 제환님 본인 실명 성인 계정**. 자녀 계정이나 가족 명의로 게임을 소유하지 않습니다.

---

## 2. Studio와 Rojo 연결

### 2-1. 선택지
- **Script Sync**(Studio 내장): 스크립트만 로컬 파일과 동기화. 나머지는 Studio에서 작업할 때 적합([Script Sync](https://create.roblox.com/docs/scripting/sync)).
- **Rojo**(서드파티): 파일 시스템을 기준으로 프로젝트 전체를 버전 관리할 때 적합. 로컬 서버가 Studio 플러그인과 통신해 동기화([External tools](https://create.roblox.com/docs/projects/external-tools)).
- 게임 100개를 템플릿으로 찍어내려면 Git으로 전체를 관리해야 하므로 **Rojo 권장**(근거: 위 Script Sync 문서가 "프로젝트 전체를 버전 관리하려면 Rojo 같은 서드파티 도구가 더 낫다"고 안내).

### 2-2. 설치
1. 툴체인 관리자 **Rokit** 설치 후 프로젝트 폴더에서:
   ```bash
   rokit add rojo-rbx/rojo
   rokit install
   ```
   ([Rojo 설치](https://rojo.space/docs/getting-started/installation/), [External tools – Rokit](https://create.roblox.com/docs/projects/external-tools#install-rojo-with-rokit))
2. Studio 플러그인 설치: `rojo plugin install` (또는 GitHub Releases의 `.rbxm`, 또는 Roblox 사이트의 Rojo 플러그인 페이지) ([Rojo 설치](https://rojo.space/docs/getting-started/installation/)).
3. VS Code를 쓰면 Rojo 확장도 있지만, 이 확장은 `rojo`를 PATH에 추가하지 않으므로 CLI는 따로 설치해야 합니다(같은 문서).

### 2-3. 새 프로젝트와 연결
```bash
rojo init my-new-game        # 프로젝트 생성
rojo build -o build.rbxlx    # 플레이스 파일 생성 → Studio로 열기
rojo serve                   # 동기화 서버 (기본 localhost:34872)
```
Studio의 Rojo 플러그인에서 **Connect**를 누르면 로컬 파일 변경이 Studio에 반영됩니다([Rojo: Creating a New Game](https://rojo.space/docs/getting-started/new-game/)).

### 2-4. 버전 고정
- 팀원끼리 Rojo 버전이 달라지는 위험 때문에 `rokit.toml`에 버전을 고정하라고 개발자 문서가 권장합니다(예시: `rojo = "rojo-rbx/rojo@7.6.1"`) ([External tools](https://create.roblox.com/docs/projects/external-tools#install-rojo-with-rokit)).

---

## 3. Publish to Roblox (첫 업로드)

1. Studio 좌상단 **File → Publish** → **Game details** 창.
2. 아이콘·썸네일 업로드, 이름, 장르(필수)/서브장르(선택), 설명 입력 → **Save**. 클라우드에 고유 `UniverseID`로 저장됩니다.
3. 이 시점의 게임은 **본인, Edit 권한자, 권한 있는 그룹 멤버만** 접근 가능(=비공개)합니다.
([게임 퍼블리시](https://create.roblox.com/docs/production/publishing/publish-games-and-places#publish-games))

이름·설명 주의: 단어 반복·무관한 키워드 나열은 노출 강등 사유가 될 수 있습니다(같은 문서 "Metadata best practices"). 다른 게임 이름(타사 IP)을 키워드로 넣는 예시가 잘못된 예로 명시돼 있습니다.

---

## 4. 비공개 테스트 (친구·가족만 접근)

### 4-1. 얼리 테스터 초대
- **File → Invite early testers** → 최대 **10명**의 비슷한 연령대 친구 또는 Trusted Friends 선택 → **Invite**.
- 나이 확인을 안 했다면 이때 나이 확인을 요구받습니다.
- 관리: Studio 우상단 **Manage Collaborators**에서 추가/삭제.
- 테스터 화면에는 "프리뷰" 워터마크가 표시되고, Community Standards와 신고 도구는 그대로 적용됩니다.
([얼리 테스터](https://create.roblox.com/docs/production/publishing/publish-games-and-places#invite-early-testers))

### 4-2. 초대 가능한 나이 범위 (같은 문서 표)

| 내 나이 | 일반 친구로 초대 가능 | Trusted Friends로 초대 가능 |
|---|---|---|
| 9세 미만 | 불가 | 불가 |
| 9–12 | 9–15 (+ 부모 승인 시 9세 미만) | 모든 연령, 9세 미만은 부모 승인 |
| 13–15 | 9–17 | 모든 연령, 9세 미만은 부모 승인 |
| 16–17 | 13+ | 모든 연령, 9세 미만은 부모 승인 |
| 18+ | **16+** | 모든 연령, 9세 미만은 부모 승인 |

→ **제환님(18+)이 자녀를 테스터로 넣으려면 자녀 계정과 "Trusted Friends"가 되어야** 합니다([Trusted friends 도움말](https://en.help.roblox.com/hc/en-us/articles/37725513985812-Unlocking-trusted-friends)).

### 4-3. 공개 범위 세부 설정 (Creator Hub)
Creator Dashboard → 게임 → **Publish settings → Manage Audience → Manage access**
- Playtest 탭: Early testers(항상 켜짐), Playtesters(켜면 Edit/Playtest 권한자 + 얼리 테스터만)
- Public 탭: **Friends**(켜면 친구 + Playtest 탭 인원만)
- 공개 게임이어도 **Exclude from recommendations**로 추천 노출을 끌 수 있음
([Target audience](https://create.roblox.com/docs/production/publishing/publish-games-and-places#target-audience))

---

## 5. 연령 등급 설문 (Maturity & Compliance Questionnaire)

- 위치: Creator Dashboard → 게임 → **Publish settings → Content rating** → Start ([Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity#generate-labels)).
- 설문 정보가 없으면 Roblox가 **모든 플레이어에 대해 플레이를 자동 제한**합니다(같은 문서).
- 답변 기준: 게임에서 만날 수 있는 **가장 성숙한/극단적인 콘텐츠** 기준으로 답할 것. 부정확하면 게임·계정 제재 대상.
- 라벨별 접근(같은 문서 "Content labels"):
  - Minimal / Mild → Roblox Kids(5–8), Select(9–15) 대상 가능
  - Moderate → Select(9–15), 일반(16+)
  - Content May Vary → 나이 확인된 16+만
  - Restricted → 나이 인증된 18+만. **한국에서 생성되었거나 한국에 있는 플레이어는 Restricted 게임을 플레이할 수 없음**
- 업데이트로 답변이 바뀌면 반드시 재제출해야 합니다.
- StarRoad 기본 방침(제안): 가족 친화 게임으로 **설문 전체를 작성해 Minimal 또는 Mild** 를 목표로 합니다. 그래야 16세 미만에게도 열 수 있습니다.

---

## 6. 공개 전환 (Release)

1. **File → Publish** → 테스터 초대 여부 선택 후 **Continue** → 설문 첫 질문(연령 제한 콘텐츠 포함 여부).
2. "No" → Content May Vary 라벨로 **16+에게만** 공개. "Yes" → 설문 전체 작성 후 라벨에 따라 16+ 또는 18+.
3. 16세 미만까지 열려면 Creator Hub에서 설문 **전체** 작성 + 아래 요건.
([게임 출시](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-games))

### 6-1. 16세 미만(Kids·Select) 공개 요건
| 요건 | 내용 |
|---|---|
| 계정 | 정상 상태, 18+는 정부 신분증 인증, 2FA |
| 비용 | Roblox Plus/Premium **2개월 연속** 구독 **또는** 게임당 환불형 퍼블리싱 수수료 **1,000 Robux** |
| 평가 | 16+ 대상 시범 공개 → 60일 안에 "높은 참여도 플레이어"의 **고유 플레이 250회** 달성 + 안전 검토 |
| 등급 | Minimal / Mild / Moderate |
| 빠른 심사(선택) | 게임당 환불형 **50,000 Robux**, 48시간 검토 |

출처: [Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select), [Optional fees](https://create.roblox.com/docs/production/publishing/publish-games-and-places#optional-fees)

- "높은 참여도 플레이어"는 계정 연차, 해당 게임 플레이 시간, 최근 60일 내 Roblox 어디서든 구매 이력 등을 기준으로 판단합니다(같은 문서 FAQ). **가족·지인 계정으로 채우는 방식은 통하지 않는다고 보는 것이 안전**합니다.
- 퍼블리싱 수수료는 25명의 높은 참여도 플레이어를 60일간 유지하면 환불, 커뮤니티 기준 위반으로 영구 제재되면 환불 불가([Publishing fee](https://create.roblox.com/docs/production/publishing/publish-games-and-places#publishing-fee)). Kids and Select 문서 FAQ에는 "자격을 얻은 뒤 90일 후 자동 환불, 자격을 못 얻어도 최초 결제 후 90일 후 환불"로도 적혀 있어 두 문서 표현이 다릅니다. 실제 결제 전에 Creator Hub 화면 문구를 확인하세요.
- 구독 요건은 **새 게임 출시·업데이트 시점**에만 확인되며, 구독이 끊겨도 이미 공개된 게임은 유지됩니다(같은 문서 FAQ).

---

## 7. 게임 패스·개발자 상품 만들기

공통 전제: 게임이 퍼블리시되어 접근 가능한 상태여야 합니다.

### 7-1. 게임 패스 (1회 구매: VIP, 영구 능력 등)
Creations → 게임 → **Monetization → Passes → Create pass** → 아이콘(512×512 이하, 원형 잘림 주의, jpg/png/bmp) → 이름·설명 → 카테고리 → **Create pass**
([Passes](https://create.roblox.com/docs/production/monetization/passes#create-a-pass))
- 2026-05-30부터 다른 게임의 패스를 파는 "크로스 게임 판매"는 비활성화되었습니다(같은 문서).
- Buy Robux 페이지 노출(선택) 시 가격은 49 Robux 초과 801 Robux 미만이어야 합니다(같은 문서 "Promote passes").

### 7-2. 개발자 상품 (반복 구매: 재화, 포션 등)
Creations → 게임 → **Monetization → Developer Products → Create developer product** → 아이콘 → 이름·설명 → 카테고리 → 가격(**최소 1, 최대 10억 Robux**) → **Save Changes**
([Developer Products](https://create.roblox.com/docs/production/monetization/developer-products#create-a-developer-product))
- 판매 전 **`MarketplaceService.ProcessReceipt`** 로 영수증을 검증하고 아이템 지급 후 응답해야 합니다(같은 문서 "Sell a developer product"). 템플릿 공통 모듈로 만들어 두어야 할 1순위 코드입니다.

### 7-3. 기타 수익원 (참고)
- 구독(Subscriptions): Robux 가격 구독은 매월 70%, 현지 통화 구독은 첫 달 70%·둘째 달부터 100% ([Subscriptions](https://create.roblox.com/docs/production/monetization/subscriptions)).
- 유료 비공개 서버: 월 Robux 요금. 가격 변경 시 기존 구독 전부 취소됨 ([Private servers](https://create.roblox.com/docs/production/monetization/private-servers)).
- Roblox Plus: Plus 가입 유도 시 신규 구독자당 최대 750 Robux, 유료 비공개 서버 체류 시 구독자당 최대 100 Robux ([Roblox Plus](https://create.roblox.com/docs/production/monetization/roblox-plus)).

---

## 8. Premium Payouts → Creator Rewards

- **Premium Payouts(Engagement-Based Payouts)는 2025-07-24부로 폐지**되고 Creator Rewards로 대체되었습니다([Engagement-based payouts](https://create.roblox.com/docs/production/monetization/engagement-based-payouts)).
- Creator Rewards ([Creator Rewards](https://create.roblox.com/docs/creator-rewards)):
  - **Daily Engagement**: "Active Spender"(최근 60일 내 9.99 USD 이상 구매)가 그날 처음 실행한 3개 게임 중 하나에서 10분 이상 플레이하면 **하루 5 Robux**.
  - **Audience Expansion**: 신규/복귀 유저를 공유 링크·직접 링크·검색으로 데려오면, 그 유저의 첫 60일간 플랫폼 내 구매 중 **첫 100 USD의 35%**. 단 게임이 그 이후 60일간 **평균 DAU 100 이상**을 유지해야 함.

---

## 9. DevEx (Robux → 현금)

### 9-1. 조건 ([DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange#eligibility-requirements))
- 13세 이상
- Earned Robux **30,000 이상**
- 인증된 이메일
- 유효한 DevEx 포털 계정
- W-9(미국인) 또는 **W-8(비미국인)** 제출
- Terms of Use·Community Standards 준수

Earned Robux에 **포함되지 않는 것**: 직접 구매한 Robux, 구독 지급 Robux, 아이템 트레이드·재판매, Robux 송금으로 받은 것, 기프트카드, **실제 유저 방문 없는 템플릿 게임에서 판 패스**, 제재된 콘텐츠 수익(같은 문서). → 대량 템플릿 전략에서 반드시 기억할 항목입니다.

### 9-2. 신청 절차
1. Creator Hub → **Finances** → 우상단 **Cash Out** → 양식 작성(실명) → **Cash Out**.
2. 첫 신청이 승인되면 `no-reply@roblox.com`에서 DevEx 포털(Tipalti) 가입 메일이 옵니다. **1주일 안에** 지급 수단과 세금 양식을 등록하지 않으면 자동 거절·환불.
3. 처리 기간(추정치): 첫 신청 약 **10영업일**, 이후 약 **5영업일**, 은행 입금 시간 별도.
4. 완료된 DevEx는 **달력 기준 월 1회**.
([DevEx 신청](https://create.roblox.com/docs/production/monetization/developer-exchange#submit-a-devex-request))

### 9-3. 세금 서류 (W-8BEN) — **마감 임박**
([DevEx 세금 정보](https://create.roblox.com/docs/production/monetization/tax-information))
- **2026-11-01부터 DevEx 지급액은 로열티로 분류**됩니다. 세금 서류 관리 위치가 Tipalti에서 **Creator Hub → Finances → Taxes** 로 이동합니다(지급은 계속 Tipalti).
- 비미국 개인은 Taxes 페이지에서 정보를 입력하면 **Form W-8BEN** 이 생성됩니다. 필요한 정보: 법적 이름, 국적, 영구 주소, (미국 TIN 및/또는) **외국 TIN**, 생년월일.
- 조세조약 감면을 받으려면 W-8이 완전해야 하고, **TIN 포함**, **국적 국가 = 영구 주소 국가** 여야 합니다.
- 원천징수:
  - **2026-10-31까지 유효한 정보를 내지 않으면 지급액 전체에 24% 예비 원천징수**가 적용될 수 있음.
  - 유효한 정보가 있으면 **미국 플레이어 구매분(미국 원천 소득)에 대해서만 0~30%** 원천징수(거주국·조약 적용 여부에 따라).
  - 원천징수는 수수료가 아니라 미리 낸 소득세이며, 연말에 비미국인에게 **Form 1042-S** 가 발급됩니다.
- **한국 거주자 조약 세율**: 한미 조세조약 제14조(사용료)는 일반 사용료 15% 상한, 저작권 등은 10% 상한으로 2차 자료들이 정리하고 있습니다([Yale 조약 세율표](https://your.yale.edu/sites/default/files/income_tax_treaties_for_royalty.pdf), [한미 조약 해설(IRS 게시)](https://www.stayexempt.irs.gov/pub/irs-trty/koreatech.pdf), [IRS 조세조약 A–Z](https://www.irs.gov/businesses/international-businesses/united-states-income-tax-treaties-a-to-z)). **DevEx 로열티가 어느 항목(10% 또는 15%)에 해당하는지는 Roblox 문서에 없습니다.** Taxes 페이지가 보여주는 세율을 그대로 확인하고, 필요하면 세무사에게 확인하세요.
- **한국 쪽 신고**: 한국 거주자는 해외 소득도 다음 해 5월 종합소득세 신고 대상이며, 미국에서 원천징수된 세금은 외국납부세액공제 대상이 될 수 있습니다. 2026년 5월 신고 기한은 5월 31일(성실신고확인 대상자 6월 30일)이었습니다([국세청 보도 관련 기사, 비즈워치](https://news.bizwatch.co.kr/article/market/2026/04/30/0023), [택스워치](https://www.taxwatch.co.kr/article/tax/2026/04/24/0001)). 개인 사정에 따른 판단은 세무사 확인이 필요합니다.
- 피싱 주의: 세금 서류는 이메일로 보내지 말고 Creator Hub에서만 제출(같은 문서).

---

## 10. 수수료와 실제 수령액 계산

### 10-1. 기본 계산식
- 게임 패스·개발자 상품: 플레이어가 쓴 Robux의 **70% 수령**, 30%는 마켓플레이스 수수료([Monetization 시작 가이드](https://create.roblox.com/docs/get-started/monetization)).
- DevEx: Earned Robux × **0.0038 USD** ([DevEx 환율](https://create.roblox.com/docs/production/monetization/developer-exchange#what-is-the-exchange-rate)).
- Roblox Plus 할인(10~20%)은 Roblox가 부담하므로 크리에이터 수령액은 줄지 않음([Roblox Plus](https://create.roblox.com/docs/production/monetization/roblox-plus)).

```
수령 USD = (판매 Robux × 0.70) × 0.0038 − 미국 원천징수(미국 플레이어 몫 × 조약세율)
```

### 10-2. 예시 (위 출처 숫자만 사용)
| 항목 | 계산 | 결과 |
|---|---|---|
| 100 Robux 패스 1개 판매 | 100 × 0.70 | 70 Earned Robux |
| 70 Earned Robux의 DevEx 가치 | 70 × 0.0038 | 0.266 USD |
| DevEx 최소 신청액 | 30,000 × 0.0038 | **114 USD** (문서 명시값과 일치) |
| 30,000 Earned Robux를 모으려면 플레이어 지출 | 30,000 ÷ 0.70 | 약 42,858 Robux |
| = 100 Robux 패스 판매 개수 | 42,858 ÷ 100 | 약 429개 |

- 미국 원천징수 예시: 114 USD 중 미국 플레이어 몫이 *m*, 적용 조약세율이 *t* 이면 원천징수 = 114 × *m* × *t*. (*m*은 Taxes 페이지·1042-S에서 확인, *t*는 위 9-3 참고.)
- 미국 18+ 인증 플레이어의 특정 구매에는 **0.0054** 환율이 적용될 수 있으나, R15 전용 등 조건이 있습니다([U.S. 18+ rate](https://create.roblox.com/docs/production/monetization/18-plus-devex-rate)). 첫 30일 계획에서는 계산에 넣지 않습니다.
- 은행·Tipalti 송금 수수료와 원화 환전 비용은 Roblox 문서에 숫자가 없어 넣지 않았습니다. 첫 지급 후 실측해서 기록하세요.

---

## 11. 13세 미만 자녀 계정으로 테스트할 때 주의점

| 주의점 | 근거 |
|---|---|
| 18+ 부모는 16세 이상만 "일반 친구" 테스터로 초대 가능 → 자녀는 **Trusted Friends**로 연결해야 초대 가능. 9세 미만은 **부모 승인** 필요 | [얼리 테스터 표](https://create.roblox.com/docs/production/publishing/publish-games-and-places#invite-early-testers) |
| 16세 미만 테스터는 **부모가 허용한 등급보다 높은 게임**은 프리뷰 불가. 18세 미만은 Restricted 불가 | 같은 문서 경고 |
| 공개 후 Content May Vary 라벨이면 **16+에게만** 노출 → 자녀는 일반 경로로 못 들어감. 얼리 테스터 경로는 항상 켜져 있음 | [Target audience](https://create.roblox.com/docs/production/publishing/publish-games-and-places#target-audience) |
| 5–8세(Roblox Kids)는 Minimal/Mild만, 채팅 기본 꺼짐. 부모가 **Approved Experience** 로 특정 게임을 수동 허용 가능(Restricted 제외) | [Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) |
| 자녀의 테스트 플레이·구매는 "높은 참여도 플레이어" 평가나 실제 유저 수익으로 간주된다는 보장이 없음. 가족 계정으로 매출·방문을 부풀리는 행위는 DevEx 거절 사유(사용자 악용·부정 활동)와 충돌할 수 있음 | [DevEx 거절 사유](https://create.roblox.com/docs/production/monetization/developer-exchange#frequently-asked-questions), [Kids and Select FAQ](https://create.roblox.com/docs/production/publishing/kids-and-select#frequently-asked-questions) |
| 자녀 계정에 게임 소유·수익을 두지 말 것: DevEx는 13세 이상, 실명 일치 필수 | [DevEx 자격](https://create.roblox.com/docs/production/monetization/developer-exchange#eligibility-requirements) |
| 자녀가 Studio 공동작업자로 들어가면, Restricted 라벨 게임에서는 18+ 인증자 외 공동작업 세션에서 제거됨 | [Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity#generate-labels) |
| 개발 중 `Player:IsVerified()` 등으로 테스트 계정을 구분할 수 있음 | [계정 인증 – 스크립트](https://create.roblox.com/docs/production/publishing/account-verification#check-verification-status-by-script) |
| 부모 계정 연결·지출·시간 관리는 Roblox 보호자 기능으로 | [Parental controls](https://about.roblox.com/parental-controls) |

---

## 12. 단계별 체크리스트와 소요 시간

소요 시간 칸은 **문서에 명시된 값만** 적었습니다. "문서 없음"은 직접 측정해 기록하세요.

| # | 단계 | 담당 | 문서상 소요 시간 | 출처 |
|---|---|---|---|---|
| 1 | Roblox 성인 계정 생성(본인 실명 기준으로 운영) | 제환님 | 공개 요건상 계정 **2일 이상** 경과 필요 | [출시 요건](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-requirements) |
| 2 | 이메일 인증 → 2SV 켜기 | 제환님 | 문서 없음 | [2SV 도움말](https://en.help.roblox.com/hc/articles/212459863) |
| 3 | 여권으로 신분증 인증 | 제환님 | "몇 분" | [계정 인증](https://create.roblox.com/docs/production/publishing/account-verification) |
| 4 | Creator Hub → Finances → Taxes에서 W-8BEN 정보 입력(외국 TIN 포함) | 제환님 | **마감 2026-10-31** | [세금 정보](https://create.roblox.com/docs/production/monetization/tax-information#key-dates) |
| 5 | Rokit·Rojo 설치, 템플릿 저장소 연결 | 개발팀 | 문서 없음 | [Rojo 설치](https://rojo.space/docs/getting-started/installation/) |
| 6 | File → Publish (비공개 업로드) | 개발팀 | 문서 없음 | [Publish](https://create.roblox.com/docs/production/publishing/publish-games-and-places#publish-games) |
| 7 | 얼리 테스터(가족·친구) 최대 10명 초대 | 제환님 | 문서 없음 | [Early testers](https://create.roblox.com/docs/production/publishing/publish-games-and-places#invite-early-testers) |
| 8 | 연령 등급 설문 전체 작성(목표 Minimal/Mild) | 제환님 | 문서 없음 | [Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity) |
| 9 | 게임 패스·개발자 상품 생성 + ProcessReceipt 검증 | 개발팀 | 문서 없음 | [Passes](https://create.roblox.com/docs/production/monetization/passes), [Dev Products](https://create.roblox.com/docs/production/monetization/developer-products) |
| 10 | 16+ 공개 | 제환님 | 하루 신규 출시 **5개** 한도 | [Release](https://create.roblox.com/docs/production/publishing/publish-games-and-places#release-games) |
| 11 | (선택) Plus/Premium 구독 시작 또는 1,000 Robux 수수료 → 전체 연령 평가 | 제환님 | 구독 **2개월 연속**, 평가 창 **60일**, 고유 플레이 **250회** | [Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) |
| 12 | Earned Robux 30,000 도달 후 Cash Out | 제환님 | Tipalti 등록 **1주 내**, 처리 첫 회 약 **10영업일** | [DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange) |
| 13 | 다음 해 5월 종합소득세 신고(외국납부세액공제 검토) | 제환님+세무사 | 5월 31일 기한(2026년 기준) | 9-3 참고 |
