--!strict
--[[
	수익화 설정 — 가격·구성·id 는 모두 예시 데이터다(★ 아직 결정 안 됨: 제환님 결정 전까지 그대로 둔다).
	바꿀 후보(크레딧 팩 유지 여부·크기, 화물칸 패스 배율, 시세 정보 부스트 유지 여부 등)는
	README "제환님 결정이 필요한 질문"에만 적는다.
	실제 id 는 Creator Hub 에서 만든 뒤 채운다(0 = 아직 없음 → 구매 버튼이 "준비 중").
	kind(정책 검사용): cosmetic = 외형만 / convenience = 손이 덜 가게 / timesaver = 같은 결과를 더 빨리(상한·순서 그대로).
	결제 버튼은 비행 HUD 에 두지 않고 상점 창에서만, 두 번 눌러야 Roblox 결제 창을 띄운다.
	(A 의 MonetizationService 를 그대로 재사용하므로 passes/products/passByKey/productByKey 모양을 맞춘다.)

	게임 패스(영구)
	  cargo_plus  화물칸 확장 ×1.5   — 시간 절약(PvE). 레이저·속도·판매가에는 영향 없음
	  auto_route  자동 항로          — 목적지를 고르면 배가 알아서 날아감(편의). 속도는 같음
	  vip         VIP 꾸미기         — 엔진 불꽃 색 3종 + VIP 이름표. 능력치 없음
	무료 꾸미기(로벅스 아님): "혜성" 불꽃 = 튜토리얼 3단계 수료, "친구" 불꽃 = 친구 초대로 함께 입장
	개발자 상품(소모, ProcessReceipt 단일 콜백 + PurchaseId 중복 방지)
	  fuel_refill  연료 충전          — 지금 배 연료를 가득(크레딧으로도 언제든 채울 수 있음)
	  credits_pack 크레딧 팩          — 1,500 크레딧. 총 거래액(순위)·누적 획득에 안 들어감,
	                                   배 트리·업그레이드 상한은 그대로라 단계를 건너뛸 수 없음
	  market_intel 시세 정보 부스트   — 30분 동안 모든 정거장 실시간 시세·추세 보기(정보만, 가격은 같음)
	원칙: 유료 랜덤 상자(가챠) 없음. 배·업그레이드·성계 해금·판매가는 로벅스로 팔지 않는다.

	Quality Phase 6 (수익화 설계, 가격·id 는 계속 예시 데이터·0)
	  - enabled = false: 페이투윈 경계라 결정 전까지 팔지 않는 상품(상점에 "결정 대기"로만 보이고 구매 창을 안 띄움,
	    공유 MonetizationService 가 막음). 이미 산 영수증이 오면 지급은 그대로 한다(안전). decision = README 결정 번호.
	      cargo_plus(화물칸 ×1.5, D3) · credits_pack(크레딧 팩, D2) · market_intel(시세 정보, D4)
	  - extraPasses: 편의 패스 comfort "보상 자동 받기" — 다 채운 오늘의 의뢰·10분 비행 상자를 저절로 받는다
	    (받는 양은 손으로 받을 때와 같음). 효과 이름은 EXTRA_EFFECT_FIELDS 로 검사(금지 효과는 거부).
	  - VIP 꾸미기에 배 도색(가장자리 금색 띠, 외형만) 추가.
	  - premium: Roblox Premium 회원 전용 외형(엔진 불꽃 "별무리빛")·편의(접속하면 출석 보상 자동 받기, 양은 같음).
	    Premium Payouts 는 Premium 회원이 머문 시간에 따르므로 "머물기 좋은" 외형·편의만 주고 능력치는 주지 않는다.
	    Premium 가입 권유 창(UPSELL_PROMPT)은 아이 대상이라 애매 → 끔(D5).
	  - 크레딧으로 하는 뽑기도 지금은 없다(넣는다면 게임 재화 전용 + 확률 공개, D6).
]]

local Benefits = require(script.Parent.Parent.Parent.Engine.Monetization.Benefits)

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
	refillFuel: boolean?,
	boostKind: string?,
	boostSeconds: number?,
}

local passes: { PassDef } = {
	{
		key = "cargo_plus",
		kind = "timesaver",
		example = true,
		enabled = false, -- 순위(총 거래액)를 빨리 올리는 데 도움 → 배율·순위 분리 결정 전까지 끔
		decision = "D3",
		id = 0,
		nameKey = "pass.cargo_plus",
		descKey = "pass.cargo_plus.desc",
		examplePriceRobux = 199,
		effect = { capacityMultiplier = 1.5 },
	},
	{
		key = "auto_route",
		kind = "convenience",
		example = true,
		enabled = true,
		id = 0,
		nameKey = "pass.auto_route",
		descKey = "pass.auto_route.desc",
		examplePriceRobux = 149,
		effect = { autoRoute = true },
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
		key = "fuel_refill",
		kind = "convenience",
		example = true,
		enabled = true,
		id = 0,
		nameKey = "product.fuel_refill",
		descKey = "product.fuel_refill.desc",
		examplePriceRobux = 15,
		refillFuel = true,
	},
	{
		key = "credits_pack",
		kind = "timesaver",
		example = true,
		enabled = false, -- 컨셉 문서는 "로벅스로 크레딧 구매 금지"를 권함 → 결정 전까지 끔
		decision = "D2",
		id = 0,
		nameKey = "product.credits_pack",
		descKey = "product.credits_pack.desc",
		examplePriceRobux = 49,
		credits = 1500,
	},
	{
		key = "market_intel",
		kind = "convenience",
		example = true,
		enabled = false, -- 정보만 주지만 교역 순위 경쟁에서는 유리 → 결정 전까지 끔(출석 4·7일째 보상으로는 계속 받음)
		decision = "D4",
		id = 0,
		nameKey = "product.market_intel",
		descKey = "product.market_intel.desc",
		examplePriceRobux = 29,
		boostKind = "intel",
		boostSeconds = 30 * 60,
	},
}

-- Quality Phase 6: 추가 편의 패스(기존 3개 목록 passes 는 그대로 두고 따로 둔다)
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
local EXTRA_EFFECT_FIELDS = table.freeze({ autoRoute = true, autoClaim = true })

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

-- 패스 효과 중 엔진이 모르고 게임이 직접 처리하는 편의 효과
local EXTRA_EFFECTS = table.freeze({ autoRoute = true })

-- VIP 꾸미기: 엔진 불꽃(꼬리 빛) 색(외형만)
local trails = {
	default = { 255, 255, 255 },
	gold = { 255, 210, 90 },
	aurora = { 120, 255, 200 },
	rose = { 255, 140, 200 },
	comet = { 150, 200, 255 }, -- 튜토리얼 3단계 수료
	friend = { 255, 190, 120 }, -- 친구 초대로 함께 입장(초대한 쪽·받은 쪽 모두)
	premium = { 200, 170, 255 }, -- Roblox Premium 회원 전용 "별무리빛"(외형만)
}

--[[
	Roblox Premium 회원 혜택(Premium Payouts 친화: Premium 회원이 머무는 시간에 맞춘 외형·편의).
	능력치·판매가·확률은 주지 않는다. UPSELL_PROMPT: Premium 가입 권유 창(아이 대상이라 애매 → 결정 전까지 끔)
	(공유 MonetizationService.isPremium·promptPremium 이 ENABLED·UPSELL_PROMPT_ENABLED 를 읽는다)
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
	EXTRA_EFFECTS = EXTRA_EFFECTS,
	-- 시간제 부스트는 정보 부스트뿐(능력치 부스트를 팔지 않는다)
	boostEffects = table.freeze({}),
	trails = table.freeze(trails),
	VIP_TRAILS = table.freeze({ "gold", "aurora", "rose" }),
	UNLOCK_TRAILS = table.freeze({ "comet", "friend" }),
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
