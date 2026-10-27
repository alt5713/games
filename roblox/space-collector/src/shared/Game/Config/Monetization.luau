--!strict
--[[
	수익화 설정 — 가격과 id 는 모두 예시 데이터다.
	실제 id 는 Creator Hub 에서 만든 뒤 채운다(0 = 아직 없음 → 구매 버튼이 "준비 중"으로 보임).

	원칙
	  - 유료 랜덤 상자(가챠) 없음. 확률형 결제 상품을 만들지 않는다.
	  - 게임 패스: 자동 판매(편의), 탱크 2배(시간 절약), VIP 꾸미기(외형만).
	  - 배·업그레이드·행성은 로벅스로 팔지 않는다. 크레딧 팩으로 산 크레딧은 리더보드에 안 들어가고,
	    배 트리 조건(앞 배·행성 해금)과 업그레이드 상한(배 등급)은 그대로라 단계를 건너뛸 수 없다.
	  - 결제 버튼은 탐험 HUD 에 두지 않고 상점 창에서만, 2단계 확인 후 Roblox 결제 창을 띄운다.
]]

local Benefits = require(script.Parent.Parent.Parent.Engine.Monetization.Benefits)

export type PassDef = {
	key: string,
	id: number,
	nameKey: string,
	descKey: string,
	examplePriceRobux: number,
	effect: Benefits.PassEffect,
}

export type ProductDef = {
	key: string,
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
		id = 0,
		nameKey = "pass.auto_sell",
		descKey = "pass.auto_sell.desc",
		examplePriceRobux = 149,
		effect = { autoSell = true },
	},
	{
		key = "double_tank",
		id = 0,
		nameKey = "pass.double_tank",
		descKey = "pass.double_tank.desc",
		examplePriceRobux = 199,
		effect = { capacityMultiplier = 2 },
	},
	{
		key = "vip",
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
		id = 0,
		nameKey = "product.boost",
		descKey = "product.boost.desc",
		examplePriceRobux = 39,
		boostKind = "suction",
		boostSeconds = 30 * 60,
	},
	{
		key = "credits_small",
		id = 0,
		nameKey = "product.credits_small",
		descKey = "product.credits_small.desc",
		examplePriceRobux = 25,
		credits = 1000,
	},
	{
		key = "credits_large",
		id = 0,
		nameKey = "product.credits_large",
		descKey = "product.credits_large.desc",
		examplePriceRobux = 99,
		credits = 5000,
	},
}

local passByKey: { [string]: PassDef } = {}
local passEffects: { [string]: Benefits.PassEffect } = {}
for _, pass in passes do
	passByKey[pass.key] = table.freeze(pass)
	passEffects[pass.key] = pass.effect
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
}

return table.freeze({
	passes = table.freeze(passes),
	products = table.freeze(products),
	passByKey = table.freeze(passByKey),
	productByKey = table.freeze(productByKey),
	passEffects = table.freeze(passEffects),
	boostEffects = table.freeze(boostEffects),
	trails = table.freeze(trails),
	VIP_TRAILS = table.freeze({ "gold", "aurora", "rose" }),
	UNLOCK_TRAILS = table.freeze({ "explorer", "friend" }),
})
