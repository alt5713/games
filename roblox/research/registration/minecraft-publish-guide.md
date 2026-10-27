# 마인크래프트 수익화 경로 비교 (한국 거주 개인 기준)

> StarRoad 게임개발센터 조사 작업 2 · 작성일 2026-10-27
> 조사 환경 제약: 이 작업 환경에서는 minecraft.net, help.minecraft.net, modrinth.com, curseforge.com에 직접 접속이 차단되어 있었습니다. 그래서
> (1) Modrinth는 GitHub에 공개된 사이트 소스(https://github.com/modrinth/code, `apps/frontend/src/pages/legal/cmp-info.vue`)에서 원문을 확인했고,
> (2) minecraft.net·CurseForge는 검색 결과에 노출된 해당 페이지 내용으로 확인했습니다.
> 검색 요약으로만 확인한 내용은 **[검색 확인]** 으로 표시했습니다. 행동하기 전에 링크를 직접 열어 재확인하세요.
> 마인크래프트·Mojang·Microsoft의 이름·로고·자산은 그들의 IP입니다. 아래 모든 경로는 그들의 이용 규칙 안에서만 가능하며, StarRoad는 다른 회사의 IP(캐릭터·브랜드 등)를 쓰지 않습니다.

---

## 1. 경로 요약

| 경로 | 에디션 | 돈이 들어오는 방식 | 한국 개인이 지금 바로? |
|---|---|---|---|
| Minecraft Marketplace 파트너 | Bedrock | 마켓플레이스 판매 수익 배분 | **사실상 어려움** (아래 2장) |
| Modrinth 리워드 | 주로 Java(모드·리소스팩·모드팩 등) | 사이트 광고 수익 배분 | **가능** |
| CurseForge 리워드 | Java/Bedrock 프로젝트 | 리워드 포인트 → 현금 | **가능** |
| 자체 서버 운영 | Java/Bedrock | 접속료·치장 아이템 판매 | **가능**, 단 EULA·이용 가이드라인 범위 내 |
| 맵·애드온 직접 판매 | 둘 다 | 판매 | **제한적** (아래 5장) |

---

## 2. Minecraft Marketplace 파트너 (Bedrock)

- 신청 페이지: https://www.minecraft.net/en-us/partner
- 페이지에 적힌 기준 **[검색 확인]**: 커뮤니티에 이미 공유한 **독창적이고 품질 높은 포트폴리오**, 마인크래프트에 대한 애정, 계속 새 아이디어를 만들 의지, **비즈니스 마인드**. 파트너는 "사업체처럼 운영"하고 키 아트·스크린샷·트레일러·설명을 제출해야 한다고 안내([Partner Program](https://www.minecraft.net/en-us/partner)).
- **개인 가능 여부**: minecraft.net 페이지 자체에서 "등록된 사업자여야 한다"는 문구는 이번 조사에서 확인하지 못했습니다. 다만 여러 제3자 자료가 "Microsoft·Mojang과 정식 파트너 계약을 맺으려면 등록된 사업체여야 하고 사업·세무 정보를 제출한다"고 전합니다([Noxcrew 도움말](https://noxcrew.com/help/minecraft-marketplace-community-creators), [Minecraft Bedrock Archive 위키](https://minecraftbedrock-archive.fandom.com/wiki/Marketplace)). 이는 1차 자료가 아니므로 **신청 양식에서 직접 확인** 필요.
- 개인 창작자의 현실적 우회로: 기존 파트너 스튜디오에 외주·협업으로 참여하는 길이 있다고 제3자 자료가 안내합니다([Noxcrew 도움말](https://noxcrew.com/help/minecraft-marketplace-community-creators)).
- 수익 배분율·최소 지급액: 제3자 블로그에 숫자가 돌지만 **1차 출처를 찾지 못해 이 문서에는 적지 않습니다**(작성 규칙: 출처 없는 숫자 금지).
- 제작 기술 문서는 공개돼 있음: 월드 템플릿(마켓플레이스 월드의 일반적 형태)·애드온 제작법은 Microsoft Learn 마인크래프트 크리에이터 문서에 있습니다([Create a World Template](https://learn.microsoft.com/en-us/minecraft/creator/documents/createaworldtemplate), [Getting Started](https://learn.microsoft.com/en-us/minecraft/creator/documents/gettingstarted)).

**판단**: 지금 당장 개인으로는 진입이 어렵습니다. 사업자 등록(개인사업자 포함) 여부가 신청 조건과 맞는지 먼저 확인해야 하며, 포트폴리오가 선행 조건입니다.

---

## 3. Modrinth 리워드 프로그램

출처: Modrinth "Rewards Program Information"(최종 수정 2025-02-20) — [modrinth.com/legal/cmp-info](https://modrinth.com/legal/cmp-info), 원문 소스 [GitHub](https://github.com/modrinth/code/blob/main/apps/frontend/src/pages/legal/cmp-info.vue)

- 웹사이트·앱 전체 광고 수익을 **크리에이터 75% / Modrinth 25%** 로 나눔.
- 분배 기준: 프로젝트의 **페이지 조회 + 앱 내 다운로드** 각 1포인트. 사용자 프로필 조회는 제외. 매일 포인트 비율대로 분배.
- 가입 절차 없음: 업로드하면 자동 적립. **출금하려면 결제 정보 등록** 필요.
- 출금: PayPal, Venmo, 기프트카드. 출금 수수료 있음(대시보드에서 확인).
- 지급 시점: 광고사로부터 **NET 60** 기준으로 받기 때문에, 각 월 말일로부터 60일 후 출금 가능.
- 봇 조회·다운로드는 제거되며 적발 시 영구 정지.

**판단**: 한국 개인이 **오늘 바로 시작 가능**. 출금 수단 중 한국에서 쓸 수 있는 것은 PayPal 계정으로 직접 확인할 것(Venmo의 한국 사용 가능 여부는 이번 조사에서 확인하지 않음).

---

## 4. CurseForge 리워드 프로그램

- 참여: 프로필의 Rewards Program 설정에서 옵트인하고 약관 동의. **프로젝트 소유자가 가입돼 있지 않으면 그 프로젝트는 포인트가 생기지 않음** **[검색 확인]** ([How to Join and Redeem Rewards](https://support.curseforge.com/support/solutions/articles/9000197709-how-to-join-and-redeem-rewards), [Reward Program FAQ](https://support.curseforge.com/support/solutions/articles/9000197902-reward-program-faq)).
- 포인트 계산: CurseForge 앱·웹에서의 인기도 기반. "다운로드 X회 = Y포인트" 같은 고정 환산은 없고, 내부 인기도 기준선이 있으며 순위는 볼 수 없음 **[검색 확인]** ([Reward Program FAQ](https://support.curseforge.com/support/solutions/articles/9000197902-reward-program-faq)).
- 포인트 가치: **1포인트 = 0.05 USD**, 적립 후 **3년간 유효** **[검색 확인]** (같은 FAQ).
- 현금 인출: 약관에 현금 인출 최소 포인트 기준이 있으나 검색 요약에서 문장이 잘려 정확한 값을 확인하지 못함 → [Rewards Program Terms of Service](https://support.curseforge.com/support/solutions/articles/9000197898-rewards-program-terms-of-service) 직접 확인 필요.
- 인출 시 **2FA 필수**, 지급 대행 Tremendous(PayPal 등 선택지) **[검색 확인]** ([CurseForge 블로그: Tremendous](https://blog.curseforge.com/introducing-tremendous-a-game-changing-payout-solution-for-curseforge-authors/)).
- 서버 제휴 프로그램: 제휴 링크로 서버가 구매되면 포인트 적립. 당시 기준 마인크래프트 모드팩만 지원 **[검색 확인]** ([Server Affiliation Program FAQ](https://support.curseforge.com/support/solutions/articles/9000240602-curseforge-server-affiliation-program-faq)).

**판단**: 한국 개인이 **바로 가능**. Modrinth와 같은 프로젝트를 양쪽에 올려 병행하는 것이 일반적인 방식입니다(두 사이트 모두 독점 조건은 이번 조사에서 확인되지 않음).

---

## 5. 자체 서버 운영 규칙 (EULA·이용 가이드라인)

1차 자료: [Minecraft EULA](https://www.minecraft.net/en-us/eula), [Minecraft Usage Guidelines](https://www.minecraft.net/en-us/usage-guidelines)

- 이용 가이드라인은 **직접 운영하는 서버도 "상업적 이용"에 해당**한다고 정의합니다(돈을 받든 안 받든) **[검색 확인]** ([Usage Guidelines](https://www.minecraft.net/en-us/usage-guidelines)).
- 서버 호스팅은 허용되며, **가이드라인을 지키는 한 접속료를 받을 수 있다**는 취지의 문구가 인용됩니다 **[검색 확인]** ([GameServerKings 정리](https://www.gameserverkings.com/knowledge-base/minecraft/monetising-your-server/), [Hypixel 포럼에 옮겨진 서버 가이드라인](https://hypixel.net/threads/minecraft-commercial-usage-guidelines-servers-and-hosting.3181524/)).
- 판매 가능 범위(여러 출처의 공통 해석):
  - **치장(코스메틱)** 아이템·랭크 판매: 가능. 단 **망토(Cape)** 는 예외로 판매 불가라는 해석이 다수.
  - **경쟁 우위를 주거나 다른 플레이어 경험을 해치는 게임플레이 이점**: 불가(이른바 pay-to-win 금지).
  - 서버 전체가 혜택을 받는 구매(모두가 쓰는 부스트 등)는 허용된다는 해석이 있음.
  - 출처: [Hypixel 포럼 사본](https://hypixel.net/threads/minecraft-commercial-usage-guidelines-servers-and-hosting.3181524/), [mc-node 정리](https://mc-node.net/blog/en/minecraft-server-monetization-eula-rules/), [Playerlands 정리](https://playerlands.com/blog/minecraft-eula-compliance-guide/)
- 상업 제품에는 **Mojang·Microsoft가 승인하거나 관련된 제품이 아니라는 고지문**을 눈에 띄게 넣어야 한다는 요건이 인용됩니다 **[검색 확인]** ([ConductAtlas 요약](https://conductatlas.com/platform/minecraft/minecraft-usage-guidelines/)).
- 가이드라인은 수시로 바뀌며 Mojang이 예고 없이 허용을 철회할 수 있다고 명시돼 있다는 인용이 있습니다 **[검색 확인]**. → 서버 결제 기능을 열기 직전에 원문을 다시 읽을 것.

**판단**: 한국 개인이 **지금 가능**. 단 서버 비용·결제 시스템·고객 지원·아동 이용자 보호가 따라오므로 첫 30일 계획에는 넣지 않는 것을 권장(monetization-plan.md 참고).

---

## 6. 맵·애드온·모드 판매 가능 범위

- **모드**: EULA는 직접 만든 모드는 본인 것이지만 **판매하거나 그것으로 돈을 벌려 해서는 안 된다**는 취지로 정리됩니다. 또한 게임의 수정본을 배포하는 것은 금지 **[검색 확인]** ([Minecraft EULA](https://www.minecraft.net/en-us/eula)).
  - 그래서 모드 수익은 판매가 아니라 **배포 플랫폼의 리워드(Modrinth·CurseForge)** 형태로 받는 것이 일반적입니다.
- **맵(월드)·애드온 직접 판매**: 제3자 자료끼리 해석이 갈립니다("직접 판매는 EULA 위반 소지" vs "게임 밸런스를 바꾸지 않으면 판매 가능"). Mojang 문서에서 명확한 허용 문구를 이번 조사에서 확인하지 못했습니다([33rdsquare 정리](https://33rdsquare.com/is-it-legal-to-sell-minecraft-maps/), [PlanetMinecraft 포럼](https://www.planetminecraft.com/forums/minecraft/modding/mod-selling-643667/)).
  - → **StarRoad 방침(제안): 맵·애드온을 개별 유료 판매하지 않는다.** 유료 판매는 Marketplace 파트너 경로로만.
- **Bedrock 애드온 무료 배포**: 가능. 행동 팩·리소스 팩 제작 방법은 Microsoft Learn 문서 참고([Behavior Pack](https://learn.microsoft.com/en-us/minecraft/creator/documents/behaviorpack)).

---

## 7. 지금 바로 할 수 있는 것 / 아닌 것

| 지금 바로 가능 | 준비 후 가능 | 하지 않음 |
|---|---|---|
| Modrinth에 무료 리소스팩·데이터팩·모드 업로드 (자동 리워드 적립) | Marketplace 파트너 신청 (사업자·포트폴리오 확인 후) | 모드·맵을 유료로 직접 판매 |
| CurseForge 리워드 옵트인 + 동일 프로젝트 업로드 | 자체 서버 + 치장 아이템 판매 (가이드라인 재확인 후) | 경쟁 우위를 파는 서버 상품 |
| Bedrock 애드온 무료 배포로 포트폴리오 만들기 | | 망토 판매, 다른 회사 IP 사용 |
| PayPal 계정 준비(두 플랫폼 인출 공통) | | 봇 다운로드·조회 |
