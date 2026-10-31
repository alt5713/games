--!strict
--[[
	Roblox Premium 혜택과 Premium Payouts 친화 훅 (품질 Phase 6).
	Premium Payouts 는 Premium 회원이 게임에서 보낸 시간에 따라 지급되므로, Premium 회원이 오래 머물고 싶게
	"편의·외형" 혜택만 준다. 생산량·재화·능력치는 주지 않는다(페이투윈 금지).
	  - 편의: 수집기 보관 한도 2배(Monetization/Config.PREMIUM_COLLECTOR_CAP_MULTIPLIER)
	  - 외형: Premium 오로라 무대 조명(Cosmetics/Catalog premium_aurora) + Premium 이름표(Cosmetics/Titles)
	가입 안내는 아이에게 부담이 되지 않게: 상점 안에서만, 튜토리얼이 끝난 뒤, 10분 이상 논 다음에, 세션당 한 번만 강조한다.
	구매 창(PromptPremiumPurchase)은 플레이어가 버튼을 눌렀을 때만 연다(자동으로 띄우지 않음).
]]

local Benefits = require(script.Parent.Benefits)

local Premium = {}

export type Perk = { kind: string, textKey: string } -- kind: "convenience" | "cosmetic"

Premium.PERKS = table.freeze({
	{ kind = "convenience", textKey = "premium.perk.cap" },
	{ kind = "cosmetic", textKey = "premium.perk.aurora" },
	{ kind = "cosmetic", textKey = "premium.perk.title" },
}) :: { Perk }

Premium.UPSELL_MIN_SECONDS = 10 * 60

Premium.collectorCapMultiplier = Benefits.collectorCapMultiplier

export type UpsellContext = {
	isPremium: boolean,
	tutorialDone: boolean,
	sessionSeconds: number,
	shownThisSession: boolean,
}

-- 상점의 Premium 줄을 강조할지 (팝업·자동 구매 창 없음)
function Premium.shouldHighlight(context: UpsellContext): boolean
	return not context.isPremium
		and context.tutorialDone
		and not context.shownThisSession
		and context.sessionSeconds >= Premium.UPSELL_MIN_SECONDS
end

return table.freeze(Premium)
