--!strict
--[[
	수익화 설정 — 가격과 id 는 모두 예시 데이터다.
	실제 id 는 Creator Hub 에서 만든 뒤 채운다(0 = 아직 없음 → 구매 버튼이 "준비 중"으로 보임).

	원칙(근거 문서 6-2) — Game/MonetizationPolicy 가 코드로 검사한다(tests/monetization.spec)
	  - 파는 것은 외형(무기 빛·등불 불꽃·망토)과 저장 슬롯뿐이다.
	  - 능력치·물약 수·불씨·보스 건너뛰기·부활·불씨 보호를 팔지 않는다(tests/purchases.spec 이 검사).
	  - 유료 랜덤(상자·뽑기)이 없다. 개발자 상품은 플레이어가 고른 그 꾸미기 하나를 준다.
	  - 전투 HUD·보스 아레나·쓰러짐 화면에는 결제 버튼이 없다(상점은 등불 메뉴 안에서만).
	  - Premium Payouts 는 2025-07-24 에 끝나 Creator Rewards 로 바뀌었다. 그래도 Premium 회원 친화 훅(품질 Phase 6)을
	    둔다: Premium 전용 외형 1개(판매 안 함) + Premium 이 함께 쓰는 편의(외형 프리셋 — 지금은 꺼짐). PREMIUM 참고.
	  - 품질 Phase 6: VIP 외형 패스(외형만), 애매한 상품은 enabled = false 로만 두고 DECISIONS 에 이유를 적는다
	    (꺼진 상품은 상점·원격 목록에 안 나오고 구매 창도 안 뜬다).
	  - 뽑기는 게임 재화(불씨)로만: EMBER_WISH(기본 꺼짐). 로블록스(R$)로 불씨를 팔지 않으므로 유료 뽑기가 될 수 없다.
]]

export type PriceStatus = "example" | "final"

export type PassDef = {
	key: string,
	id: number,
	kind: "cosmetic" | "convenience", -- 외형 / 편의(전투·진행 이점 없음)
	name: string,
	desc: string,
	examplePriceRobux: number,
	priceStatus: PriceStatus, -- "example" 이면 화면에 "예시 가격"으로 보인다
	enabled: boolean?, -- false 면 상점·구매에서 빠진다(애매한 상품, DECISIONS 에 이유). nil = 켜짐
}

export type ProductDef = {
	key: string,
	id: number,
	name: string,
	desc: string,
	examplePriceRobux: number,
	priceStatus: PriceStatus,
	category: string, -- 주는 꾸미기 종류
	cosmetic: string, -- 주는 꾸미기 키(정해져 있음)
	enabled: boolean?,
}

export type PremiumDef = {
	enabled: boolean, -- Premium 회원 전용 외형(source = "premium")을 열지
	upsell: boolean, -- 상점에 Roblox Premium 가입 안내 버튼(PromptPremiumPurchase)을 보일지 — 아이 대상이라 기본 꺼짐
	convenience: string?, -- Premium 회원에게도 열어 줄 편의 패스 키(그 패스가 꺼져 있으면 같이 꺼짐)
}

export type WishDef = {
	enabled: boolean, -- 기본 꺼짐(소유자 결정)
	currency: "embers", -- 게임 재화만. 로블록스 결제와 연결하지 않는다
	cost: number, -- 한 번에 드는 불씨(예시 데이터)
	source: string, -- 뽑기에서만 나오는 외형의 source
}

local passes: { PassDef } = {
	{
		key = "weapon_skin_pack",
		id = 0,
		kind = "cosmetic",
		name = "무기 외형 팩",
		desc = "놋쇠·달빛·산호 검 외형 3종. 공격력은 그대로예요.",
		examplePriceRobux = 149,
		priceStatus = "example",
	},
	{
		key = "lantern_skin_pack",
		id = 0,
		kind = "cosmetic",
		name = "등불 외형 팩",
		desc = "허리 등불 불꽃 색 3종(박하·보라·장미). 밝기와 효과는 그대로예요.",
		examplePriceRobux = 99,
		priceStatus = "example",
	},
	{
		key = "extra_save_slots",
		id = 0,
		kind = "convenience",
		name = "추가 저장 슬롯",
		desc = "등불지기를 2명 더 만들어 처음부터 따로 키울 수 있어요(슬롯 3개).",
		examplePriceRobux = 79,
		priceStatus = "example",
	},
	-- 품질 Phase 6: VIP 외형(외형만 — 금빛 검·햇살 불꽃·별빛 망토 + 이름표 별). 능력치·보상 그대로.
	{
		key = "vip_cosmetics",
		id = 0,
		kind = "cosmetic",
		name = "VIP 외형 팩",
		desc = "금빛 검·햇살 불꽃·별빛 망토 외형과 이름 옆 작은 별. 공격력·보상은 그대로예요.",
		examplePriceRobux = 199,
		priceStatus = "example",
	},
}

-- 후보 상품(품질 Phase 6): 애매해서 소유자 결정 전까지 꺼 둔 것. 상점·원격·구매 목록에 들어가지 않는다.
-- 켜려면 enabled = true 로 바꾸고 passes 로 옮긴다(DECISIONS 에 이유가 있어야 함 — 정책 검사기).
local candidates: { PassDef } = {
	{
		key = "outfit_presets",
		id = 0,
		kind = "convenience",
		name = "외형 프리셋",
		desc = "좋아하는 외형 조합 3개를 저장해 한 번에 갈아입어요. 전투와는 상관없어요.",
		examplePriceRobux = 49,
		priceStatus = "example",
		enabled = false,
	},
}

local products: { ProductDef } = {
	{
		key = "cos_weapon_starlight",
		id = 0,
		name = "별가루 검 외형",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 35,
		priceStatus = "example",
		category = "weapon",
		cosmetic = "starlight_blade",
	},
	{
		key = "cos_lantern_aurora",
		id = 0,
		name = "오로라 불꽃 외형",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 25,
		priceStatus = "example",
		category = "lantern",
		cosmetic = "aurora_flame",
	},
	{
		key = "cos_cloak_dawn",
		id = 0,
		name = "새벽 파랑 망토",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 20,
		priceStatus = "example",
		category = "cloak",
		cosmetic = "dawn_cloak",
	},
	{
		key = "cos_cloak_forest",
		id = 0,
		name = "숲 초록 망토",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 20,
		priceStatus = "example",
		category = "cloak",
		cosmetic = "forest_cloak",
	},
	{
		key = "cos_cloak_sunset",
		id = 0,
		name = "노을 주황 망토",
		desc = "고른 외형 하나를 바로 받아요. 랜덤이 아니에요.",
		examplePriceRobux = 20,
		priceStatus = "example",
		category = "cloak",
		cosmetic = "sunset_cloak",
	},
}

local passByKey: { [string]: PassDef } = {}
for _, pass in passes do
	passByKey[pass.key] = pass
end
local productByKey: { [string]: ProductDef } = {}
for _, product in products do
	productByKey[product.key] = product
end

local function isEnabled(def: { enabled: boolean? }): boolean
	return def.enabled ~= false
end

-- Premium 회원 친화 훅(예시 데이터)
local premium: PremiumDef = { enabled = true, upsell = false, convenience = "outfit_presets" }

-- 불씨 소원(게임 재화 전용 뽑기, 기본 꺼짐)
local wish: WishDef = { enabled = false, currency = "embers", cost = 150, source = "wish" }

-- 소유자가 정해야 하는 것(README 결정 목록과 같은 내용). 꺼진 상품·기능은 여기에 이유가 있어야 한다(테스트).
local decisions: { [string]: string } = {
	outfit_presets = "편의 패스 후보: 외형 조합 저장. 전투 이점은 없지만 49 R$ 가치가 있는지, 무료로 줄지 결정 필요",
	ember_wish = "불씨(게임 재화)로만 하는 외형 뽑기. 유료 결제와는 무관하지만 아이 대상 뽑기 연출을 넣을지 결정 필요",
	premium_upsell = "상점에 Roblox Premium 가입 안내 버튼을 보일지(아이 대상이라 기본 꺼짐)",
	vip_cosmetics_price = "VIP 외형 팩 예시 가격 199 R$ 확정 여부",
}

return table.freeze({
	passes = passes,
	candidates = candidates,
	products = products,
	passByKey = passByKey,
	productByKey = productByKey,
	BASE_SLOTS = 1,
	EXTRA_SLOTS = 3,
	PRICE_NOTE = "가격은 예시 데이터예요.",
	PREMIUM = table.freeze(premium),
	EMBER_WISH = table.freeze(wish),
	DECISIONS = table.freeze(decisions),
	isEnabled = isEnabled,
	-- 화면에 보여 줄 가격 상태 문구 키
	PRICE_STATUS_KEY = { example = "ui.price_example", final = "ui.price_final" },
})
