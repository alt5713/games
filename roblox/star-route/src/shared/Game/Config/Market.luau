--!strict
--[[
	시세 설정(엔진 DynamicMarket 에 넘기는 값, 예시 데이터).
	impact: 1개 거래가 시세를 움직이는 정도. 흔한 광석은 많이 팔아도 조금, 희귀 광석은 몇 개만 팔아도 크게.
	회복: 반감기 4분. 수급 배율 범위 0.55 ~ 1.6. 사는 값은 파는 값 + 20%.
	오늘의 수요(매일 바뀜): 한 정거장의 한 광석 +40%.
]]

local DynamicMarket = require(script.Parent.Parent.Parent.Engine.Economy.DynamicMarket)
local Items = require(script.Parent.Items)
local Stations = require(script.Parent.Stations)

local IMPACT = {
	common = 0.002,
	uncommon = 0.004,
	rare = 0.012,
	epic = 0.03,
	legendary = 0.06,
}
local GOOD_IMPACT = 0.008

local items: { [string]: DynamicMarket.ItemRule } = {}
for _, def in Items.list do
	if def.kind == "ore" then
		items[def.id] = { base = def.value, impact = IMPACT[def.rarity] }
	elseif def.kind == "good" then
		items[def.id] = { base = def.value, impact = GOOD_IMPACT }
	end
end

local stations: { [string]: DynamicMarket.StationRule } = {}
for _, station in Stations.list do
	stations[station.id] = { factors = station.factors, sells = station.sells }
end

local config: DynamicMarket.Config = {
	items = items,
	stations = stations,
	minMultiplier = 0.55,
	maxMultiplier = 1.6,
	recoveryHalfLife = 240,
	buySpread = 0.2,
}

return table.freeze({
	config = config,
	DAILY_DEMAND_MULTIPLIER = 1.4,
	-- 오늘의 수요에 뽑힐 수 있는 광석(전설 광석은 제외: 너무 큰 값 변동 방지)
	DEMAND_POOL = table.freeze({
		"iron_ore",
		"blue_crystal",
		"sunset_copper",
		"frost_ice",
		"star_amber",
		"rainbow_opal",
		"meteor_gold",
	}),
	new = function(): DynamicMarket.Market
		return DynamicMarket.new(config)
	end,
})
