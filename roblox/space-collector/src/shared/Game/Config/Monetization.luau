--!strict
--[[
	수익화 설정 — 가격·구성·id 는 모두 예시 데이터다(★ 아직 결정 안 됨: 제환님 결정 전까지 그대로 둔다).
	바꿀 후보(크레딧 팩 크기, 탱크 배수 패스 유지 여부 등)는 README "제환님 결정이 필요한 질문"에만 적는다.
	실제 id 는 Creator Hub 에서 만든 뒤 채운다(0 = 아직 없음 → 구매 버튼이 "준비 중"으로 보임).

	원칙
	  - 유료 랜덤 상자(가챠) 없음. 확률형 결제 상품을 만들지 않는다.
	  - 게임 패스: 자동 판매(편의), 탱크 2배(시간 절약), VIP 꾸미기(외형만).
	  - 배·업그레이드·행성은 로벅스로 팔지 않는다. 크레딧 팩으로 산 크레딧은 리더보드에 안 들어가고,
	    배 트리 조건(앞 배·행성 해금)과 업그레이드 상한(배 등급)은 그대로라 단계를 건너뛸 수 없다.
	  - 결제 버튼은 탐험 HUD 에 두지 않고 상점 창에서만, 2단계 확인 후 Roblox 결제 창을 띄운다.
	  (Quality Phase 6)
	  - enabled = false: 페이투윈 경계에 있어 결정 전까지 팔지 않는 상품(상점에 "결정 대기"로만 보임).
	    이미 산 영수증이 오면 지급은 그대로 한다(안전). decision = README 결정 목록 번호.
	  - extraPasses: 기존 3개 외에 추가한 편의 패스(효과는 게임이 직접 읽는 필드 → EXTRA_EFFECT_FIELDS 로 검사)
	  - premium: Roblox Premium 회원 전용 외형·편의(Premium Payouts 친화). 능력치·판매가는 같다.
]]

local Benefits = require(script.Parent.Parent.Parent.Engine.Monetization.Benefits)

-- kind: 무엇을 파는지(정책 검사용). 능력치·확률은 팔지 않는다.
--   cosmetic = 외형만 / convenience = 손이 덜 가게 / timesaver = 같은 결과를 더 빨리(상한·순서는 그대로)
export type Kind = "cosmetic" | "convenience" | "timesaver"

export type PassDef = {
	key: string,
	kind: Kind,
	example: boolean, -- true = 예시 데이터(가격·구성 미정)
	enabled: boolean, -- false = 결정 전까지 팔지 않음(애매한 상품)
	decision: string?, -- README 결정 목록 번호(예: "D3")
	id: number,
	nameKey: string,
	descKey: string,
	examplePriceRobux: number,
	effect: Benefits.PassEffect,
}

export type ProductDef = {
	key: string,
	kind: Kind,
	example: boolean,
	enabled: boolean,
	decision: string?,
	id: number,
	nameKey: string,
	descKey: string,
	examplePriceRobux: number,
	credits: number?,
	boostKind: string?,
	boostSeconds: number?,
}

local passes: { PassDef } = {
	{
		key = "auto_sell",
		kind = "convenience",
		example = true,
		enabled = true,
		id = 0,
		nameKey = "pass.auto_sell",
		descKey = "pass.auto_sell.desc",
		examplePriceRobux = 149,
		effect = { autoSell = true },
	},
	{
		key = "double_tank",
		kind = "timesaver",
		example = true,
		enabled = false, -- 처음부터 2배라 무료 유저와 체감 차이가 큼 → 결정 전까지 끔
		decision = "D4",
		id = 0,
		nameKey = "pass.double_tank",
		descKey = "pass.double_tank.desc",
		examplePriceRobux = 199,
		effect = { capacityMultiplier = 2 },
	},
	{
		key = "vip",
		kind = "cosmetic",
		example = true,
		enabled = true,
		id = 0,
		nameKey = "pass.vip",
		descKey = "pass.vip.desc",
		examplePriceRobux = 99,
		effect = { vip = true },
	},
}

local products: { ProductDef } = {
	{
		key = "boost_suction_30m",
		kind = "timesaver",
		example = true,
		enabled = true,
		id = 0,
		nameKey = "product.boost",
		descKey = "product.boost.desc",
		examplePriceRobux = 39,
		boostKind = "suction",
		boostSeconds = 30 * 60,
	},
	{
		key = "credits_small",
		kind = "timesaver",
		example = true,
		enabled = false, -- 1,000 크레딧이면 첫 배 단계 10분을 건너뜀 → 결정 전까지 끔
		decision = "D3",
		id = 0,
		nameKey = "product.credits_small",
		descKey = "product.credits_small.desc",
		examplePriceRobux = 25,
		credits = 1000,
	},
	{
		key = "credits_large",
		kind = "timesaver",
		example = true,
		enabled = false,
		decision = "D3",
		id = 0,
		nameKey = "product.credits_large",
		descKey = "product.credits_large.desc",
		examplePriceRobux = 99,
		credits = 5000,
	},
}

-- Quality Phase 6: 추가 편의 패스(기존 3개 목록은 그대로 두고 따로 둔다)
local extraPasses: { PassDef } = {
	{
		key = "comfort",
		kind = "convenience",
		example = true,
		enabled = true,
		id = 0,
		nameKey = "pass.comfort",
		descKey = "pass.comfort.desc",
		examplePriceRobux = 79,
		-- 다 채운 오늘의 의뢰·10분 비행 상자를 저절로 받는다(받는 양은 손으로 받을 때와 같음)
		effect = { autoClaim = true } :: any,
	},
}

-- 게임이 직접 읽는 편의 효과 이름(Benefits.validateEffects 의 extraAllowed). 금지 효과는 여기 넣어도 거부된다
local EXTRA_EFFECT_FIELDS = table.freeze({ autoClaim = true })

local passByKey: { [string]: PassDef } = {}
local passEffects: { [string]: Benefits.PassEffect } = {}
for _, pass in passes do
	passByKey[pass.key] = table.freeze(pass)
	passEffects[pass.key] = pass.effect
end

local extraPassEffects: { [string]: any } = {}
local allPasses: { PassDef } = table.clone(passes)
local allPassByKey: { [string]: PassDef } = table.clone(passByKey)
for _, pass in extraPasses do
	local frozen = table.freeze(pass)
	extraPassEffects[pass.key] = pass.effect
	table.insert(allPasses, frozen)
	allPassByKey[pass.key] = frozen
end

local productByKey: { [string]: ProductDef } = {}
for _, product in products do
	productByKey[product.key] = table.freeze(product)
end

-- 부스트 종류 → 효과
local boostEffects: { [string]: Benefits.BoostEffect } = {
	suction = { pullSpeedMultiplier = 2 },
}

-- 배 꼬리 빛 색(외형만, 능력치 없음). VIP_TRAILS 는 VIP 패스, UNLOCK_TRAILS 는 플레이로 여는 것
local trails = {
	default = { 255, 255, 255 },
	gold = { 255, 210, 90 },
	aurora = { 120, 255, 200 },
	rose = { 255, 140, 200 },
	explorer = { 120, 200, 255 }, -- 튜토리얼 3단계 수료
	friend = { 255, 190, 120 }, -- 친구 초대로 함께 입장(초대한 쪽·받은 쪽 모두)
	premium = { 200, 170, 255 }, -- Roblox Premium 회원 전용(외형만)
}

--[[
	Roblox Premium 회원 혜택(Premium Payouts 친화: Premium 회원이 머무는 시간에 맞춘 외형·편의).
	능력치·판매가·확률은 주지 않는다. UPSELL_PROMPT: Premium 가입 권유 창(아이 대상이라 애매 → 결정 전까지 끔)
]]
local premium = table.freeze({
	ENABLED = true,
	TRAIL = "premium",
	AUTO_CLAIM_DAILY = true, -- 접속하면 출석 보상을 저절로 받음(양은 같음)
	UPSELL_PROMPT_ENABLED = false,
	UPSELL_DECISION = "D5",
})

return table.freeze({
	-- 가격·구성이 아직 예시 데이터인지(상점 화면에 "예시 가격" 표시). 확정하면 false 로 바꾸고 각 example 도 지운다
	PRICES_ARE_EXAMPLES = true,
	passes = table.freeze(passes),
	products = table.freeze(products),
	passByKey = table.freeze(passByKey),
	productByKey = table.freeze(productByKey),
	passEffects = table.freeze(passEffects),
	boostEffects = table.freeze(boostEffects),
	trails = table.freeze(trails),
	VIP_TRAILS = table.freeze({ "gold", "aurora", "rose" }),
	UNLOCK_TRAILS = table.freeze({ "explorer", "friend" }),
	-- Quality Phase 6
	extraPasses = table.freeze(extraPasses),
	extraPassEffects = table.freeze(extraPassEffects),
	EXTRA_EFFECT_FIELDS = EXTRA_EFFECT_FIELDS,
	allPasses = table.freeze(allPasses),
	allPassByKey = table.freeze(allPassByKey),
	premium = premium,
	PREMIUM_TRAILS = table.freeze({ "premium" }),
	VIP_PAINT = table.freeze({ 255, 215, 90 }), -- VIP 배 도색(외형만): 가장자리 띠 색
	-- 지금 팔 수 있는지: 켜져 있고(enabled) Creator Hub id 가 있을 때만
	isOnSale = function(entry: { enabled: boolean, id: number }): boolean
		return entry.enabled == true and entry.id > 0
	end,
})
