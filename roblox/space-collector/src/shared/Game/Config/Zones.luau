--!strict
--[[
	행성(구역) 3개 (예시 데이터). 모두 PvE 안전 구역(pvp = false).
	origin: 월드 배치 기준점(서로 멀리 떨어뜨려 워프로 이동). radius: 행성 지면 반지름.
	행성마다 가운데에 정거장 패드(판매소·워프 게이트)가 있다.
]]

local Types = require(script.Parent.Parent.Parent.Engine.Types)
local Progression = require(script.Parent.Progression)

export type ZoneVisual = {
	origin: { number },
	radius: number,
	groundColor: { number },
	skyTint: { number },
}

local list: { Types.ZoneDef } = {
	{
		id = "meadow",
		nameKey = "zone.meadow",
		order = 1,
		unlockCost = Progression.ZONE_UNLOCK.meadow,
		requiresShipTier = 1,
		valueMultiplier = 1,
		pvp = false,
		maxItems = 70,
	},
	{
		id = "frost",
		nameKey = "zone.frost",
		order = 2,
		unlockCost = Progression.ZONE_UNLOCK.frost,
		requiresShipTier = 2,
		requiresZone = "meadow",
		valueMultiplier = 1,
		pvp = false,
		maxItems = 70,
	},
	{
		id = "ember",
		nameKey = "zone.ember",
		order = 3,
		unlockCost = Progression.ZONE_UNLOCK.ember,
		requiresShipTier = 3,
		requiresZone = "frost",
		valueMultiplier = 1,
		pvp = false,
		maxItems = 70,
	},
}

local visuals: { [string]: ZoneVisual } = {
	meadow = {
		origin = { 0, 0, 0 },
		radius = 260,
		groundColor = { 110, 190, 110 },
		skyTint = { 140, 200, 255 },
	},
	frost = {
		origin = { 3000, 0, 0 },
		radius = 280,
		groundColor = { 210, 230, 250 },
		skyTint = { 180, 210, 255 },
	},
	ember = {
		origin = { 6000, 0, 0 },
		radius = 300,
		groundColor = { 170, 90, 70 },
		skyTint = { 255, 170, 130 },
	},
}

local byId: { [string]: Types.ZoneDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	visuals = table.freeze(visuals),
	START = "meadow",
})
