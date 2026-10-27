# StarRoad 게임개발센터 조사 작업 2 — 등록·출시·수익화

작성일 2026-10-27 · 브랜치 `feat/roblox-research-registration`

## 문서

| 파일 | 내용 |
|---|---|
| [roblox-publish-guide.md](./roblox-publish-guide.md) | 한국 거주 개인이 로블록스에 게임을 올리고 돈 받는 전 과정 (계정·인증, Rojo, 퍼블리시, 비공개 테스트, 등급 설문, 공개, 패스·상품, Creator Rewards, DevEx, W-8BEN, 수령액 계산, 13세 미만 자녀 테스트, 체크리스트) |
| [minecraft-publish-guide.md](./minecraft-publish-guide.md) | 마인크래프트 수익 경로 비교 (Marketplace 파트너, Modrinth·CurseForge 리워드, 서버 EULA, 맵·애드온 판매 범위) |
| [monetization-plan.md](./monetization-plan.md) | 두 플랫폼 비교표, 게임 100개용 템플릿 구조, 첫 30일 계획 |

## 핵심 요약

1. **주력은 로블록스.** 개인이 바로 게임 패스·개발자 상품을 팔 수 있고, 판매 Robux의 70%를 받으며, DevEx로 1 Earned Robux당 0.0038 USD로 바꿉니다(최소 30,000 = 114 USD). ([Monetization 시작 가이드](https://create.roblox.com/docs/get-started/monetization), [DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange))
2. **공개 규칙이 나이 기준으로 바뀌었습니다.** 기본 공개는 나이 확인된 16세 이상에게만 열립니다. 16세 미만까지 열려면 신분증 인증·2FA·구독(2개월) 또는 게임당 1,000 Robux 수수료·평가(60일 안에 고유 플레이 250회)가 필요합니다. ([Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select))
3. **Premium Payouts는 2025-07-24에 폐지**되고 Creator Rewards로 바뀌었습니다. ([Engagement-based payouts](https://create.roblox.com/docs/production/monetization/engagement-based-payouts))
4. **세금 마감이 4일 남았습니다.** 2026-11-01부터 DevEx가 로열티로 분류되고, 10-31까지 Creator Hub Taxes에 유효한 정보를 내지 않으면 24% 원천징수가 적용될 수 있습니다. ([DevEx 세금 정보](https://create.roblox.com/docs/production/monetization/tax-information))
5. **"100개 양산"은 로블록스가 직접 견제합니다.** 신규 출시는 하루 5개까지이고, 실제 방문 없는 템플릿 게임의 패스 수익은 DevEx로 바꿀 수 없습니다. 그래서 **장르 엔진 몇 개 × 콘텐츠 변주 + 성과 보고 고르는 웨이브 출시**를 권장합니다.
6. **마인크래프트는 보조 트랙.** Marketplace 파트너는 개인이 바로 들어가기 어렵고(사업체 요건이 있다는 제3자 자료 다수, 1차 확인 필요), 모드·맵 직접 판매는 EULA상 막혀 있거나 해석이 갈립니다. 지금 바로 되는 것은 Modrinth(광고 수익 75% 분배)·CurseForge 리워드에 무료 콘텐츠를 올리는 것입니다.

## 제환님이 직접 해야 할 일

본인 인증·법적 서명·결제가 필요해서 대신할 수 없는 일입니다. 위에서부터 급한 순서입니다.

- [ ] **(10/31까지)** Roblox 본인 계정에서 이메일 인증 → 2단계 인증 켜기 ([도움말](https://en.help.roblox.com/hc/articles/212459863))
- [ ] **(10/31까지)** 여권으로 신분증 인증: Settings → Account Info → Continue with ID ([계정 인증](https://create.roblox.com/docs/production/publishing/account-verification))
- [ ] **(10/31까지)** Creator Hub → Finances → **Taxes** 에서 비미국 개인으로 정보 입력 → W-8BEN 생성·전자서명. 한국 납세자번호(외국 TIN), 국적 = 영구 주소 국가(대한민국) 일치 확인, 조세조약 적용 신청 ([세금 정보](https://create.roblox.com/docs/production/monetization/tax-information#submit-your-tax-information))
- [ ] DevEx 로열티에 적용되는 한미 조약 세율(10% 또는 15%)과 한국 종합소득세·외국납부세액공제 처리를 세무사에게 확인
- [ ] 자녀 계정과 Trusted Friends 연결(얼리 테스터 초대용), 자녀 계정 보호자 설정 확인. 자녀 계정에는 게임 소유·수익을 두지 않음 ([Trusted friends](https://en.help.roblox.com/hc/en-us/articles/37725513985812-Unlocking-trusted-friends), [Parental controls](https://about.roblox.com/parental-controls))
- [ ] 각 게임의 연령 등급 설문 최종 제출(게임 내용에 대한 진술 책임은 계정 소유자에게 있음) ([Content maturity](https://create.roblox.com/docs/production/promotion/content-maturity))
- [ ] 16세 미만 확장 시 결정: Roblox Plus/Premium 2개월 구독 vs 게임당 1,000 Robux 수수료 ([Optional fees](https://create.roblox.com/docs/production/publishing/publish-games-and-places#optional-fees))
- [ ] 첫 Cash Out 승인 후 1주 안에 Tipalti(DevEx 포털)에 지급 계좌 등록 ([DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange#submit-a-devex-request))
- [ ] Minecraft 트랙: PayPal 계정 준비, CurseForge 리워드 옵트인(2FA 필요), Marketplace 파트너 신청 양식을 열어 사업자 요건 직접 확인 ([Partner Program](https://www.minecraft.net/en-us/partner))

## 셀프 리뷰 결과

점검 항목과 결과입니다.

| 점검 | 결과 |
|---|---|
| 모든 주장에 출처 URL | 각 단락·표 행에 출처를 달았습니다. create.roblox.com 링크는 모두 개발자 문서 원문 저장소의 실제 파일 경로와 대조해 존재를 확인했습니다. |
| 출처 없는 숫자 | 제거했습니다. Minecraft Marketplace 수익 배분율·최소 지급액, 송금·환전 수수료, 단계별 작업 시간처럼 1차 출처가 없는 숫자는 적지 않고 "문서 없음/직접 확인"으로 표시했습니다. |
| 금지 단어 | 세 문서와 이 README에서 금지 단어 검색 결과 0건입니다. |
| 남의 IP | 템플릿·계획 어디에도 타사 캐릭터·브랜드를 쓰지 않고, 자체 제작 에셋만 쓰도록 규칙으로 넣었습니다. |
| 최신성 | 2026-10-27 기준 개발자 문서 원문을 확인했습니다. 예전 블로그 글과 다른 점(16+ 기본 공개, Premium Payouts 폐지, DevEx 환율 0.0038, 11-01 로열티 분류, 하루 5개 제한)은 각 문서 상단에 표시했습니다. |

**남은 한계 (사람이 확인해야 함)**
- 이 작업 환경에서는 create.roblox.com·minecraft.net·modrinth.com·curseforge.com 직접 접속이 차단돼 있었습니다. Roblox·Rojo·Modrinth는 GitHub에 공개된 원문 소스로 확인했지만, **minecraft.net과 CurseForge 내용은 검색 결과로만 확인**했습니다(문서에 **[검색 확인]** 표시).
- Roblox 퍼블리싱 수수료 환불 조건이 두 개발자 문서에서 다르게 적혀 있습니다(25명·60일 vs 90일 후 자동 환불). 결제 직전에 화면 문구를 확인하세요.
- 신분증 인증에서 주민등록증 인식 여부는 문서에 없어 여권을 권장했습니다.
- 한미 조약상 DevEx 로열티 세율은 Roblox 문서에 없고, 10%/15% 수치는 2차 자료 기반입니다.
