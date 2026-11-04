--!strict
--[[
	성계 3개 (예시 데이터). 엔진의 구역(ZoneDef)으로 쓴다 → 해금·이동은 엔진 ZoneRules.
	safety: green = 해적 없음(완전 안전) / yellow = NPC 해적 습격 이벤트가 올 수 있음(PvE. 광석을 조금 슬쩍할 수 있으나 상한·보호·안전 구역이 있고 막으면 돌려받음, Config/Raid).
	모든 성계는 pvp = false. 플레이어끼리 싸우거나 빼앗는 기능은 없다(docs/consent-zone-pvp.md 는 설계만).
	origin: 월드 배치 기준점(서로 멀리 떨어뜨려 워프로만 오간다). 각 성계 가운데에 정거장이 있다.
]]

local Types = require(script.Parent.Parent.Parent.Engine.Types)
local GameTypes = require(script.Parent.Parent.GameTypes)
local Progression = require(script.Parent.Progression)

export type SystemInfo = {
	safety: GameTypes.Safety,
	origin: { number },
	station: string,
	sites: { string },
	skyColor: { number },
	starColor: { number },
}

local list: { Types.ZoneDef } = {
	{
		id = "anchor",
		nameKey = "zone.anchor",
		order = 1,
		unlockCost = Progression.ZONE_UNLOCK.anchor,
		requiresShipTier = Progression.ZONE_TIER.anchor,
		valueMultiplier = 1,
		pvp = false,
		maxItems = 140,
	},
	{
		id = "sunset",
		nameKey = "zone.sunset",
		order = 2,
		unlockCost = Progression.ZONE_UNLOCK.sunset,
		requiresShipTier = Progression.ZONE_TIER.sunset,
		requiresZone = "anchor",
		valueMultiplier = 1,
		pvp = false,
		maxItems = 140,
	},
	{
		id = "abyss",
		nameKey = "zone.abyss",
		order = 3,
		unlockCost = Progression.ZONE_UNLOCK.abyss,
		requiresShipTier = Progression.ZONE_TIER.abyss,
		requiresZone = "sunset",
		valueMultiplier = 1,
		pvp = false,
		maxItems = 140,
	},
}

local info: { [string]: SystemInfo } = {
	anchor = {
		safety = "green",
		origin = { 0, 100, 0 },
		station = "anchor_station",
		sites = { "anchor_belt", "anchor_moon" },
		skyColor = { 120, 200, 255 },
		starColor = { 255, 245, 200 },
	},
	sunset = {
		safety = "yellow",
		origin = { 8000, 100, 0 },
		station = "sunset_station",
		sites = { "sunset_belt", "sunset_planet", "sunset_ring" },
		skyColor = { 255, 160, 120 },
		starColor = { 255, 190, 120 },
	},
	abyss = {
		safety = "yellow",
		origin = { 16000, 100, 0 },
		station = "abyss_station",
		sites = { "abyss_belt", "abyss_crystal", "abyss_rift" },
		skyColor = { 150, 120, 255 },
		starColor = { 200, 170, 255 },
	},
}

-- 워프 연결(점프 1번에 이웃 성계). 닻별 ↔ 노을 ↔ 심연
local links: { [string]: { string } } = {
	anchor = { "sunset" },
	sunset = { "anchor", "abyss" },
	abyss = { "sunset" },
}

local byId: { [string]: Types.ZoneDef } = {}
for _, def in list do
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	list = table.freeze(list),
	byId = table.freeze(byId),
	info = table.freeze(info),
	links = table.freeze(links),
	START = "anchor",
	-- 워프 비용(예시 데이터): 연료 = 점프 × 30 ÷ 배 효율, 시간 = (3 + 2.5 × 점프) ÷ 배 워프 속도
	WARP = table.freeze({ fuelPerJump = 30, baseSeconds = 3, perJumpSeconds = 2.5 }),
})
